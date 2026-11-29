#!/usr/bin/env bash
# Scripted tests for `/opsx-run <change> apply --here`:
# - `opsx-window.sh find <change>` on a private tmux server (tmux -L), called
#   from outside tmux, and with a PATH that has no tmux;
# - contract checks on skills/opsx-run/SKILL.md and README.md.
#
# Runs in a scratch HOME. Every bare `tmux` the script under test runs is a
# shim that execs the real tmux with -L <private socket>, and "outside tmux"
# calls run orphaned (setsid, re-parented to init) with TMUX/TMUX_PANE unset,
# so recover_tmux_env cannot find a live session in the ancestry. Never touches
# your tmux session.
# Usage: bash tests/test-run-here.sh
# Assertions are eval'd strings, so variables read only there look unused.
# shellcheck disable=SC2034,SC2016
set -u
command -v tmux >/dev/null 2>&1 || { echo "tmux is required"; exit 1; }
REPO=$(cd -- "$(dirname -- "$0")/.." && pwd)
W=$REPO/skills/opsx-run/opsx-window.sh
SKILL=$REPO/skills/opsx-run/SKILL.md
README=$REPO/README.md
REAL_TMUX=$(command -v tmux)
BASH_BIN=$(command -v bash)
SP=$(cd -P -- "$(mktemp -d "${TMPDIR:-/tmp}/run-here-test.XXXXXX")" && pwd)
SOCK=run-here-test-$$
L="$REAL_TMUX -L $SOCK"
SOCKFILE=${TMUX_TMPDIR:-/tmp}/tmux-$(id -u)/$SOCK
trap '$L kill-server 2>/dev/null; rm -rf "$SP"; rm -f "$SOCKFILE"' EXIT
pass=0; fail=0
ok(){ if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
wait_for(){ local i=0; while [ "$i" -lt $(( $1 * 10 )) ]; do eval "$2" && return 0; sleep 0.1; i=$((i+1)); done; return 1; }

FB=$SP/fakebin; mkdir -p "$FB" "$SP/home" "$SP/runhere-proj" "$SP/notmux"
cat > "$FB/tmux" <<EOF
#!/bin/sh
exec "$REAL_TMUX" -L "$SOCK" "\$@"
EOF
chmod +x "$FB/tmux"
export PATH="$FB:$PATH" HOME=$SP/home XDG_CONFIG_HOME=$SP/home/.config XDG_STATE_HOME=$SP/home/.local/state SHELL=/bin/bash
unset TMUX TMUX_PANE OPSX_AGENT_CLI OPSX_MODEL
PROJ=$SP/runhere-proj

# outside <name> <dir> <cmd...>: run cmd from <dir> with no tmux in its
# environment or ancestry; stdout/stderr/rc land in $SP/<name>.{out,err,rc}.
outside(){
  local name=$1 dir=$2; shift 2
  rm -f "$SP/$name.out" "$SP/$name.err" "$SP/$name.rc"
  printf '%q ' "$@" > "$SP/$name.cmd"
  # `&` on the simple command only: a backgrounded `cd && cmd` list would leave
  # a waiting subshell (with the caller's TMUX in its environ) as the parent.
  ( cd "$dir" || exit 1; setsid env -u TMUX -u TMUX_PANE "$BASH_BIN" -c \
      "sleep 0.2; . '$SP/$name.cmd' > '$SP/$name.out' 2> '$SP/$name.err'; echo \$? > '$SP/$name.rc.tmp'; mv '$SP/$name.rc.tmp' '$SP/$name.rc'" \
      </dev/null >/dev/null 2>&1 & )
  wait_for 10 "[ -f '$SP/$name.rc' ]"
}
rc_of(){ cat "$SP/$1.rc" 2>/dev/null; }
sessions(){ $L list-sessions -F '#{session_name}' 2>/dev/null | sort; }

# Sanity: the orphaned shell really sees no tmux (else the cases below would
# not test "outside tmux").
outside probe "$PROJ" "$BASH_BIN" -c ". '$W'; recover_tmux_env; printf '%s' \"\${TMUX:-}\""
ok "setup: orphaned shell has no TMUX in its ancestry" '[ "$(rc_of probe)" = 0 ] && [ ! -s "$SP/probe.out" ]'

# ---------------------------------------------------------------- find
$L -f /dev/null new-session -d -s keep -x 200 -y 50 'exec sleep 3000'

# No window: no project session at all.
before=$(sessions)
outside nosess "$PROJ" "$BASH_BIN" "$W" find demo
ok "No window: no project session -> exit 1, no output" '[ "$(rc_of nosess)" = 1 ] && [ ! -s "$SP/nosess.out" ] && [ ! -s "$SP/nosess.err" ]'
ok "No window: no project session -> no new session" '[ "$(sessions)" = "$before" ]'

# No window: the project session exists, but no window carries the tag.
$L new-session -d -s runhere-proj -n shell -x 200 -y 50 'exec sleep 3000'
$L new-window -d -t runhere-proj -n other 'exec sleep 3000'
other_id=$($L display-message -p -t runhere-proj:other '#{window_id}')
$L set-option -w -t "$other_id" @opsx_change other-change
before=$(sessions)
outside nowin "$PROJ" "$BASH_BIN" "$W" find demo
ok "No window: untagged project session -> exit 1, no output" '[ "$(rc_of nowin)" = 1 ] && [ ! -s "$SP/nowin.out" ] && [ ! -s "$SP/nowin.err" ]'
ok "No window: untagged project session -> no new session" '[ "$(sessions)" = "$before" ]'

# Window found: a window tagged @opsx_change=demo (named differently, so the
# name fallback in find_window is not what matches).
$L new-window -d -t runhere-proj -n 'ox ·something' 'exec sleep 3000'
demo_id=$($L display-message -p -t 'runhere-proj:ox ·something' '#{window_id}')
$L set-option -w -t "$demo_id" @opsx_change demo
before=$(sessions)
outside found "$PROJ" "$BASH_BIN" "$W" find demo
ok "Window found: prints the window id, exit 0" '[ "$(rc_of found)" = 0 ] && [ "$(cat "$SP/found.out")" = "$demo_id" ] && [[ "$demo_id" =~ ^@[0-9]+$ ]]'
ok "Window found: no new session" '[ "$(sessions)" = "$before" ]'

# Status does not matter: a busy/failed-looking window is still found.
$L set-option -w -t "$demo_id" @opsx_status fail 2>/dev/null
outside found2 "$PROJ" "$BASH_BIN" "$W" find demo
ok "Window found: any status" '[ "$(rc_of found2)" = 0 ] && [ "$(cat "$SP/found2.out")" = "$demo_id" ]'

# Another project directory does not see this project's window.
mkdir -p "$SP/elsewhere"
outside other "$SP/elsewhere" "$BASH_BIN" "$W" find demo
ok "No window: other project -> exit 1, no output" '[ "$(rc_of other)" = 1 ] && [ ! -s "$SP/other.out" ]'

# Inside tmux: the caller's session (the project session here) is searched.
P=$($L list-panes -t runhere-proj:shell -F '#{pane_id}' | head -1)
TM=$($L display-message -p '#{socket_path},#{pid},0')
out=$(cd "$SP/elsewhere" && TMUX=$TM TMUX_PANE=$P "$BASH_BIN" "$W" find demo 2>&1); rc=$?
ok "Window found: inside tmux, caller's session" '[ $rc -eq 0 ] && [ "$out" = "$demo_id" ]'

# No argument: exit 1, nothing on stdout.
outside noarg "$PROJ" "$BASH_BIN" "$W" find
ok "find without a change -> exit 1, no output" '[ "$(rc_of noarg)" = 1 ] && [ ! -s "$SP/noarg.out" ]'

# No tmux: a PATH without tmux (bash by absolute path).
for t in ps tr awk basename; do
  p=$(PATH=${PATH#"$FB:"} command -v "$t") && ln -s "$p" "$SP/notmux/$t"
done
before=$(sessions)
outside notmux "$PROJ" env PATH="$SP/notmux" "$BASH_BIN" "$W" find demo
ok "No tmux: exit 1, no output" '[ "$(rc_of notmux)" = 1 ] && [ ! -s "$SP/notmux.out" ] && [ ! -s "$SP/notmux.err" ]'
ok "No tmux: no new session" '[ "$(sessions)" = "$before" ]'

ok "--help lists find" '"$BASH_BIN" "$W" --help | grep -q "opsx-window.sh find   <change>"'

# ---------------------------------------------------------------- SKILL.md contract
# here_section: the `### apply --here` section, up to the next ### / ## heading.
here_section(){ awk '/^### `apply --here`/ { on=1; print; next } on && /^##/ { exit } on' "$SKILL"; }
HS=$SP/here-section.md
here_section > "$HS"
usage_block(){ awk '/^## Usage/ { u=1; next } u && /^```/ { n++; if (n==2) exit; next } u && n==1' "$SKILL"; }
preconds(){ awk '/^## Preconditions/ { on=1; next } on && /^## / { exit } on' "$SKILL"; }
hs(){ grep -qF -- "$1" "$HS"; }

ok "section exists" '[ -s "$HS" ]'
ok "Usage lines" 'usage_block | grep -qF "/opsx-run <change> apply --here " && usage_block | grep -qF "/opsx-run <change> apply --validate --here "'
ok "Refusal documented (apply-only)" 'grep -qF "\`--here\` works only with \`apply\`" "$SKILL" && grep -qF "before anything runs" "$SKILL" && for a in eval review security qa archive status close merge land preview free-form; do grep -F "works only with \`apply\`" "$SKILL" | grep -qF "$a" || exit 1; done'
ok "Precondition exception" 'preconds | grep -F "Never fall back to running the work inline" | grep -qF "only exception is \`apply --here\`"'
ok "Actions table row" 'grep -qE "^\| \`apply --here\`" "$SKILL"'
ok "Helper block lists find" 'grep -qE "^opsx-window.sh find +<change>" "$SKILL"'
ok "No window calls" 'hs "runs the dispatcher steps itself" && hs "does **not** call \`opsx-window.sh ensure\` or \`send\`" && hs "sets no \`/goal\`" && hs "creates no tmux window or session"'
ok "Pipeline by reference" 'hs "**apply** template" && hs "**validate** template" && hs "ops-applier, then ops-eval, ops-reviewer, ops-security, ops-qa" && hs "Plain \`apply --here\` follows the **apply** template: ops-applier only" && hs "<MODELS>" && hs "opsx/<change>" && hs "../wt-<change>"'
ok "Per-CLI behaviour documented" 'hs "On Claude Code, Cursor CLI and OpenCode" && hs "run_in_background: false" && hs "On Codex CLI and Gemini CLI, do the applier, eval, review, security and QA work yourself in this session"'
ok "Refusal documented (window owns change)" 'hs "opsx-window.sh find <change>" && hs "/opsx-run <change> close" && hs "whatever the window" && hs "before anything else"'
ok "Refusal runs first" '[ "$(grep -n "opsx-window.sh find <change>" "$HS" | head -1 | cut -d: -f1)" -lt "$(grep -n "openspec status" "$HS" | head -1 | cut -d: -f1)" ]'
ok "Preview fallback documented" 'hs "PREVIEW_URL: none — --here runs without tmux previews" && hs "do not run \`opsx-preview.sh\`" && ! grep -qE "opsx-preview\.sh (up|share) <change>" "$HS"'
ok "Final push documented" 'hs "no \`mark\`" && hs "opsx-notify.sh send --status done|fail finished here:<change>" && hs "| <skills>/opsx-run/opsx-notify.sh send"'
ok "Report documented" 'hs "the branch \`opsx/<change>\`" && hs "the worktree \`../wt-<change>\`" && hs "last \`VERDICT:\` line" && hs "number of fix rounds per gate" && hs "whether apply failed" && hs "every gate returned \`VERDICT: PASS\` or \`SKIP\` with no leftover P0/P1"'
ok "Model flags apply to this run only" 'hs "apply to this run only"'
ok "Cost note (SKILL.md)" 'hs "keeps this session busy" && hs "grows this conversation" && hs "prefer the window" && hs "set a \`/goal\` by hand"'
ok "Cost note (README.md)" 'grep -F "\`--here\`" "$README" | grep -F "stays busy" | grep -F "grows the conversation" | grep -F "window is recommended" | grep -qF "by hand"'
ok "README usage rows" 'grep -qF "| \`/opsx-run <change> apply --here\` |" "$README" && grep -qF "| \`/opsx-run <change> apply --validate --here\` |" "$README"'

echo "passed=$pass failed=$fail"
[ "$fail" -eq 0 ]
