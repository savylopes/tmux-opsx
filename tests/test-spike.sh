#!/usr/bin/env bash
# Scripted tests for the /opsx-spike skill (skills/opsx-spike/SKILL.md): the
# skill text, its shared ## Spike procedure, the pointer from /opsx-plan, and
# the install.sh wiring next to opsx-plan in a scratch HOME. The plan.sh side
# (spike-only plans, list, refusals) is tested in tests/test-plan.sh.
#
# Offline; no real agent CLI; your real HOME is never touched.
# Usage: bash tests/test-spike.sh
# Assertions are eval'd strings, so variables read only there look unused.
# shellcheck disable=SC2034,SC2016
set -u
REPO=$(cd -- "$(dirname -- "$0")/.." && pwd)
SPK=$REPO/skills/opsx-spike/SKILL.md
SK=$REPO/skills/opsx-plan/SKILL.md
P=$REPO/skills/opsx-plan/plan.sh
SP=$(cd -P -- "$(mktemp -d "${TMPDIR:-/tmp}/spike-test.XXXXXX")" && pwd)
trap 'rm -rf "$SP"' EXIT
pass=0; fail=0
ok(){ if (eval "$2"); then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
fm(){ awk '/^---$/{n++; next} n==1{print} n>=2{exit}' "$1"; }
sec(){ awk -v h="$1" '$0 == "## " h { f = 1; next } f && /^## / { exit } f { print }' "$SPK"; }

# ---------------------------------------------------------------- skill text
ok "Frontmatter: name opsx-spike, trigger, description with the triggers" 'fm "$SPK" | grep -qx "name: opsx-spike" && fm "$SPK" | grep -qx "trigger: /opsx-spike" && d=$(fm "$SPK" | grep "^description:") && printf "%s" "$d" | grep -q "/opsx-spike" && printf "%s" "$d" | grep -q "do a spike" && printf "%s" "$d" | grep -q "prove that" && printf "%s" "$d" | grep -q "proof of concept" && [ "${#d}" -le 1100 ]'
sec Usage > "$SP/usage"
ok "Usage documented: question, --network, --timeout, --name, list, inline without a window" 'grep -qxF "/opsx-spike \"<question>\" [--network] [--timeout S] [--name N]" "$SP/usage" && grep -qxF "/opsx-spike list" "$SP/usage" && grep -q -- "--network" "$SP/usage" && grep -q -- "--timeout S" "$SP/usage" && grep -q -- "--name N" "$SP/usage" && grep -q "runs in the calling session" "$SP/usage" && grep -q "without a window" "$SP/usage"'
ok "Usage: the default name is spike- plus a slug of at most 24 characters" 'grep -q "spike-. plus a slug of the question" "$SP/usage" && grep -q "at most 24 characters" "$SP/usage"'
sec Files > "$SP/files"
ok "plan.sh found next to the skill, with a stop message naming install.sh" 'grep -qF "../opsx-plan/plan.sh" "$SP/files" && grep -q "stop and tell the user" "$SP/files" && grep -q "install.sh" "$SP/files" && for d in .claude .cursor .agents .codex .config/opencode .gemini; do grep -q "~/$d/skills/opsx-spike/SKILL.md" "$SP/files" || exit 1; done'
sec Steps > "$SP/steps"
ok "Nothing created before run: plan.sh new and spike new only after run" 'grep -q "Create nothing yet" "$SP/steps" && grep -qF "**\`plan.sh new\` and \`spike new\` run only after the user chose \`run\`.**" "$SP/steps" && grep -qF "\"\$PL\" new '"'"'<name>'"'"' --kind spike --source '"'"'spike:<question>'"'"'" "$SP/steps"'
ok "Steps in order: draft, approve, new --kind spike, procedure, fill the plan file, report" 'awk "/Draft the spike plan/{a=NR} /\\*\\*Approve\\.\\*\\*/{b=NR} /--kind spike/{c=c?c:NR} /Run the spike/{d=NR} /Fill the plan file/{e=NR} /\\*\\*Report\\*\\*/{f=NR} END{exit !(a<b && b<c && c<d && d<e && e<f)}" "$SP/steps"'
ok "Plan file filled: Question, Spike plan, Result from result.md" 'grep -q "## Question" "$SP/steps" && grep -q "## Spike plan" "$SP/steps" && grep -q "## Result" "$SP/steps" && grep -q "result.md" "$SP/steps"'
ok "Same question again: earlier result or --name" 'grep -q "The same question again" "$SP/steps" && grep -q -- "--name" "$SP/steps"'
sec "Spike procedure" > "$SP/proc"
ok "Procedure complete: fields, probe, run | edit | skip, spike new, briefs per CLI, exec.log, done, abort, Repository changes" 'grep -q "hypothesis" "$SP/proc" && grep -q "files it will write" "$SP/proc" && grep -q "pass and fail criterion" "$SP/proc" && grep -q "network: no (default) or yes" "$SP/proc" && grep -q "default 120 s, at most 600 s" "$SP/proc" && grep -q "spike probe \[--network\]" "$SP/proc" && grep -q "\`run | edit | skip\`" "$SP/proc" && grep -q "No spike runs without \`run\`" "$SP/proc" && grep -q "spike new" "$SP/proc" && grep -q "\*\*Claude Code, Cursor CLI, OpenCode\*\*: start one \`ops-spike\` subagent" "$SP/proc" && grep -q "the exact exec line \`<plan.sh> spike exec <plan> <id> -- <command...>\`" "$SP/proc" && grep -q "\*\*Codex CLI, Gemini CLI\*\*: say once that the spike guard does not apply here" "$SP/proc" && grep -q "exec.log" "$SP/proc" && grep -q "spike done" "$SP/proc" && grep -q "spike abort" "$SP/proc" && grep -q "## Repository changes" "$SP/proc"'
ok "Procedure: isolation partial is said plainly, before the choice" 'grep -q "isolation: partial" "$SP/proc" && [ "$(grep -n "spike probe" "$SP/proc" | head -n1 | cut -d: -f1)" -lt "$(grep -n "run | edit | skip" "$SP/proc" | head -n1 | cut -d: -f1)" ]'
ok "Procedure is plan-neutral: <plan>, <id> and \$PL" 'grep -q "<plan>" "$SP/proc" && grep -q "<id>" "$SP/proc" && grep -q "\$PL" "$SP/proc" && ! grep -q "needs-human" "$SP/proc"'
sec Report > "$SP/report"
ok "Report documented: verdict, evidence path, isolation, repository changes, skip" 'grep -q "verdict" "$SP/report" && grep -qF ".opsx/plans/<name>/spikes/s1/" "$SP/report" && grep -q "isolation:" "$SP/report" && grep -q "partial" "$SP/report" && grep -q "## Repository changes" "$SP/report" && grep -q "skip" "$SP/report" && grep -q "nothing was created" "$SP/report"'
ok "List documented: plan.sh list --kind spike" 'sec List | grep -qF "\"\$PL\" list --kind spike"'
ok "Write rule: nothing outside .opsx/plans/ and the spike worktree" 'sec "Write only on command" | grep -q "write nothing outside \`.opsx/plans/\` and the spike worktree"'
ok "Every plan.sh command the skill names exists in --help" '( for c in $(grep -oE "\\\$PL\" [a-z]+" "$SPK" | awk "{print \$2}" | sort -u); do "$P" --help | grep -qE "(^|[ |])$c([ |]|\$)" || { echo "missing: $c"; exit 1; }; done )'

# ---------------------------------------------------------------- the plan skill points here
awk '$0 ~ /^### [0-9]\. Research/ { f = 1; next } f && /^### [0-9]\. / { exit } f { print }' "$SK" > "$SP/plan-research"
ok "Plan skill points to the Spike procedure and keeps fits and the skip rule" 'grep -q "## Spike procedure" "$SP/plan-research" && grep -qF "\$(dirname \"\$PL\")/../opsx-spike/SKILL.md" "$SP/plan-research" && grep -q "fits .<plan>. 1" "$SP/plan-research" && grep -q "needs-human" "$SP/plan-research" && grep -q "spike skipped" "$SP/plan-research"'
ok "Procedure not duplicated: no ops-spike brief wording in the plan skill" 'grep -q "the exact exec line" "$SP/proc" && ! grep -q "the exact exec line" "$SK" && ! grep -q "say once that the spike guard does not apply here" "$SK" && ! grep -q "start one \`ops-spike\` subagent" "$SK"'
ok "Plan skill description names /opsx-spike" 'fm "$SK" | grep "^description:" | grep -q "/opsx-spike"'

# ---------------------------------------------------------------- install
IH=$SP/ihome; mkdir -p "$IH" "$SP/ibin"
for b in claude node npm; do printf '#!/bin/sh\necho 1.0.0\n' > "$SP/ibin/$b"; chmod +x "$SP/ibin/$b"; done
SKILL_DIRS=(.claude/skills .cursor/skills .agents/skills .codex/skills .config/opencode/skills .gemini/skills)
run_install(){
  (cd "$REPO" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u GEMINI_HOME -u OPENCODE_CONFIG_DIR -u TMUX -u TMUX_PANE \
     -u SUDO_USER -u REAL_HOME -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u OPSX_MODELS_CONF \
     HOME="$IH" PATH="$SP/ibin:/usr/bin:/bin" bash ./install.sh --skip-openspec --skip-graphify \
     --skip-commands --skip-mcp --skip-memory --no-backup "$@" </dev/null 2>&1)
}
out=$(run_install); rc=$?
ok "Installed next to opsx-plan: opsx-spike/SKILL.md and opsx-plan/plan.sh in every skill root" '[ $rc -eq 0 ] && [ -f "$IH/.claude/skills/opsx-spike/SKILL.md" ] && [ -f "$IH/.claude/skills/opsx-plan/plan.sh" ] && for d in "${SKILL_DIRS[@]}"; do [ -f "$IH/$d/opsx-spike/SKILL.md" ] && [ -f "$IH/$d/opsx-plan/plan.sh" ] || exit 1; done'
ok "Installed copy equals the repository file" 'cmp -s "$SPK" "$IH/.claude/skills/opsx-spike/SKILL.md"'
ok "The plan skill's pointer resolves in an installed HOME" 'for d in "${SKILL_DIRS[@]}"; do PL=$IH/$d/opsx-plan/plan.sh; f=$(dirname "$PL")/../opsx-spike/SKILL.md; [ -f "$f" ] && grep -q "^## Spike procedure$" "$f" || exit 1; done'
ok "The spike skill finds plan.sh next to it in an installed HOME" 'for d in "${SKILL_DIRS[@]}"; do [ -x "$IH/$d/opsx-spike/../opsx-plan/plan.sh" ] || exit 1; done'
ok "Install: verify reports the opsx-spike files without warnings" 'printf "%s" "$out" | grep -q "opsx-spike/SKILL.md" && ! printf "%s" "$out" | grep -E "missing|not executable" | grep -q "opsx-spike"'
out=$(run_install --uninstall); rc=$?
ok "Uninstall removes every opsx-spike folder" '[ $rc -eq 0 ] && for d in "${SKILL_DIRS[@]}"; do [ ! -e "$IH/$d/opsx-spike" ] && [ ! -e "$IH/$d/opsx-plan" ] || exit 1; done'
rm -rf "$IH"; mkdir -p "$IH"
out=$(run_install --skip-plan); rc=$?
ok "Skipped with the plan skill: no opsx-spike folder in any skill root" '[ $rc -eq 0 ] && for d in "${SKILL_DIRS[@]}"; do [ ! -e "$IH/$d/opsx-spike" ] && [ ! -e "$IH/$d/opsx-plan" ] || exit 1; done && [ -d "$IH/.claude/skills/opsx-questions" ]'
ok "install --help names /opsx-spike under --skip-plan" 'bash "$REPO/install.sh" --help | grep -- "--skip-plan" | grep -q "/opsx-spike"'

# ---------------------------------------------------------------- docs
RD=$REPO/README.md
ok "README: overview tree, install row and section for /opsx-spike" 'sed -n "/^ your dev harness/,/^\`\`\`/p" "$RD" | grep -q "/opsx-spike" && grep -q "^| \`/opsx-spike\` skill" "$RD" && grep -q "^### A single spike (\`/opsx-spike\`)" "$RD" && grep -qF "/opsx-spike \"<question>\" [--network] [--timeout S] [--name N]" "$RD"'

if command -v shellcheck >/dev/null 2>&1; then
  ok "shellcheck clean (this test)" 'shellcheck "$REPO/tests/test-spike.sh"'
fi

echo "---"
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
