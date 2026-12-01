#!/usr/bin/env bash
# Tests for skills/opsx-run/opsx-coverage.sh (diff coverage), the coverage and
# efficiency instructions in agents/opsx-reviewer.md and agents/opsx-eval.md,
# and the install of opsx-coverage.sh.
#
# Everything runs in scratch git repos with fixture reports (lcov, Cobertura,
# Go cover profile) written by a fake coverage command, and a scratch HOME for
# the install. Your real HOME and repos are never touched. Offline.
# Usage: bash tests/test-coverage.sh
# Assertions are eval'd strings, so variables read only there look unused.
# shellcheck disable=SC2034,SC2016
set -u
REPO=$(cd -- "$(dirname -- "$0")/.." && pwd)
SELF=$REPO/tests/test-coverage.sh
COV=$REPO/skills/opsx-run/opsx-coverage.sh
SP=$(mktemp -d "${TMPDIR:-/tmp}/coverage-test.XXXXXX")
trap 'rm -rf "$SP"' EXIT
pass=0; fail=0
ok(){ if (eval "$2"); then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

N=0
# new_repo [branch]: a repo with one commit on <branch> (default main), then
# a checked-out change branch "feature". Sets R.
new_repo() {
  N=$((N+1)); R=$SP/r$N; mkdir -p "$R"
  git -C "$R" init -q -b "${1:-main}"
  mkdir -p "$R/src"; printf 'base\n' > "$R/README"
  printf 'old1\nold2\nold3\n' > "$R/src/old.js"
  git -C "$R" add -A; git -C "$R" commit -qm base
  git -C "$R" checkout -qb feature
}
commit_all() { git -C "$R" add -A; git -C "$R" commit -qm change; }
# cfg <lines...>: write .opsx/coverage.yaml (not committed: it is config).
cfg() { mkdir -p "$R/.opsx"; printf '%s\n' "$@" > "$R/.opsx/coverage.yaml"; }
# fixture <name>: the report the fake command copies into place.
fixture() { cat > "$SP/fix-$N"; }
# cov [args]: run the script in the repo; sets out (stdout), err, rc.
cov() { out=$(cd "$R" && bash "$COV" "$@" 2>"$SP/err"); rc=$?; err=$(cat "$SP/err"); }
lines() { local i; for ((i = 1; i <= $1; i++)); do echo "x$i;"; done; }
# lcov_hits <file> <first> <count> <hit-count>: DA lines, the first <hit-count> hit.
lcov_da() { local i; for ((i = 0; i < $2; i++)); do if [ "$i" -lt "$3" ]; then echo "DA:$(($1+i)),1"; else echo "DA:$(($1+i)),0"; fi; done; }

# ---------------------------------------------------------------- basics
ok "bash -n opsx-coverage.sh" 'bash -n "$COV"'
ok "shellcheck (if installed)" '! command -v shellcheck >/dev/null || shellcheck -S warning "$COV" "$SELF"'
out=$(bash "$COV" --help); rc=$?
ok "--help shows usage, keys and exit codes" '[ $rc -eq 0 ] && [[ "$out" == *"--base"* ]] && [[ "$out" == *"exclude:"* ]] && [[ "$out" == *"77"* ]]'
out=$(cd "$SP" && bash "$COV" --frob 2>&1); rc=$?
ok "unknown argument exits 2" '[ $rc -eq 2 ]'

# ---------------------------------------------------------------- 1.1 config and command
new_repo; lines 3 > "$R/src/a.js"; commit_all
cov; ok "No config" '[ $rc -eq 77 ] && [[ "$out" == *"not configured"* ]]'
cfg 'command: true' 'report: r.info' 'format: lcov' 'min: 120'
cov; ok "Invalid minimum" '[ $rc -eq 2 ] && [[ "$err" == *min* ]]'
cfg 'command: true' 'report: r.info' 'format: lcov' 'min: abc'
cov; ok "non-numeric min exits 2 naming min" '[ $rc -eq 2 ] && [[ "$err" == *min* ]]'
cfg 'report: r.info' 'format: lcov'
cov; ok "missing command exits 2 naming command" '[ $rc -eq 2 ] && [[ "$err" == *command* ]]'
cfg 'command: true' 'format: lcov'
cov; ok "missing report exits 2 naming report" '[ $rc -eq 2 ] && [[ "$err" == *report* ]]'
cfg 'command: true' 'report: r.info'
cov; ok "missing format exits 2 naming format" '[ $rc -eq 2 ] && [[ "$err" == *format* ]]'
cfg 'command: true' 'report: r.info' 'format: clover'
cov; ok "unknown format exits 2 naming format" '[ $rc -eq 2 ] && [[ "$err" == *format* ]]'

# Host run: the command is a script that records its directory and writes the report.
printf 'SF:src/a.js\n%send_of_record\n' "$(lcov_da 1 3 3)" | fixture
cat > "$SP/writer-$N.sh" <<EOF
#!/bin/sh
pwd > "$SP/pwd-$N"
cp "$SP/fix-$N" r.info
EOF
cfg "command: sh $SP/writer-$N.sh" 'report: r.info' 'format: lcov' 'colour: blue'
cov
ok "Host run" '[ $rc -eq 0 ] && [ "$(cat "$SP/pwd-$N")" = "$R" ] && [[ "$out" == "coverage: 3/3 changed lines (100%), min 80" ]]'
ok "unknown key warns" '[[ "$err" == *"unknown key"*colour* ]]'
(cd "$R/src" && bash "$COV" >/dev/null 2>&1); rc=$?
ok "run from a subdirectory uses the repo root" '[ $rc -eq 0 ]'

# dev container route: .opsx/dev.yaml present, a fake opsx on PATH.
mkdir -p "$SP/fakebin"
cat > "$SP/fakebin/opsx" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$SP/opsx.log"
[ "\$1" = dev ] || exit 9
shift; exec "\$@"
EOF
chmod +x "$SP/fakebin/opsx"
printf 'image: alpine\n' > "$R/.opsx/dev.yaml"
out=$(cd "$R" && PATH="$SP/fakebin:$PATH" bash "$COV" 2>&1); rc=$?
ok "dev.yaml: the command runs through opsx dev" '[ $rc -eq 0 ] && grep -q "^dev sh -c sh $SP/writer-$N.sh" "$SP/opsx.log"'
rm -f "$R/.opsx/dev.yaml"

cfg 'command: echo boom-output; exit 3' 'report: r.info' 'format: lcov'
cov; ok "failing command exits 77 with its output tail" '[ $rc -eq 77 ] && [[ "$out" == *"exit 3"* ]] && [[ "$err" == *boom-output* ]]'
rm -f "$R/r.info"
cfg 'command: true' 'report: r.info' 'format: lcov'
cov; ok "no report after the command exits 77" '[ $rc -eq 77 ] && [[ "$out" == *report* ]]'

# ---------------------------------------------------------------- 1.2 changed lines and parsers
# Partly covered change: 10 executable lines added to src/a.js, 6 hit.
new_repo; lines 10 > "$R/src/a.js"; commit_all
{ echo "SF:src/a.js"; lcov_da 1 10 6; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov'
cov
ok "Partly covered change" '[[ "$(printf "%s\n" "$out" | head -n1)" == "coverage: 6/10 changed lines (60%), min 80" ]] && [ "$(printf "%s\n" "$out" | grep -c "^uncovered src/a.js:")" -ge 1 ] && printf "%s\n" "$out" | grep -qx "uncovered src/a.js:7-10"'
ok "Below minimum" '[ $rc -eq 1 ]'
cov --json
ok "--json: one object with counts, percent, min and ranges" 'printf "%s" "$out" | python3 -I -c "import json,sys; d=json.load(sys.stdin); assert (d[\"covered\"],d[\"executable\"],d[\"percent\"],d[\"min\"])==(6,10,60,80); assert d[\"uncovered\"]==[{\"file\":\"src/a.js\",\"start\":7,\"end\":10}]" && [ $rc -eq 1 ]'

# Unchanged lines ignored: src/old.js is not changed but its lines are uncovered.
{ echo "SF:src/a.js"; lcov_da 1 10 6; echo end_of_record; echo "SF:src/old.js"; lcov_da 1 3 0; echo end_of_record; } | fixture
cov
ok "Unchanged lines ignored" '[[ "$out" == "coverage: 6/10 changed lines (60%), min 80"* ]] && [[ "$out" != *old.js* ]]'

# At minimum: 8 of 10.
{ echo "SF:src/a.js"; lcov_da 1 10 8; echo end_of_record; } | fixture
cov
ok "At minimum" '[ $rc -eq 0 ] && [[ "$out" == "coverage: 8/10 changed lines (80%), min 80"* ]]'
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov' 'min: 90'
cov; ok "min from the config is used" '[ $rc -eq 1 ] && [[ "$out" == *"min 90"* ]]'

# Lines the report does not list (blank, comments) do not count.
{ echo "SF:src/a.js"; echo "DA:1,1"; echo "DA:2,0"; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov'
cov; ok "only executable changed lines count" '[[ "$out" == "coverage: 1/2 changed lines (50%), min 80"* ]]'

# Modified lines count, deleted ones do not.
new_repo; printf 'old1\nNEW2\n' > "$R/src/old.js"; commit_all
{ echo "SF:src/old.js"; echo "DA:1,0"; echo "DA:2,0"; echo "DA:3,0"; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov'
cov; ok "a modified line counts, unchanged ones do not" '[ $rc -eq 1 ] && [[ "$out" == "coverage: 0/1 changed lines (0%), min 80"* ]] && printf "%s\n" "$out" | grep -qx "uncovered src/old.js:2-2"'
new_repo; printf 'old1\n' > "$R/src/old.js"; commit_all
{ echo "SF:src/old.js"; echo "DA:1,0"; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov'
cov; ok "deletions only: exits 77" '[ $rc -eq 77 ]'

# Renames: a moved file counts only its edited lines.
new_repo; for i in $(seq 1 10); do echo "line$i;"; done > "$R/src/ten.js"; commit_all; git -C "$R" branch -qf main HEAD
git -C "$R" mv src/ten.js src/moved.js; commit_all
{ echo "SF:src/moved.js"; lcov_da 1 10 0; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov'
cov; ok "pure rename: no changed line, exits 77" '[ $rc -eq 77 ]'
sed -i 's/^line5;$/edited5;/' "$R/src/moved.js"; commit_all
cov; ok "rename plus one edit counts that line only" '[ $rc -eq 1 ] && [[ "$out" == "coverage: 0/1 changed lines (0%), min 80"* ]] && printf "%s\n" "$out" | grep -qx "uncovered src/moved.js:5-5"'

# A path with a space, and an added line that starts with "++ ".
new_repo; printf 'a;\n++ b;\nc;\n' > "$R/src/my file.js"; lines 2 > "$R/src/z.js"; commit_all
{ echo "SF:src/my file.js"; lcov_da 1 3 1; echo end_of_record; echo "SF:src/z.js"; lcov_da 1 2 2; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: "cov.info"' 'format: lcov'
cov; ok "a file name with a space is matched" 'printf "%s\n" "$out" | grep -qx "uncovered src/my file.js:2-3"'
ok "an added \"++ \" line is not read as a file header" '[[ "$out" == "coverage: 3/5 changed lines (60%), min 80"* ]]'
cfg 'command: "$0" -c "cp '"$SP/fix-$N"' cov.info"' 'report: cov.info' 'format: lcov'
cov; ok "a quoted value with inner quotes is kept as written" '[[ "$out" == "coverage: 3/5 changed lines (60%), min 80"* ]]'

# Excluded files ignored.
new_repo; mkdir -p "$R/src/generated"; lines 4 > "$R/src/generated/g.js"; commit_all
{ echo "SF:src/generated/g.js"; lcov_da 1 4 0; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov' 'exclude: src/generated/*'
cov; ok "Excluded files ignored" '[ $rc -eq 77 ]'
lines 2 > "$R/src/b.js"; commit_all
{ echo "SF:src/generated/g.js"; lcov_da 1 4 0; echo end_of_record; echo "SF:src/b.js"; lcov_da 1 2 2; echo end_of_record; } | fixture
cov; ok "excluded file dropped next to a counted one" '[ $rc -eq 0 ] && [[ "$out" == "coverage: 2/2 changed lines (100%), min 80"* ]]'

# A report with no file of the change.
{ echo "SF:elsewhere.js"; echo "DA:1,0"; echo end_of_record; } | fixture
cov; ok "report without the change's files exits 77" '[ $rc -eq 77 ] && [[ "$out" == *"no file of the change"* ]]'

# Cobertura report.
new_repo; mkdir -p "$R/pkg"; for i in $(seq 1 14); do echo "x$i = $i"; done > "$R/pkg/mod.py"; commit_all
cat > "$SP/fix-$N" <<EOF
<?xml version="1.0" ?>
<coverage version="7" line-rate="0.5">
  <sources><source>$R</source></sources>
  <packages><package name="pkg"><classes>
    <class name="mod.py" filename="pkg/mod.py">
      <lines>
        <line number="10" hits="3"/>
        <line number="11" hits="1"/>
        <line number="12" hits="0"/>
      </lines>
    </class>
  </classes></package></packages>
</coverage>
EOF
cfg "command: cp $SP/fix-$N coverage.xml" 'report: coverage.xml' 'format: cobertura'
cov; ok "Cobertura report" 'printf "%s\n" "$out" | grep -qx "uncovered pkg/mod.py:12-12" && [[ "$out" == "coverage: 2/3 changed lines (66%), min 80"* ]] && [ $rc -eq 1 ]'
sed -i 's#filename="pkg/mod.py"#filename="mod.py"#; s#<source>.*</source>#<source>'"$R"'/pkg</source>#' "$SP/fix-$N"
cov; ok "Cobertura: filename relative to <source>" 'printf "%s\n" "$out" | grep -qx "uncovered pkg/mod.py:12-12"'
printf 'not xml' > "$SP/fix-$N"
cov; ok "Cobertura: unparsable report exits 77" '[ $rc -eq 77 ]'

# Go profile.
new_repo; mkdir -p "$R/x"; for i in $(seq 1 10); do echo "// l$i"; done > "$R/x/y.go"; commit_all
printf 'mode: set\nx/y.go:5.2,8.3 3 0\nx/y.go:9.1,10.2 1 1\n' > "$SP/fix-$N"
cfg "command: cp $SP/fix-$N coverage.out" 'report: coverage.out' 'format: go'
cov; ok "Go profile" 'printf "%s\n" "$out" | grep -qx "uncovered x/y.go:5-8" && [[ "$out" == "coverage: 2/6 changed lines (33%), min 80"* ]]'
printf 'module example.com/mod\n\ngo 1.22\n' > "$R/go.mod"; commit_all
printf 'mode: atomic\nexample.com/mod/x/y.go:5.2,8.3 3 0\n' > "$SP/fix-$N"
cov; ok "Go profile: module import path mapped to the repo" 'printf "%s\n" "$out" | grep -qx "uncovered x/y.go:5-8"'

# Absolute paths.
new_repo; lines 4 > "$R/src/a.js"; commit_all
{ echo "SF:$R/src/a.js"; lcov_da 1 4 1; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov'
cov; ok "Absolute paths" '[[ "$out" == "coverage: 1/4 changed lines (25%), min 80"* ]] && printf "%s\n" "$out" | grep -qx "uncovered src/a.js:2-4"'

# Base ref: master when there is no main; --base.
new_repo master; lines 2 > "$R/src/a.js"; commit_all
{ echo "SF:src/a.js"; lcov_da 1 2 2; echo end_of_record; } | fixture
cfg "command: cp $SP/fix-$N cov.info" 'report: cov.info' 'format: lcov'
cov; ok "default base falls back to master" '[ $rc -eq 0 ]'
git -C "$R" branch -q mid; lines 3 > "$R/src/c.js"; commit_all
{ echo "SF:src/a.js"; lcov_da 1 2 0; echo end_of_record; echo "SF:src/c.js"; lcov_da 1 3 3; echo end_of_record; } | fixture
cov --base mid; ok "--base <ref> limits the diff to that merge base" '[ $rc -eq 0 ] && [[ "$out" == "coverage: 3/3 changed lines (100%), min 80"* ]]'
cov --base nosuch; ok "unknown --base exits 2" '[ $rc -eq 2 ]'
out=$(cd "$SP" && bash "$COV" --root "$R" --base mid 2>/dev/null); rc=$?
ok "--root runs on another checkout" '[ $rc -eq 0 ]'

# ---------------------------------------------------------------- 2.x agent instructions
RV=$REPO/agents/opsx-reviewer.md
EV=$REPO/agents/opsx-eval.md
# the "What to check" list, up to the next section
wtc=$(awk '/^## What to check/ { t = 1; next } t && /^## / { exit } t' "$RV")
eff=$(printf '%s\n' "$wtc" | grep -i '^[0-9]*\. \*\*Efficiency')
ok "Efficiency step documented" '[ -n "$eff" ] && for p in "query or network call inside a loop" "subprocess spawned per item" "nested scan" "streaming" "repeated work" "not bounded by a small constant"; do [[ "$eff" == *"$p"* ]] || { echo "  missing: $p"; exit 1; }; done'
ok "Severity rule documented" '[[ "$eff" == *design.md* ]] && [[ "$eff" == *budget* ]] && [[ "$eff" == *"P1"*hot*budgeted* ]] && [[ "$eff" == *"P2 otherwise"* ]]'
tst=$(printf '%s\n' "$wtc" | grep '^[0-9]*\. \*\*Tests')
ok "Coverage gate documented" '[[ "$tst" == *"opsx-coverage.sh --base"* ]] && [[ "$tst" == *"exit 1"*P1* ]] && [[ "$tst" == *"exit 77"*P3* ]] && [[ "$tst" == *"exit 0"*summary* ]] && [[ "$tst" == *"min"* ]] && [[ "$tst" == *"exclude"* ]]'
ok "reviewer: P3 in the findings legend" 'grep -q "^P3:" "$RV" && grep -qF "[P0|P1|P2|P3]" "$RV"'
ok "reviewer: no backslash or triple quote (Codex TOML body)" '! grep -qF "\\" "$RV" && ! grep -qF "\"\"\"" "$RV"'
bud=$(awk '/^### Budgeted scenarios/ { t = 1; print; next } t && /^##/ { exit } t' "$EV")
ok "Budget checks documented" 'for p in "10n" "median of 3" "20" "50 ms" "77" "no timing check"; do [[ "$bud" == *"$p"* ]] || { echo "  missing: $p"; exit 1; }; done'
ok "eval: no backslash or triple quote (Codex TOML body)" '! grep -qF "\\" "$EV" && ! grep -qF "\"\"\"" "$EV"'

# ---------------------------------------------------------------- 1.3 install
IH=$SP/ihome; mkdir -p "$IH" "$SP/ibin"
for b in claude node npm codex; do printf '#!/bin/sh\necho 1.0.0\n' > "$SP/ibin/$b"; chmod +x "$SP/ibin/$b"; done
out=$(cd "$REPO" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u GEMINI_HOME -u OPENCODE_CONFIG_DIR -u TMUX -u TMUX_PANE \
     -u SUDO_USER -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u OPSX_MODELS_CONF NO_COLOR=1 \
     HOME="$IH" PATH="$IH/.local/bin:$SP/ibin:/usr/bin:/bin" bash ./install.sh --skip-openspec --skip-graphify \
     --skip-commands --skip-mcp --skip-memory --skip-fork --no-backup </dev/null 2>&1); rc=$?
ok "install exits 0" '[ $rc -eq 0 ] || { printf "%s\n" "$out" | tail -20; false; }'
ok "install: opsx-coverage.sh in ~/.claude/skills/opsx-run/, executable" '[ -x "$IH/.claude/skills/opsx-run/opsx-coverage.sh" ] && cmp -s "$COV" "$IH/.claude/skills/opsx-run/opsx-coverage.sh"'
ok "install: opsx-coverage.sh in every opsx-run dir" 'for d in .claude/skills .cursor/skills .agents/skills .codex/skills .config/opencode/skills .gemini/skills; do [ -x "$IH/$d/opsx-run/opsx-coverage.sh" ] || exit 1; done'
ok "install: reviewer coverage gate reaches every CLI" 'for f in .claude/agents/opsx-reviewer.md .cursor/agents/opsx-reviewer.md .codex/agents/ops-reviewer.toml .config/opencode/agents/ops-reviewer.md .gemini/agents/opsx-reviewer.md; do grep -q "opsx-coverage.sh" "$IH/$f" && grep -q "Efficiency" "$IH/$f" || { echo "  $f"; exit 1; }; done'
ok "install: eval budget rule reaches every CLI" 'for f in .claude/agents/opsx-eval.md .cursor/agents/opsx-eval.md .codex/agents/ops-eval.toml .config/opencode/agents/ops-eval.md .gemini/agents/opsx-eval.md; do grep -q "Budgeted scenarios" "$IH/$f" || { echo "  $f"; exit 1; }; done'
ok "install: Codex agent TOML parses (if tomllib)" '! python3 -c "import tomllib" 2>/dev/null || python3 -I -c "import tomllib,sys; [tomllib.load(open(f,\"rb\")) for f in sys.argv[1:]]" "$IH/.codex/agents/ops-reviewer.toml" "$IH/.codex/agents/ops-eval.toml"'

echo ""
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
