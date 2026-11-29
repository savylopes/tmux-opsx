#!/usr/bin/env bash
# Tests for the opsx-guide skill (skills/opsx-guide/).
#
# Usage:
#   bash tests/test-guide.sh                 # check this checkout, then the scenarios
#   bash tests/test-guide.sh --check <root>  # only check the tmux-opsx checkout at <root>
#
# The checks: the committed reference.md equals a fresh gen-reference.sh run;
# tools.md covers the external tools; the "which tool for which ask" table in
# SKILL.md has a row for every skill and subagent; the frontmatter is valid;
# no guide file presents raw `tmux send-keys` outside a "never" rule; SKILL.md
# has the first-look order and a safety section. The scenarios run the checks
# against scratch copies of the repo (a new skill, a changed usage header) and
# install the guide into a scratch HOME. Offline; your real HOME is never touched.
# Assertions are eval'd strings, so variables read only there look unused.
# shellcheck disable=SC2034,SC2016
set -u
REPO=$(cd -- "$(dirname -- "$0")/.." && pwd)

# check <root>: print one line per problem; exit 1 when there is any.
check() {
  local root=$1 g=$1/skills/opsx-guide bad=0 tmp f name d table names missing
  tmp=$(mktemp "${TMPDIR:-/tmp}/guide-ref.XXXXXX")
  # 1. reference.md is current.
  if ! bash "$g/gen-reference.sh" --root "$root" --out "$tmp" 2>/dev/null; then
    echo "gen-reference.sh failed"; bad=1
  elif ! cmp -s "$tmp" "$g/reference.md"; then
    echo "skills/opsx-guide/reference.md is out of date:"
    diff "$g/reference.md" "$tmp" | grep '^[<>]' | head -n 20 | sed 's/^/  /'
    echo "regenerate it with: bash skills/opsx-guide/gen-reference.sh"
    bad=1
  fi
  rm -f "$tmp"
  # 2. tools.md covers the external tools.
  for name in openspec /opsx:propose /opsx:apply /opsx:archive graphify OpenBot; do
    grep -qE "^## .*$(printf '%s' "$name" | sed 's/[/.]/\\&/g')" "$g/tools.md" 2>/dev/null \
      || { echo "tools.md has no section for $name"; bad=1; }
  done
  # 3. the table names every skill and subagent.
  table=$(awk '/^## Which tool for which ask/ { t = 1; next } t && /^## / { exit } t && /^\|/ { print }' "$g/SKILL.md")
  names=""
  for f in "$root"/skills/*/SKILL.md; do
    [ -f "$f" ] || continue
    d=$(awk 'NR==1 && $0!="---"{exit} NR>1 && /^---/{exit} /^name:/{sub(/^name:[ \t]*/,""); gsub(/"/,""); print; exit}' "$f")
    names+="${d:-$(basename "$(dirname "$f")")} "
  done
  for f in "$root"/agents/*.md; do
    [ -f "$f" ] || continue
    d=$(awk 'NR==1 && $0!="---"{exit} NR>1 && /^---/{exit} /^name:/{sub(/^name:[ \t]*/,""); gsub(/"/,""); print; exit}' "$f")
    names+="${d:-$(basename "$f" .md)} "
  done
  for name in $names; do
    printf '%s\n' "$table" | grep -qE "(^|[^A-Za-z0-9-])$name([^A-Za-z0-9-]|$)" \
      || { echo "$name has no row in the SKILL.md table (## Which tool for which ask)"; bad=1; }
  done
  # 4. frontmatter.
  if [ "$(sed -n 1p "$g/SKILL.md")" != "---" ] || ! awk 'NR>1 && /^---$/ { ok = 1; exit } END { exit !ok }' "$g/SKILL.md"; then
    echo "SKILL.md has no frontmatter block"; bad=1
  fi
  d=$(awk 'NR>1 && /^---$/ { exit } /^name:/ { print }' "$g/SKILL.md")
  [ "$d" = "name: opsx-guide" ] || { echo "SKILL.md frontmatter: name is not opsx-guide"; bad=1; }
  d=$(awk 'NR>1 && /^---$/ { exit } /^description:/ { sub(/^description:[ \t]*/, ""); print }' "$g/SKILL.md")
  d=${d#\"}; d=${d%\"}
  if [ -z "$d" ] || [ "${#d}" -gt 1024 ]; then echo "SKILL.md frontmatter: description missing or over 1024 characters (${#d})"; bad=1; fi
  # 5. no raw send-keys outside a "never" rule.
  for f in "$g/SKILL.md" "$g/tools.md" "$g/reference.md"; do
    if grep -n 'tmux send-keys' "$f" 2>/dev/null | grep -vi 'never' | grep -q .; then
      echo "$(basename "$f") presents raw tmux send-keys outside a never rule:"
      grep -n 'tmux send-keys' "$f" | grep -vi never | sed 's/^/  /'
      bad=1
    fi
  done
  # 6. first look, acting, safety.
  local fl
  fl=$(awk '/^## First look/ { t = 1; next } t && /^## / { exit } t { print }' "$g/SKILL.md")
  if ! printf '%s\n' "$fl" | awk '/opsx-window\.sh list/ && !a { a = NR } /opsx-window\.sh status/ && !b { b = NR } /opsx notify status/ && !c { c = NR } END { exit !(a && b && c && a < b && b < c) }'; then
    echo "SKILL.md: First look must run opsx-window.sh list, then opsx-window.sh status, then opsx notify status"; bad=1
  fi
  grep -q '/opsx-run <change> <instruction>' "$g/SKILL.md" || { echo "SKILL.md does not teach /opsx-run <change> <instruction>"; bad=1; }
  grep -q 'opsx-window.sh type' "$g/SKILL.md" || { echo "SKILL.md does not teach opsx-window.sh type"; bad=1; }
  local safety
  safety=$(awk '/^## Safety/ { t = 1; next } t && /^## / { exit } t { print }' "$g/SKILL.md")
  for name in push merge land archive close; do
    printf '%s\n' "$safety" | grep -qw "$name" || { echo "SKILL.md safety section does not name $name"; bad=1; }
  done
  printf '%s\n' "$safety" | grep -qi "user's own words" || { echo "SKILL.md safety section: answer only with the user's own words"; bad=1; }
  printf '%s\n' "$safety" | grep -qi "instead of guessing" || { echo "SKILL.md safety section: report instead of guessing"; bad=1; }
  return "$bad"
}

if [ "${1:-}" = --check ]; then
  check "$(cd -- "${2:?--check needs a directory}" && pwd)"; exit $?
fi

command -v jq >/dev/null 2>&1 || { echo "jq is required"; exit 1; }
SP=$(mktemp -d "${TMPDIR:-/tmp}/guide-test.XXXXXX")
trap '[ -n "${KEEP_SP:-}" ] || rm -rf "$SP"' EXIT
pass=0; fail=0
ok(){ if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }

out=$(check "$REPO" 2>&1); rc=$?
ok "this checkout passes every guide check" '[ $rc -eq 0 ] || { printf "%s\n" "$out"; false; }'

ref=$(bash "$REPO/skills/opsx-guide/gen-reference.sh" --stdout)
skills_ok=1; for f in "$REPO"/skills/*/SKILL.md; do n=$(basename "$(dirname "$f")"); printf '%s\n' "$ref" | grep -qx "### $n" || { echo "missing skill $n"; skills_ok=0; }; done
scripts_ok=1; while IFS= read -r s; do printf '%s\n' "$ref" | grep -qx "### $s" || { echo "missing script $s"; scripts_ok=0; }; done < <(cd "$REPO" && find skills -name '*.sh' -type f)
agents_ok=1; for f in "$REPO"/agents/*.md; do n=$(sed -n 's/^name: *"\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$f" | head -n1); printf '%s\n' "$ref" | grep -qx "### $n" || { echo "missing agent $n"; agents_ok=0; }; done
ok "Every skill, script, subcommand and agent listed" '[ $skills_ok -eq 1 ] && [ $scripts_ok -eq 1 ] && [ $agents_ok -eq 1 ] && for c in init dev sessions notify; do printf "%s\n" "$ref" | grep -qE "^  $c " || exit 1; done && for c in test info status; do printf "%s\n" "$ref" | sed -n "/^### opsx notify/,/^## /p" | grep -qE "^  $c " || exit 1; done'
ok "the reference has no absolute path of this machine and no date" '! printf "%s\n" "$ref" | grep -qF "$REPO" && ! printf "%s\n" "$ref" | grep -qE "20[0-9]{2}-[0-9]{2}-[0-9]{2}T"'
ok "gen-reference.sh is stable (two runs, same output)" '[ "$ref" = "$(bash "$REPO/skills/opsx-guide/gen-reference.sh" --stdout)" ]'
ok "External tools present in tools.md" 'for t in "openspec" "/opsx:propose" "/opsx:apply" "/opsx:archive" "graphify" "OpenBot"; do grep -q "^## .*$t" "$REPO/skills/opsx-guide/tools.md" || exit 1; done'
ok "Rules present: a safety section that names push, merge, land, archive and close" 'awk "/^## Safety/{t=1;next} t&&/^## /{exit} t" "$REPO/skills/opsx-guide/SKILL.md" | grep -qw push && awk "/^## Safety/{t=1;next} t&&/^## /{exit} t" "$REPO/skills/opsx-guide/SKILL.md" | grep -qw archive'
ok "No raw send-keys: every tmux send-keys line is a never rule" '! grep -h "tmux send-keys" "$REPO"/skills/opsx-guide/*.md | grep -vqi never'

# scratch copy of the repo (tracked and new files, no .git)
copy() {
  local dst=$1
  mkdir -p "$dst"
  (cd "$REPO" && { git ls-files 2>/dev/null; git ls-files --others --exclude-standard 2>/dev/null; } | sort -u \
     | while IFS= read -r f; do [ -f "$f" ] && printf '%s\0' "$f"; done | xargs -0 cp --parents -t "$dst")
}
C1=$SP/copy1; copy "$C1"
ok "a scratch copy passes before any change" 'bash "$REPO/tests/test-guide.sh" --check "$C1" >/dev/null 2>&1'
mkdir -p "$C1/skills/new-thing"
printf -- '---\nname: new-thing\ndescription: "A new skill."\n---\n\n# new-thing\n' > "$C1/skills/new-thing/SKILL.md"
out=$(bash "$REPO/tests/test-guide.sh" --check "$C1" 2>&1); rc=$?
ok "New skill without regenerating: fails, names new-thing, prints the gen-reference.sh command" '[ $rc -ne 0 ] && [[ "$out" == *new-thing* ]] && [[ "$out" == *"bash skills/opsx-guide/gen-reference.sh"* ]]'
ok "Skill missing from the table: says new-thing has no row in the SKILL.md table" '[[ "$out" == *"new-thing has no row in the SKILL.md table"* ]]'
bash "$C1/skills/opsx-guide/gen-reference.sh" --root "$C1"
out=$(bash "$REPO/tests/test-guide.sh" --check "$C1" 2>&1); rc=$?
ok "after regenerating, only the missing table row fails" '[ $rc -ne 0 ] && [[ "$out" != *"out of date"* ]] && [[ "$out" == *"new-thing has no row"* ]]'
C2=$SP/copy2; copy "$C2"
sed -i 's|^#   opsx-window.sh list  |#   opsx-window.sh list [--all]|' "$C2/skills/opsx-run/opsx-window.sh"
out=$(bash "$REPO/tests/test-guide.sh" --check "$C2" 2>&1); rc=$?
ok "New script subcommand: a changed usage header of opsx-window.sh fails the check" '[ $rc -ne 0 ] && [[ "$out" == *"out of date"* ]] && [[ "$out" == *"--all"* ]]'
bash "$C2/skills/opsx-guide/gen-reference.sh" --root "$C2"
ok "New script subcommand: passes again once reference.md is regenerated" 'bash "$REPO/tests/test-guide.sh" --check "$C2" >/dev/null 2>&1'
C3=$SP/copy3; copy "$C3"
printf 'Run `tmux send-keys -t fix-x "go" Enter` to nudge a window.\n' >> "$C3/skills/opsx-guide/SKILL.md"
out=$(bash "$REPO/tests/test-guide.sh" --check "$C3" 2>&1); rc=$?
ok "a guide line that tells the agent to run tmux send-keys fails the check" '[ $rc -ne 0 ] && [[ "$out" == *"raw tmux send-keys"* ]]'
C4=$SP/copy4; copy "$C4"
sed -i 's/^name: opsx-guide$/name: guide/' "$C4/skills/opsx-guide/SKILL.md"
out=$(bash "$REPO/tests/test-guide.sh" --check "$C4" 2>&1); rc=$?
ok "invalid frontmatter (wrong name) fails the check" '[ $rc -ne 0 ] && [[ "$out" == *"name is not opsx-guide"* ]]'
C5=$SP/copy5; copy "$C5"
sed -i '/^## graphify/d' "$C5/skills/opsx-guide/tools.md"
out=$(bash "$REPO/tests/test-guide.sh" --check "$C5" 2>&1); rc=$?
ok "tools.md without graphify fails the check" '[ $rc -ne 0 ] && [[ "$out" == *"no section for graphify"* ]]'

# install / uninstall in a scratch HOME (offline shims, never your HOME)
SH=$SP/shims; mkdir -p "$SH"
for c in claude node npm; do printf '#!/bin/sh\necho 0.0.0\n' > "$SH/$c"; done
for c in sudo systemctl; do printf '#!/bin/sh\nexit 0\n' > "$SH/$c"; done
printf '#!/bin/sh\necho "curl: (7) blocked by test shim" >&2\nexit 7\n' > "$SH/curl"
chmod +x "$SH"/*
IH=$SP/ih; mkdir -p "$IH"
run_install() {
  env -u XDG_CONFIG_HOME -u XDG_STATE_HOME -u XDG_DATA_HOME -u TMUX -u TMUX_PANE -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u GEMINI_HOME -u OPENCODE_CONFIG_DIR -u SUDO_USER \
    HOME="$IH" PATH="$SH:$PATH" NO_COLOR=1 OPSX_EXPOSE_NO_SUDO=1 \
    bash "$REPO/install.sh" --skip-openspec --skip-graphify --skip-commands --skip-mcp --skip-memory "$@" </dev/null > "$IH.out" 2>&1
}
run_install; rc=$?
ok "Installed in both folders: ~/.agents/skills/opsx-guide and ~/.claude/skills/opsx-guide, name: opsx-guide" '[ $rc -eq 0 ] && for d in .agents/skills .claude/skills; do grep -qx "name: opsx-guide" "$IH/$d/opsx-guide/SKILL.md" && [ -f "$IH/$d/opsx-guide/reference.md" ] && [ -f "$IH/$d/opsx-guide/tools.md" ] || exit 1; done'
printf 'local edit\n' >> "$IH/.agents/skills/opsx-guide/SKILL.md"
run_install
ok "a rerun keeps a .bak of an edited copy" 'ls "$IH/.agents/skills/opsx-guide/" | grep -q "^SKILL.md.bak\."'
run_install --uninstall; rc=$?
ok "Removed on uninstall: neither opsx-guide folder exists" '[ $rc -eq 0 ] && [ ! -e "$IH/.agents/skills/opsx-guide" ] && [ ! -e "$IH/.claude/skills/opsx-guide" ]'

if command -v shellcheck >/dev/null 2>&1; then
  ok "gen-reference.sh is shellcheck clean" 'shellcheck "$REPO/skills/opsx-guide/gen-reference.sh"'
  ok "this test is shellcheck clean (warnings)" 'shellcheck -S warning "$REPO/tests/test-guide.sh"'
fi
ok "config.yaml: a change that adds or changes a skill, script, subcommand or agent reruns gen-reference.sh" 'grep -q "gen-reference.sh" "$REPO/openspec/config.yaml"'

echo "== $pass passed, $fail failed"
[ "$fail" -eq 0 ]
