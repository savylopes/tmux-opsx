#!/usr/bin/env bash
# Scripted tests for the external agent runner (skills/opsx-run/opsx-runner.sh):
# config discovery, agent modes, the child process contract, credentials without
# leaks, doctor, SKILL.md wiring and install output.
#
# Uses a fake `claude` that records its cwd, arguments, stdin and environment, in
# scratch repos and a scratch HOME. It never calls a real endpoint and never touches
# your config, keychain or tmux session.
# Usage: bash tests/test-runner.sh
# Assertions are eval'd strings, so variables read only there look unused.
# shellcheck disable=SC2034,SC2016,SC2086
set -u
REPO=$(cd -- "$(dirname -- "$0")/.." && pwd)
SELF=$REPO/tests/$(basename -- "$0")
R=$REPO/skills/opsx-run/opsx-runner.sh
SK=$REPO/skills/opsx-run/SKILL.md
SP=$(mktemp -d "${TMPDIR:-/tmp}/runner-test.XXXXXX")
trap 'rm -rf "$SP"' EXIT

mkdir -p "$SP/fakebin" "$SP/home" "$SP/rec"
cat > "$SP/fakebin/claude" <<'EOF'
#!/usr/bin/env bash
# Fake claude: records what the runner gave it, then behaves per FAKE_MODE.
rec=${FAKE_REC:?}
n=$(( $(cat "$rec/count" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$rec/count"
pwd -P > "$rec/cwd"
printf '%s\n' "$@" > "$rec/args"
cat > "$rec/stdin"
{
  echo "BASE=${ANTHROPIC_BASE_URL:-}"
  echo "OPUS=${ANTHROPIC_DEFAULT_OPUS_MODEL:-}"
  echo "SONNET=${ANTHROPIC_DEFAULT_SONNET_MODEL:-}"
  echo "HAIKU=${ANTHROPIC_DEFAULT_HAIKU_MODEL:-}"
  echo "THINK=${MAX_THINKING_TOKENS:-unset}"
  echo "COMPACT=${CLAUDE_CODE_AUTO_COMPACT_WINDOW:-unset}"
  echo "TOKEN=${ANTHROPIC_AUTH_TOKEN:-}"
  echo "APIKEY=${ANTHROPIC_API_KEY:-unset}"
  echo "ADVSTATE=${OPSX_ADVISOR_STATE:-}"
  echo "ADVMAX=${OPSX_ADVISOR_MAX:-}"
  echo "ADVMODEL=${OPSX_ADVISOR_MODEL:-}"
  echo "ADVROOT=${OPSX_ADVISOR_ROOT:-}"
} > "$rec/env"
case ${FAKE_MODE:-ok} in
  ok)   echo "REPORT: all fine"; echo "VERDICT: PASS" ;;
  fail) echo "partial output"; exit 7 ;;
  hang) sleep 60 ;;
  advice) echo 'ADVICE: do the thing' ;;
  testrun)
    echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"Bash","input":{"command":"pnpm vitest run src/x.test.ts"}}]}}'
    echo '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":"Tests  2 failed | 3 passed (5)"}]}}'
    sleep 5; echo '{"type":"result","subtype":"success","num_turns":2,"result":"REPORT: tested"}' ;;
  edits)
    for i in 1 2 3 4 5 6 7; do echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"e'$i'","name":"Edit","input":{"file_path":"/w/foo.test.ts","old_string":"a","new_string":"b"}}]}}'; done
    sleep 5; echo '{"type":"result","subtype":"success","num_turns":7,"result":"REPORT: edited"}' ;;
  improve) printf 'REPORT: improved\nIMPROVEMENTS:\n- the brief never says where metrics.md lives\n- node -e cannot load .ts files\n\nSUMMARY: done\n' ;;
  improvenone) printf 'REPORT: fine\nIMPROVEMENTS: none\n' ;;
  leakimprove) printf 'REPORT: x\nIMPROVEMENTS:\n- saw ANTHROPIC_AUTH_TOKEN=%s in the log\n' "${ANTHROPIC_AUTH_TOKEN:-}" ;;
  noverdict) printf 'REPORT: done\n' ;;
  lintbad) printf 'VERDICT: PASS\nFINDINGS:\n- [P2] F1: no production code was altered\nSUMMARY: fine\n' ;;
  lintgood) printf 'NOTE 1: NOT A DEFECT - a.ts:3 - the expectation follows the spec\nNOTE 2: UNCLEAR - cannot tell\nREAD: a.ts, b.ts, c.ts\nVERDICT: FAIL\nFINDINGS:\n- [P1] F1: wrong sum - a.ts:5 - expected 4, got 5\n- [P2] F2: naming - b.ts:2 - rename\n' ;;
  lintpassp1) printf 'NOTE 1: NOT A DEFECT - a.ts:3 - ok\nNOTE 2: NOT A DEFECT - a.ts:4 - ok\nREAD: a.ts, b.ts, c.ts\nVERDICT: PASS\nFINDINGS:\n- [P1] F1: wrong sum - a.ts:5 - x\n' ;;
  passwithfails) printf 'VERDICT: PASS\nSCORE: 52/71 pass · 19 fail · 0 unverifiable\n' ;;
  passclean) printf 'VERDICT: PASS\nSCORE: 71/71 pass · 0 fail · 0 unverifiable\n' ;;
  skipworkload) printf 'VERDICT: SKIP\nSUMMARY: implementing all of them exceeds the time and tool-usage limits for this run\n' ;;
  skipvalid) printf 'VERDICT: SKIP\nSUMMARY: the diff is markdown only\n' ;;
  midverdict) printf 'REPORT: done. Final result **VERDICT: PASS** (all gates)\n' ;;
  wordverdict) printf 'REPORT: the verdict: nothing decided yet\n' ;;
  repeat)
    for i in 1 2 3 4 5 6 7 8; do echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"pnpm vitest run x.test.ts"}}]}}'; done
    sleep 5; echo '{"type":"result","subtype":"success","num_turns":8,"result":"REPORT: looped"}' ;;
  flaky)
    if [ "$n" -eq 1 ]; then
      echo '{"type":"result","subtype":"error_during_execution","is_error":true,"result":"API Error: 429 rate limit exceeded"}'; exit 1
    fi
    echo '{"type":"result","subtype":"success","num_turns":1,"result":"REPORT: after retry"}' ;;
  always429)
    echo '{"type":"result","subtype":"error_during_execution","is_error":true,"result":"API Error: 429 rate limit exceeded"}'; exit 1 ;;
  holdslot)
    sleep "${FAKE_SLEEP:-4}"; echo '{"type":"result","subtype":"success","num_turns":1,"result":"REPORT: held"}' ;;
  burst)
    for i in 1 2 3 4 5 6; do echo '{"type":"assistant","message":{"content":[{"type":"text","text":"burst"}]}}'; done
    sleep 3; echo '{"type":"result","subtype":"success","num_turns":6,"result":"REPORT: paced"}' ;;
  leakmany)
    for i in $(seq 1 3000); do printf '{"type":"user","message":{"content":[{"type":"tool_result","content":"env: ANTHROPIC_AUTH_TOKEN=%s line %s"}]}}\n' "${ANTHROPIC_AUTH_TOKEN:-}" "$i"; done
    printf '{"type":"result","subtype":"success","num_turns":1,"result":"REPORT: big %s"}\n' "${ANTHROPIC_AUTH_TOKEN:-}" ;;
  leaksleep)
    printf '{"type":"assistant","message":{"content":[{"type":"text","text":"my env has %s"}]}}\n' "${ANTHROPIC_AUTH_TOKEN:-}"
    sleep 8
    echo '{"type":"result","subtype":"success","num_turns":1,"result":"REPORT: late"}' ;;
  silent)
    echo '{"type":"assistant","message":{"content":[{"type":"text","text":"about to think hard"},{"type":"tool_use","name":"Bash","input":{"command":"pnpm test"}}]}}'
    sleep 60 ;;
  chatty)
    for i in 1 2 3 4 5 6; do printf '{"type":"assistant","message":{"content":[{"type":"text","text":"step %s"}]}}\n' "$i"; sleep 1; done
    echo '{"type":"result","subtype":"success","num_turns":6,"result":"REPORT: chatty done"}' ;;
  pong) echo pong ;;
  stream)
    echo '{"type":"system","subtype":"init"}'
    echo '{"type":"assistant","message":{"content":[{"type":"text","text":"starting work"},{"type":"tool_use","name":"Bash","input":{"command":"ls src"}}]}}'
    echo '{"type":"user","message":{"content":[{"type":"tool_result","content":"file-a file-b"}]}}'
    sleep "${FAKE_SLEEP:-0}"
    echo '{"type":"result","subtype":"success","num_turns":2,"result":"REPORT: streamed\nVERDICT: PASS"}' ;;
  leakstream) printf '{"type":"assistant","message":{"content":[{"type":"text","text":"tok %s"}]}}\n' "${ANTHROPIC_AUTH_TOKEN:-}"; printf '{"type":"result","subtype":"success","num_turns":1,"result":"leaked %s"}\n' "${ANTHROPIC_AUTH_TOKEN:-}" ;;
  leak) echo "token is ${ANTHROPIC_AUTH_TOKEN:-}"; echo "stderr token ${ANTHROPIC_AUTH_TOKEN:-}" >&2 ;;
esac
EOF
chmod +x "$SP/fakebin/claude"
export HOME=$SP/home FAKE_REC=$SP/rec
export PATH=$SP/fakebin:$PATH
unset ANTHROPIC_BASE_URL ANTHROPIC_AUTH_TOKEN ANTHROPIC_DEFAULT_OPUS_MODEL XDG_CONFIG_HOME TMUX TMUX_PANE
export TMPDIR=$SP/tmp; mkdir -p "$TMPDIR"
SECRET=sk-test-SECRET-1234567890

pass=0; fail=0
ok(){ if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
calls(){ cat "$SP/rec/count" 2>/dev/null || echo 0; }
reset(){ rm -f "$SP/rec"/*; }
envv(){ awk -F= -v k="$1" '$1==k{sub(/^[^=]*=/,""); print; exit}' "$SP/rec/env"; }
mkrepo(){ # mkrepo <dir> <yaml-body-or-empty>
  mkdir -p "$1/openspec"; git -C "$1" init -q 2>/dev/null
  printf 'schema: spec-driven\ncontext: |\n  Purpose: a block\n    opsx:\n      runner: not-real\nrules:\n  x: y\n' > "$1/openspec/config.yaml"
  [ -n "${2:-}" ] && printf '%s\n' "$2" >> "$1/openspec/config.yaml"
  return 0
}
CFG_FULL='opsx:
  runner:
    base_url: https://llm.example:4443   # a comment
    auth_token_env: TEST_RUNNER_TOKEN
    timeout: 60
    max_turns: 9
    models:
      opus: qwen3-coder:30b-a3b-q8_0
      sonnet: "gpt-oss:120b"
    agents:
      applier: external
      eval: external
      reviewer: external
      qa: inline
    agent_models:
      reviewer: sonnet'
export TEST_RUNNER_TOKEN=$SECRET

# ================================================================ plan / config discovery
mkrepo "$SP/none" ""
out=$(cd "$SP/none" && bash "$R" plan 2>&1); rc=$?
ok "no opsx.runner key: exit 0" '[ $rc -eq 0 ]'
ok "no opsx.runner key: all five inline" '[ "$(printf "%s\n" "$out" | grep -c " inline$")" -eq 5 ] && ! printf "%s\n" "$out" | grep -q external'

mkdir -p "$SP/empty"
out=$(cd "$SP/empty" && bash "$R" plan 2>&1); rc=$?
ok "no config file at all: exit 0, all inline" '[ $rc -eq 0 ] && [ "$(printf "%s\n" "$out" | grep -c " inline$")" -eq 5 ]'

mkrepo "$SP/full" "$CFG_FULL"
mkdir -p "$SP/full/src/deep"
out=$(cd "$SP/full/src/deep" && bash "$R" plan 2>&1); rc=$?
ok "config found from a subdirectory" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qx "applier external"'
ok "mixed modes, unset agent is inline" 'printf "%s\n" "$out" | grep -qx "eval external" && printf "%s\n" "$out" | grep -qx "reviewer external" && printf "%s\n" "$out" | grep -qx "qa inline" && printf "%s\n" "$out" | grep -qx "security inline"'
ok "block scalar and other keys are ignored" '! printf "%s\n" "$out" | grep -qi "warning\|not-real"'

( cd "$SP/full" && git add -A >/dev/null 2>&1 && git -c user.email=t@t -c user.name=t commit -qm init --allow-empty ) 2>/dev/null
git -C "$SP/full" rm -q --cached openspec/config.yaml 2>/dev/null
git -C "$SP/full" -c user.email=t@t -c user.name=t commit -qm "untrack config" 2>/dev/null
git -C "$SP/full" worktree add -q "$SP/wt-full" -b opsx/x 2>/dev/null
out=$(cd "$SP/wt-full" && bash "$R" plan 2>&1); rc=$?
ok "worktree without config falls back to the main checkout" '[ -d "$SP/wt-full" ] && [ ! -f "$SP/wt-full/openspec/config.yaml" ] && [ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qx "applier external"'

mkrepo "$SP/bad" 'opsx:
  runner:
    agents:
      applier: remote'
out=$(cd "$SP/bad" && bash "$R" plan 2>&1); rc=$?
ok "invalid mode: non-zero and names the key" '[ $rc -ne 0 ] && printf "%s\n" "$out" | grep -q "opsx.runner.agents.applier"'

mkrepo "$SP/lit" 'opsx:
  runner:
    base_url: https://x
    auth_token: sk-literal-secret
    agents:
      applier: external'
out=$(cd "$SP/lit" && bash "$R" plan 2>&1); rc=$?
ok "literal auth_token rejected by plan" '[ $rc -ne 0 ] && printf "%s\n" "$out" | grep -q "auth_token_env" && ! printf "%s\n" "$out" | grep -q "sk-literal-secret"'
echo "x" > "$SP/b.txt"; reset
out=$(cd "$SP/lit" && bash "$R" agent applier --brief-file "$SP/b.txt" 2>&1); rc=$?
ok "literal auth_token rejected by agent, claude not started" '[ $rc -ne 0 ] && [ "$(calls)" -eq 0 ]'

mkrepo "$SP/envsecret" 'opsx:
  runner:
    base_url: https://x
    auth_token_env: TEST_RUNNER_TOKEN
    env:
      ANTHROPIC_API_KEY: sk-literal
    agents:
      applier: external'
out=$(cd "$SP/envsecret" && bash "$R" plan 2>&1); rc=$?
ok "secret-looking env key rejected" '[ $rc -ne 0 ] && printf "%s\n" "$out" | grep -q "env.ANTHROPIC_API_KEY"'

mkrepo "$SP/list" 'opsx:
  runner:
    agents:
      - applier'
out=$(cd "$SP/list" && bash "$R" plan 2>&1); rc=$?
ok "unsupported list syntax reports the line" '[ $rc -ne 0 ] && printf "%s\n" "$out" | grep -q "lists"'

if command -v openspec >/dev/null 2>&1; then
  ok "openspec still accepts a config with opsx.runner" '(cd "$SP/full" && git checkout -q -- . 2>/dev/null; mkdir -p openspec/changes openspec/specs; openspec list --json >/dev/null 2>&1 || cd "$SP/none" && openspec list --json >/dev/null 2>&1)'
fi

# ================================================================ agent: child process contract
printf 'do the work\nline two\n' > "$SP/brief.txt"
mkdir -p "$SP/full/openspec" ; printf 'schema: spec-driven\n%s\n' "$CFG_FULL" > "$SP/full/openspec/config.yaml"
mkdir -p "$SP/wt-run"
reset
out=$(cd "$SP/full" && FAKE_MODE=ok bash "$R" agent reviewer --brief-file "$SP/brief.txt" --cwd "$SP/wt-run" --log-dir "$SP/logs" 2>"$SP/err"); rc=$?
ok "report goes to stdout, exit 0" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "VERDICT: PASS" && printf "%s\n" "$out" | grep -q "REPORT: all fine"'
ok "claude ran in --cwd" '[ "$(cat "$SP/rec/cwd")" = "$(cd "$SP/wt-run" && pwd -P)" ]'
ok "brief arrives on stdin" '[ "$(cat "$SP/rec/stdin")" = "$(cat "$SP/brief.txt")" ]'
ok "args: -p --agent ops-reviewer --model sonnet" 'grep -qx -- "-p" "$SP/rec/args" && grep -qx -- "--agent" "$SP/rec/args" && grep -qx "ops-reviewer" "$SP/rec/args" && grep -qx -- "--model" "$SP/rec/args" && grep -qx "sonnet" "$SP/rec/args"'
ok "args: bypass permissions and turn cap from config" 'grep -qx "bypassPermissions" "$SP/rec/args" && grep -qx -- "--max-turns" "$SP/rec/args" && grep -qx "9" "$SP/rec/args"'
ok "a log path is reported on stderr" 'grep -q "^# log: $SP/logs/reviewer-" "$SP/err" && ls "$SP/logs"/reviewer-*.log >/dev/null 2>&1'

reset
(cd "$SP/full" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" >/dev/null 2>&1)
ok "agent without an alias gets no --model" '! grep -qx -- "--model" "$SP/rec/args" && grep -qx "ops-applier" "$SP/rec/args"'
ok "default cwd is the project root" '[ "$(cat "$SP/rec/cwd")" = "$(cd "$SP/full" && pwd -P)" ]'

reset
out=$(cd "$SP/full" && bash "$R" agent qa --brief-file "$SP/brief.txt" 2>&1); rc=$?
ok "inline agent refused with exit 2, claude not started" '[ $rc -eq 2 ] && [ "$(calls)" -eq 0 ] && printf "%s\n" "$out" | grep -q "not external"'
out=$(cd "$SP/full" && bash "$R" agent nobody --brief-file "$SP/brief.txt" 2>&1); rc=$?
ok "unknown agent: exit 2" '[ $rc -eq 2 ]'
out=$(cd "$SP/full" && bash "$R" agent applier 2>&1); rc=$?
ok "missing brief file: exit 2" '[ $rc -eq 2 ]'

reset
out=$(cd "$SP/full" && FAKE_MODE=fail bash "$R" agent applier --brief-file "$SP/brief.txt" 2>&1); rc=$?
ok "claude failure status is passed on, output kept" '[ $rc -eq 7 ] && printf "%s\n" "$out" | grep -q "partial output"'

mkrepo "$SP/tmo" 'opsx:
  runner:
    base_url: https://x
    auth_token_env: TEST_RUNNER_TOKEN
    timeout: 2
    agents:
      applier: external'
reset; t0=$(date +%s)
out=$(cd "$SP/tmo" && FAKE_MODE=hang bash "$R" agent applier --brief-file "$SP/brief.txt" 2>&1); rc=$?
t1=$(date +%s)
ok "timeout: exit 124, says timed out, stops the process" '[ $rc -eq 124 ] && printf "%s\n" "$out" | grep -q "timed out" && [ $((t1-t0)) -lt 20 ]'

# ================================================================ environment
reset
(cd "$SP/full" && ANTHROPIC_API_KEY=real-anthropic-key FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" >/dev/null 2>&1)
ok "child env: base url" '[ "$(envv BASE)" = "https://llm.example:4443" ]'
ok "child env: alias models" '[ "$(envv OPUS)" = "qwen3-coder:30b-a3b-q8_0" ] && [ "$(envv SONNET)" = "gpt-oss:120b" ] && [ -z "$(envv HAIKU)" ]'
ok "child env: thinking disabled by default" '[ "$(envv THINK)" = "0" ]'
ok "child never sees the caller API key" '[ "$(envv APIKEY)" = "unset" ]'
ok "caller environment unchanged" '[ -z "${ANTHROPIC_BASE_URL:-}" ] && [ -z "${ANTHROPIC_DEFAULT_OPUS_MODEL:-}" ]'

mkrepo "$SP/extra" 'opsx:
  runner:
    base_url: https://x
    auth_token_env: TEST_RUNNER_TOKEN
    env:
      CLAUDE_CODE_AUTO_COMPACT_WINDOW: 100000
      MAX_THINKING_TOKENS: 5
    agents:
      applier: external'
reset
(cd "$SP/extra" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" >/dev/null 2>&1)
ok "config env adds and overrides child variables" '[ "$(envv COMPACT)" = "100000" ] && [ "$(envv THINK)" = "5" ]'

# ================================================================ credentials
ok "token from the env var reaches the child as ANTHROPIC_AUTH_TOKEN" '[ "$(envv TOKEN)" = "$SECRET" ]'

reset
out=$(cd "$SP/full" && env -u TEST_RUNNER_TOKEN bash "$R" agent applier --brief-file "$SP/brief.txt" 2>&1); rc=$?
ok "missing credential: exit 3, names the reference, no claude" '[ $rc -eq 3 ] && printf "%s\n" "$out" | grep -q "TEST_RUNNER_TOKEN" && [ "$(calls)" -eq 0 ]'

reset; rm -rf "$SP/logs"
out=$(cd "$SP/full" && FAKE_MODE=leak bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/logs" 2>"$SP/err2"); rc=$?
ok "token is scrubbed from stdout, stderr and the log" '! printf "%s\n" "$out" | grep -q "$SECRET" && ! grep -q "$SECRET" "$SP/err2" && ! grep -rq "$SECRET" "$SP/logs" && printf "%s\n" "$out" | grep -q "\*\*\*"'
ok "log file is private" '[ "$(stat -f %Lp "$SP/logs"/applier-*.log 2>/dev/null || stat -c %a "$SP/logs"/applier-*.log)" = "600" ]'

# keychain / secret-tool path (fake secret-tool on Linux-style PATH)
cat > "$SP/fakebin/secret-tool" <<EOF
#!/usr/bin/env bash
[ "\$1" = lookup ] && [ "\$2" = service ] && [ "\$3" = "svc-ok" ] && printf '%s' "$SECRET-kc"
exit 0
EOF
chmod +x "$SP/fakebin/secret-tool"
mkrepo "$SP/kc" 'opsx:
  runner:
    base_url: https://x
    auth_token_keychain: svc-ok
    agents:
      applier: external'
reset
(cd "$SP/kc" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" >/dev/null 2>&1)
if [ "$(uname)" != Darwin ]; then
  ok "keychain service (secret-tool) supplies the token" '[ "$(envv TOKEN)" = "$SECRET-kc" ]'
else
  ok "keychain reference on macOS does not crash without an entry" '[ "$(calls)" -eq 0 ] || [ "$(envv TOKEN)" != "" ]'
fi

# ================================================================ doctor
reset
out=$(cd "$SP/full" && bash "$R" doctor 2>&1); rc=$?
ok "doctor shows endpoint, modes and credential found" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "https://llm.example:4443" && printf "%s\n" "$out" | grep -q "applier .*external" && printf "%s\n" "$out" | grep -q "credential: found"'
ok "doctor never prints the secret" '! printf "%s\n" "$out" | grep -q "$SECRET"'
ok "doctor without --ping starts no claude" '[ "$(calls)" -eq 0 ]'
out=$(cd "$SP/none" && bash "$R" doctor 2>&1); rc=$?
ok "doctor with no runner config says so" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "not configured"'
reset
out=$(cd "$SP/full" && FAKE_MODE=ok bash "$R" doctor --ping 2>&1); rc=$?
ok "doctor --ping starts exactly one claude and reports its status" '[ "$(calls)" -eq 1 ] && printf "%s\n" "$out" | grep -q "ping: *exit 0" && ! printf "%s\n" "$out" | grep -q "$SECRET"'

# ================================================================ wiring: SKILL.md, launcher, install
ok "SKILL.md documents plan and the RUNNER block" 'grep -q "opsx-runner.sh plan" "$SK" && grep -q "RUNNER block" "$SK"'
ok "SKILL.md: external agents are not spawned through the Agent tool" 'grep -q "Do NOT spawn ops-<agent> with the Agent/Task tool" "$SK"'
ok "SKILL.md: exit codes and no fallback" 'grep -q "Exit 124" "$SK" && grep -q "never fall back to the Agent tool" "$SK"'
ok "README documents the runner and the test" 'grep -q "External agent runner" "$REPO/README.md" && grep -q "tests/test-runner.sh" "$REPO/README.md"'

IH=$SP/ihome; mkdir -p "$IH" "$SP/ibin"
TMUXDIR=$(dirname "$(command -v tmux 2>/dev/null || echo /usr/bin/tmux)")
for b in claude node npm; do printf '#!/bin/sh\necho 1.0.0\n' > "$SP/ibin/$b"; chmod +x "$SP/ibin/$b"; done
inst=$(cd "$REPO" && env -u CLAUDE_CONFIG_DIR -u CODEX_HOME -u GEMINI_HOME -u OPENCODE_CONFIG_DIR -u TMUX -u TMUX_PANE \
   -u SUDO_USER -u REAL_HOME -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME -u OPSX_MODELS_CONF \
   HOME="$IH" PATH="$SP/ibin:$TMUXDIR:/usr/bin:/bin" bash ./install.sh --skip-openspec --skip-graphify \
   --skip-commands --skip-mcp --skip-memory --skip-fork --no-backup 2>&1); rc=$?
ok "install exits 0" '[ $rc -eq 0 ]'
ok "install: opsx-runner.sh executable in the opsx-run skill dir" '[ -x "$IH/.claude/skills/opsx-run/opsx-runner.sh" ]'
ok "install: opsx-advisor.sh executable next to the runner" '[ -x "$IH/.claude/skills/opsx-run/opsx-advisor.sh" ] && [ -x "$IH/.agents/skills/opsx-run/opsx-advisor.sh" ]'
ok "install: also in the other CLIs opsx-run dirs" '[ -x "$IH/.cursor/skills/opsx-run/opsx-runner.sh" ] && [ -x "$IH/.agents/skills/opsx-run/opsx-runner.sh" ]'
if [ -x "$IH/.local/bin/opsx" ] || [ -x "$IH/bin/opsx" ]; then
  L=$IH/.local/bin/opsx; [ -x "$L" ] || L=$IH/bin/opsx
  out=$(cd "$SP/full" && HOME="$IH" bash "$L" runner plan 2>&1); rc=$?
  ok "opsx runner plan dispatches to the installed script" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -qx "applier external"'
else
  ok "opsx launcher installed" 'false'
fi

# ================================================================ live stream and status
reset
SLOGS=$SP/slogs
out=$(cd "$SP/full" && FAKE_MODE=stream bash "$R" agent reviewer --brief-file "$SP/brief.txt" --log-dir "$SLOGS" 2>"$SP/serr"); rc=$?
ok "stream: claude gets stream-json and --verbose" 'grep -qx "stream-json" "$SP/rec/args" && grep -qx -- "--verbose" "$SP/rec/args"'
ok "stream: stdout is the result text, not raw events" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "REPORT: streamed" && ! printf "%s\n" "$out" | grep -q "\"type\""'
ok "stream: live path reported on stderr and file kept" 'L=$(sed -n "s/^# live: //p" "$SP/serr"); [ -f "$L" ] && grep -q "\"type\":\"result\"" "$L"'
ok "stream: live file is owner-only" 'L=$(sed -n "s/^# live: //p" "$SP/serr"); [ "$(stat -f %Lp "$L" 2>/dev/null || stat -c %a "$L")" = 600 ]'
out=$(cd "$SP/full" && bash "$R" status reviewer --log-dir "$SLOGS" 2>&1); rc=$?
ok "status: finished, counts turns and tools" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "state:     finished" && printf "%s\n" "$out" | grep -q "1 assistant turns, 1 tool calls"'
ok "status: shows the last events" 'printf "%s\n" "$out" | grep -q "tool:   Bash ls src" && printf "%s\n" "$out" | grep -q "say:    starting work" && printf "%s\n" "$out" | grep -q "RESULT: success"'
out=$(cd "$SP/full" && bash "$R" status nobody --log-dir "$SLOGS" 2>&1); rc=$?
ok "status: no stream for that agent exits 1" '[ $rc -eq 1 ]'

# status while the call is still running (events appear before it finishes)
reset
( cd "$SP/full" && FAKE_MODE=stream FAKE_SLEEP=6 bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SLOGS" >/dev/null 2>&1 ) &
BG=$!
sleep 2
out=$(cd "$SP/full" && bash "$R" status applier --log-dir "$SLOGS" 2>&1); rc=$?
ok "status while running: running, partial events visible" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "state:     running" && printf "%s\n" "$out" | grep -q "say:    starting work"'
wait "$BG"

# stream: false falls back to plain text
mkdir -p "$SP/nostream/openspec"; printf 'schema: spec-driven\n%s\n' "$(printf '%s\n    stream: false' "$CFG_FULL")" > "$SP/nostream/openspec/config.yaml"
reset
out=$(cd "$SP/nostream" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/nlogs" 2>"$SP/nserr"); rc=$?
ok "stream: false uses text format and no live file" 'grep -qx "text" "$SP/rec/args" && ! grep -q "^# live:" "$SP/nserr" && printf "%s\n" "$out" | grep -q "VERDICT: PASS"'

# the token never lands in the live file
reset
out=$(cd "$SP/full" && FAKE_MODE=leakstream bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SLOGS" 2>"$SP/lerr"); rc=$?
ok "stream: token scrubbed from live file and stdout" 'L=$(sed -n "s/^# live: //p" "$SP/lerr"); ! grep -q "$SECRET" "$L" && ! printf "%s\n" "$out" | grep -q "$SECRET"'


# ================================================================ advisor (external agents only)
CFG_ADV=$(printf '%s\n    advisor:\n      enabled: true\n      model: opus\n      max_calls: 2\n      timeout: 30\n      agents:\n        reviewer: false' "$CFG_FULL")
mkdir -p "$SP/adv/openspec"; printf 'schema: spec-driven\n%s\n' "$CFG_ADV" > "$SP/adv/openspec/config.yaml"
ADVSH=$REPO/skills/opsx-run/opsx-advisor.sh

reset
out=$(cd "$SP/adv" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/alogs" 2>"$SP/aerr"); rc=$?
ok "advisor: exported to an external agent (state, max, model, root)" '[ $rc -eq 0 ] && grep -q "^ADVSTATE=.*applier-.*advisor.count$" "$SP/rec/env" && grep -qx "ADVMAX=2" "$SP/rec/env" && grep -qx "ADVMODEL=opus" "$SP/rec/env" && grep -q "^ADVROOT=" "$SP/rec/env"'
ok "advisor: brief gains the advisor rule with the script path and budget" 'grep -q "^ADVISOR (budget 2 calls" "$SP/rec/stdin" && grep -q "opsx-advisor.sh" "$SP/rec/stdin" && grep -q "do the work" "$SP/rec/stdin"'
ok "advisor: rule comes first and asks to plan complex parts up front" '[ "$(head -1 "$SP/rec/stdin" | cut -c1-8)" = "ADVISOR " ] && grep -q "Before you start each group of tasks" "$SP/rec/stdin" && grep -q "two failed attempts" "$SP/rec/stdin" && grep -q "how many advisor calls you made" "$SP/rec/stdin" && [ "$(grep -n "^--- TASK BRIEF ---" "$SP/rec/stdin" | cut -d: -f1)" -lt "$(grep -n "do the work" "$SP/rec/stdin" | cut -d: -f1)" ]'
ok "advisor: stderr reports on and the calls used" 'grep -q "^# advisor: on" "$SP/aerr" && grep -q "^# advisor: 0 of 2 calls used" "$SP/aerr"'
reset
(cd "$SP/adv" && FAKE_MODE=ok bash "$R" agent reviewer --brief-file "$SP/brief.txt" >/dev/null 2>&1)
ok "advisor: per-agent false leaves that agent without it" '! grep -q "^ADVSTATE=." "$SP/rec/env" && ! grep -q "ADVISOR (budget" "$SP/rec/stdin"'
reset
(cd "$SP/full" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" >/dev/null 2>&1)
ok "advisor: off by default, nothing exported, brief unchanged" '! grep -q "^ADVSTATE=." "$SP/rec/env" && [ "$(cat "$SP/rec/stdin")" = "$(cat "$SP/brief.txt")" ]'
bad=$(printf '%s\n' "$CFG_FULL"; printf '    advisor:\n      enabled: maybe')
mkrepo "$SP/advbad" "$bad"
out=$(cd "$SP/advbad" && bash "$R" plan 2>&1); rc=$?
ok "advisor: invalid enabled value is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "advisor.enabled"'
out=$(cd "$SP/adv" && bash "$R" doctor 2>&1)
ok "doctor reports the advisor and the model per external agent" 'printf "%s\n" "$out" | grep -q "^advisor:   on, budget 2 calls, timeout 30s" && printf "%s\n" "$out" | grep -q "^advisor:   applier   model opus" && printf "%s\n" "$out" | grep -q "^advisor:   reviewer  off"'

# advisor model per agent: flag > project agent_models > project model > models.conf > fable
advmodel() { # advmodel <config-dir> <agent> [extra runner args...]: model the child was given
  local d=$1 a=$2; shift 2
  reset
  (cd "$d" && FAKE_MODE=ok bash "$R" agent "$a" --brief-file "$SP/brief.txt" --log-dir "$SP/mlogs" "$@" >/dev/null 2>&1)
  sed -n 's/^ADVMODEL=//p' "$SP/rec/env"
}
CFG_ADV0=$(printf '%s\n    advisor:\n      enabled: true' "$CFG_FULL")
mkdir -p "$SP/adv0/openspec"; printf 'schema: spec-driven\n%s\n' "$CFG_ADV0" > "$SP/adv0/openspec/config.yaml"
ok "advisor model: nothing configured -> shipped default fable" '[ "$(advmodel "$SP/adv0" applier)" = fable ]'
mkdir -p "$SP/home/.config/tmux-opsx"; printf 'advisor.applier = sonnet\nadvisor.eval = opus\n' > "$SP/home/.config/tmux-opsx/models.conf"
ok "advisor model: user models.conf overrides single agents, the rest keep the shipped default" '[ "$(advmodel "$SP/adv0" applier)" = sonnet ] && [ "$(advmodel "$SP/adv0" reviewer)" = fable ]'
CFG_ADV1=$(printf '%s\n    advisor:\n      enabled: true\n      model: opus\n      agent_models:\n        applier: haiku' "$CFG_FULL")
mkdir -p "$SP/adv1/openspec"; printf 'schema: spec-driven\n%s\n' "$CFG_ADV1" > "$SP/adv1/openspec/config.yaml"
ok "advisor model: project advisor.model beats models.conf" '[ "$(advmodel "$SP/adv1" reviewer)" = opus ]'
ok "advisor model: project agent_models beats advisor.model" '[ "$(advmodel "$SP/adv1" applier)" = haiku ]'
ok "advisor model: --advisor-model beats everything" '[ "$(advmodel "$SP/adv1" applier --advisor-model sonnet)" = sonnet ]'
rm -f "$SP/home/.config/tmux-opsx/models.conf"
bad=$(printf '%s\n    advisor:\n      enabled: true\n      agent_models:\n        nobody: opus' "$CFG_FULL"); mkrepo "$SP/advbad2" "$bad"
out=$(cd "$SP/advbad2" && bash "$R" plan 2>&1); rc=$?
ok "advisor model: unknown agent in agent_models is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "advisor.agent_models.nobody"'
bad=$(printf '%s\n    advisor:\n      enabled: true\n      agent_models:\n        applier: "bad model"' "$CFG_FULL"); mkrepo "$SP/advbad3" "$bad"
out=$(cd "$SP/advbad3" && bash "$R" plan 2>&1); rc=$?
ok "advisor model: invalid model name is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "not a valid model name"'
out=$(skills_models=$("$REPO/skills/opsx-run/opsx-window.sh" models --agent-cli claude --all 2>&1); printf '%s' "$skills_models")
ok "advisor.* lines in models.conf do not disturb the sub-agent model resolver" 'printf "%s\n" "$out" | grep -q "^applier opus" && ! printf "%s\n" "$out" | grep -qi "warn"'

# ================================================================ stuck detection from the event stream
mkcfg() { # mkcfg <dir> <extra runner lines...>; a "timeout: N" line replaces the base timeout
  local d=$1 base=$CFG_FULL l extra=""
  shift
  for l in "$@"; do
    if [[ $l == "timeout: "* ]]; then
      base=$(printf '%s\n' "$base" | sed "s/^    timeout: .*/    $l/")
    else
      extra="$extra"$'\n'"    $l"
    fi
  done
  mkdir -p "$d/openspec"
  printf 'schema: spec-driven\n%s%s\n' "$base" "$extra" > "$d/openspec/config.yaml"
}
mkcfg "$SP/st1" "stall_timeout: 3"
reset
t0=$(date +%s)
out=$(cd "$SP/st1" && FAKE_MODE=silent bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/stlogs" 2>"$SP/sterr"); rc=$?
t1=$(date +%s)
ok "stall: a call with no new event for stall_timeout ends with exit 125" '[ $rc -eq 125 ]'
ok "stall: ended long before the total timeout" '[ $((t1 - t0)) -lt 20 ]'
ok "stall: stderr says it looked stuck and shows the last events" 'grep -q "looked stuck: no new event for 3s" "$SP/sterr" && grep -q "say:    about to think hard" "$SP/sterr" && grep -q "tool:   Bash pnpm test" "$SP/sterr"'
ok "stall: the partial report still reaches stdout" 'printf "%s\n" "$out" | grep -q "about to think hard"'
reset
out=$(cd "$SP/st1" && FAKE_MODE=chatty bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/stlogs" 2>/dev/null); rc=$?
ok "stall: a call that keeps emitting events is never judged stuck, even when longer than stall_timeout" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "chatty done"'
mkcfg "$SP/st0" "stall_timeout: 0" "timeout: 4"
reset
out=$(cd "$SP/st0" && FAKE_MODE=silent bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/stlogs" 2>&1); rc=$?
ok "stall: stall_timeout 0 turns it off, only the total timeout applies (124)" '[ $rc -eq 124 ] && ! printf "%s\n" "$out" | grep -q "looked stuck"'
mkcfg "$SP/stadv" "stall_timeout: 3" "advisor:" "  enabled: true" "  timeout: 10"
out=$(cd "$SP/stadv" && bash "$R" doctor 2>&1)
ok "doctor shows stall_timeout" 'printf "%s\n" "$out" | grep -q "stall_timeout: 3s"'
mkcfg "$SP/stbad" "stall_timeout: soon"
out=$(cd "$SP/stbad" && bash "$R" plan 2>&1); rc=$?
ok "stall: a non-numeric stall_timeout is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "stall_timeout"'
mkcfg "$SP/ststream" "stall_timeout: 3" "stream: false" "timeout: 5"
reset
out=$(cd "$SP/ststream" && FAKE_MODE=silent bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/stlogs" 2>&1); rc=$?
ok "stall: without the stream there are no events to judge, so only the total timeout applies" '[ $rc -eq 124 ]'

# ================================================================ the token never lands in the stream, and masking is fast
reset
t0=$(date +%s)
out=$(cd "$SP/full" && FAKE_MODE=leakmany bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/biglogs" 2>"$SP/bigerr"); rc=$?
t1=$(date +%s)
ok "big stream with the token on 3000 lines: finishes fast (bash string substitution took half an hour)" '[ $rc -eq 0 ] && [ $((t1 - t0)) -lt 30 ]'
ok "big stream: token is in neither stdout nor stderr nor the log nor the stream file" 'L=$(sed -n "s/^# live: //p" "$SP/bigerr"); G=$(sed -n "s/^# log: //p" "$SP/bigerr"); ! printf "%s\n" "$out" | grep -qF "$SECRET" && ! grep -qF "$SECRET" "$SP/bigerr" "$L" "$G" && grep -q "ANTHROPIC_AUTH_TOKEN=\*\*\* line 3000" "$L"'
ok "big stream: the report still arrives" 'printf "%s\n" "$out" | grep -q "REPORT: big"'
reset
( cd "$SP/full" && FAKE_MODE=leaksleep bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/livelogs" >/dev/null 2>&1 ) &
BG=$!
sleep 3
LIVE=$(ls -t "$SP/livelogs"/*.stream 2>/dev/null | head -1)
ok "live stream mid-run already holds the masked token only" '[ -n "$LIVE" ] && grep -q "my env has \*\*\*" "$LIVE" && ! grep -qF "$SECRET" "$LIVE"'
wait "$BG"
ok "no fifo left behind after a run" '! ls "$SP"/livelogs/*.fifo >/dev/null 2>&1'

# ================================================================ rate limit: slots, 429 retry, pacing
SLOTROOT=${TMPDIR:-/tmp}/opsx-runner-$(id -u)/slots/$(printf '%s' https://llm.example:4443 | cksum | cut -d' ' -f1)
rm -rf "$SLOTROOT"
mkcfg "$SP/rl1" "rate_limit:" "  max_parallel: 1" "  queue_timeout: 4" "  retry_wait: 1" "  max_retries: 2" "timeout: 30"
reset
( cd "$SP/rl1" && FAKE_MODE=holdslot FAKE_SLEEP=5 bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rllogs" >/dev/null 2>"$SP/rlA" ) &
A=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -d "$SLOTROOT/slot.1" ] && break; sleep 0.5; done
HELD=$(ls "$SLOTROOT" 2>/dev/null | wc -l | tr -d ' ')
out=$(cd "$SP/rl1" && FAKE_MODE=ok bash "$R" agent reviewer --brief-file "$SP/brief.txt" --log-dir "$SP/rllogs" 2>"$SP/rlB"); rc=$?
echo "# slots debug: HELD=$HELD rc=$rc: $(head -c 300 "$SP/rlB" | tr '\n' '|')" >> "$SP/debug.txt"
ok "slots: a second caller waits and then gives up with exit 126 after queue_timeout" '[ "$HELD" -eq 1 ] && [ $rc -eq 126 ] && grep -q "waiting for a runner slot: 1 of 1 busy" "$SP/rlB" && grep -q "no free runner slot" "$SP/rlB"'
wait "$A"
ok "slots: the slot is released when the call ends" '[ -z "$(ls "$SLOTROOT" 2>/dev/null)" ]'

mkcfg "$SP/rl2" "rate_limit:" "  max_parallel: 1" "  queue_timeout: 30" "timeout: 30"
reset
( cd "$SP/rl2" && FAKE_MODE=holdslot FAKE_SLEEP=4 bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rllogs" >/dev/null 2>&1 ) &
A=$!
sleep 1
out=$(cd "$SP/rl2" && FAKE_MODE=ok bash "$R" agent reviewer --brief-file "$SP/brief.txt" --log-dir "$SP/rllogs" 2>"$SP/rlC"); rc=$?
ok "slots: a queued caller runs once the slot frees up" '[ $rc -eq 0 ] && grep -q "waiting for a runner slot" "$SP/rlC" && grep -q "got runner slot 1 of 1" "$SP/rlC" && printf "%s\n" "$out" | grep -q "VERDICT: PASS"'
wait "$A"

mkdir -p "$SLOTROOT/slot.1"; printf '999999 ghost\n' > "$SLOTROOT/slot.1/owner"
reset
out=$(cd "$SP/rl2" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rllogs" 2>"$SP/rlD"); rc=$?
ok "slots: a slot whose owner process is gone is reclaimed without waiting" '[ $rc -eq 0 ] && ! grep -q "waiting for a runner slot" "$SP/rlD"'

reset
out=$(cd "$SP/rl1" && FAKE_MODE=flaky bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rllogs" 2>"$SP/rlE"); rc=$?
ok "429: a rate-limited call is retried after a wait and then succeeds" '[ $rc -eq 0 ] && [ "$(calls)" -eq 2 ] && printf "%s\n" "$out" | grep -q "REPORT: after retry" && grep -q "rate limited by the server (attempt 1 of 3): waiting 1s" "$SP/rlE" && grep -q "2 attempt(s) used" "$SP/rlE"'
ok "429: the failed attempt is kept next to the stream" 'L=$(sed -n "s/^# live: //p" "$SP/rlE"); [ -s "$L.try1" ] && grep -q "429" "$L.try1"'
reset
out=$(cd "$SP/rl1" && FAKE_MODE=always429 bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rllogs" 2>"$SP/rlF"); rc=$?
ok "429: retries stop at max_retries and the failure is reported" '[ $rc -ne 0 ] && [ "$(calls)" -eq 3 ]'
reset
out=$(cd "$SP/rl1" && FAKE_MODE=fail bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rllogs" 2>&1); rc=$?
ok "429: an ordinary failure is not retried" '[ $rc -eq 7 ] && [ "$(calls)" -eq 1 ]'

mkcfg "$SP/rl3" "rate_limit:" "  requests_per_minute: 50" "timeout: 20"
reset
t0=$(date +%s)
( cd "$SP/rl3" && OPSX_RUNNER_PACE_WINDOW=6 FAKE_MODE=burst bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/pacelogs" >"$SP/paceout" 2>"$SP/paceerr" ) &
A=$!
sleep 2.5
PL=$(ls -t "$SP/pacelogs"/*.stream 2>/dev/null | head -1)
st=$(cd "$SP/rl3" && bash "$R" status applier --log-dir "$SP/pacelogs" 2>&1)
ok "pacing: a burst above 80% of requests_per_minute pauses the call and status says so" '[ -f "$PL.paused" ] && printf "%s\n" "$st" | grep -q "paused by request pacing"'
wait "$A"; t1=$(date +%s)
ok "pacing: the call resumes once the window drains and finishes normally" 'grep -q "REPORT: paced" "$SP/paceout" && [ $((t1 - t0)) -ge 4 ] && [ ! -f "$PL.paused" ]'

mkcfg "$SP/rlbad" "rate_limit:" "  max_parallel: 0"
out=$(cd "$SP/rlbad" && bash "$R" plan 2>&1); rc=$?
ok "rate_limit: max_parallel 0 is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "max_parallel"'
mkcfg "$SP/rlbad2" "rate_limit:" "  retry_wait: soon"
out=$(cd "$SP/rlbad2" && bash "$R" plan 2>&1); rc=$?
ok "rate_limit: a non-numeric value is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "retry_wait"'
out=$(cd "$SP/rl3" && bash "$R" doctor 2>&1)
ok "doctor reports the rate limit settings" 'printf "%s\n" "$out" | grep -q "^rate_limit: max_parallel 1, requests_per_minute 50, max_retries 3, retry_wait 30s, queue_timeout 1800s"'
rm -rf "$SLOTROOT"

# ================================================================ status verdict: only silence is "stuck"
reset
out=$(cd "$SP/full" && FAKE_MODE=stream bash "$R" agent reviewer --brief-file "$SP/brief.txt" --log-dir "$SP/vlogs" 2>/dev/null)
st=$(cd "$SP/full" && bash "$R" status reviewer --log-dir "$SP/vlogs" 2>&1)
ok "verdict: a finished call says finished" 'printf "%s\n" "$st" | grep -q "^verdict:   finished"'
reset
( cd "$SP/full" && FAKE_MODE=repeat bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/vlogs2" >/dev/null 2>&1 ) &
A=$!
sleep 2
st=$(cd "$SP/full" && bash "$R" status applier --log-dir "$SP/vlogs2" 2>&1)
ok "verdict: events flowing but one command repeated 8 times is WORKING with a loop hint, never stuck" 'printf "%s\n" "$st" | grep -q "^verdict:   WORKING, but it repeated the same command 8 times" && ! printf "%s\n" "$st" | grep -q "STUCK"'
wait "$A"
reset
( cd "$SP/full" && FAKE_MODE=holdslot FAKE_SLEEP=7 bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/vlogs3" >/dev/null 2>&1 ) &
A=$!
sleep 2
VS=$(ls -t "$SP/vlogs3"/*.stream | head -1)
st=$(cd "$SP/full" && bash "$R" status applier --log-dir "$SP/vlogs3" 2>&1)
ok "verdict: a call that just started is WORKING" 'printf "%s\n" "$st" | grep -q "^verdict:   WORKING: events are flowing"'
perl -e 'utime(time-500, time-500, $ARGV[0])' "$VS"
st=$(cd "$SP/full" && bash "$R" status applier --log-dir "$SP/vlogs3" 2>&1)
ok "verdict: silence past half of stall_timeout is SLOW, not stuck yet" 'printf "%s\n" "$st" | grep -q "^verdict:   SLOW: no event for 5" && printf "%s\n" "$st" | grep -q "not stuck yet"'
perl -e 'utime(time-1000, time-1000, $ARGV[0])' "$VS"
st=$(cd "$SP/full" && bash "$R" status applier --log-dir "$SP/vlogs3" 2>&1)
ok "verdict: silence past stall_timeout is STUCK" 'printf "%s\n" "$st" | grep -q "^verdict:   STUCK: no event for 1000s (stall_timeout 900s)"'
wait "$A"

# ================================================================ names, improvements file, VERDICT required
reset
out=$(cd "$SP/full" && FAKE_MODE=ok bash "$R" agent ops-reviewer --brief-file "$SP/brief.txt" --log-dir "$SP/nlogs" 2>&1); rc=$?
ok "names: ops-<agent> is accepted as the agent" '[ $rc -eq 0 ] && grep -qx "ops-reviewer" "$SP/rec/args"'
out=$(cd "$SP/full" && bash "$R" status ops-reviewer --log-dir "$SP/nlogs" 2>&1); rc=$?
ok "names: status accepts ops-<agent> too" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "^state:"'

IMPF=$SP/improvements.md
mkcfg "$SP/imp" "improvements_file: $IMPF" "timeout: 30"
reset
out=$(cd "$SP/imp" && FAKE_MODE=improve bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/implogs" 2>"$SP/imperr"); rc=$?
ok "improvements: the brief gets the IMPROVEMENTS report rule" '[ $rc -eq 0 ] && grep -q "^--- REPORT: IMPROVEMENTS ---" "$SP/rec/stdin" && grep -q "do the work" "$SP/rec/stdin"'
ok "improvements: items from the report are appended to the notes file" 'grep -q "^## Reported by ops-applier" "$IMPF" && grep -q "^- the brief never says where metrics.md lives" "$IMPF" && grep -q "^- node -e cannot load .ts files" "$IMPF" && grep -q "2 item(s) appended" "$SP/imperr"'
ok "improvements: only the IMPROVEMENTS section is taken, not the rest of the report" '! grep -q "REPORT: improved" "$IMPF" && ! grep -q "VERDICT" "$IMPF"'
ok "improvements: the report itself still reaches stdout whole" 'printf "%s\n" "$out" | grep -q "REPORT: improved" && printf "%s\n" "$out" | grep -q "IMPROVEMENTS:"'
before=$(wc -l < "$IMPF")
reset
out=$(cd "$SP/imp" && FAKE_MODE=improvenone bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/implogs" 2>/dev/null); rc=$?
ok "improvements: IMPROVEMENTS: none adds nothing" '[ $rc -eq 0 ] && [ "$(wc -l < "$IMPF")" -eq "$before" ]'
reset
out=$(cd "$SP/imp" && FAKE_MODE=leakimprove bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/implogs" 2>/dev/null)
ok "improvements: the token is masked in what gets appended" '! grep -qF "$SECRET" "$IMPF" && grep -q "\*\*\*" "$IMPF"'
reset
(cd "$SP/full" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/implogs" >/dev/null 2>&1)
ok "improvements: not configured -> brief unchanged and no file written" '[ "$(cat "$SP/rec/stdin")" = "$(cat "$SP/brief.txt")" ]'

reset
out=$(cd "$SP/full" && FAKE_MODE=noverdict bash "$R" agent reviewer --brief-file "$SP/brief.txt" --log-dir "$SP/nvlogs" 2>&1); rc=$?
ok "verdict: a reviewer report without VERDICT is incomplete, exit 4" '[ $rc -eq 4 ] && printf "%s\n" "$out" | grep -q "no VERDICT line"'
reset
out=$(cd "$SP/full" && FAKE_MODE=noverdict bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/nvlogs" 2>&1); rc=$?
ok "verdict: the applier never prints a VERDICT, so it is not held to it" '[ $rc -eq 0 ]'
reset
out=$(cd "$SP/full" && FAKE_MODE=ok bash "$R" agent reviewer --brief-file "$SP/brief.txt" --log-dir "$SP/nvlogs" 2>&1); rc=$?
ok "verdict: a reviewer report with VERDICT is fine" '[ $rc -eq 0 ]'

# ================================================================ deny_tools, tests counter, edit-loop hint
mkcfg "$SP/deny" "deny_tools:" "  applier: Bash(git add .), Bash(git worktree:*),Bash(pnpm type-check:*)" "timeout: 30"
reset
(cd "$SP/deny" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/dlogs" >/dev/null 2>&1)
ok "deny_tools: the agent's patterns are passed as --disallowedTools, one argument each" 'grep -qx -- "--disallowedTools" "$SP/rec/args" && grep -qxF "Bash(git add .)" "$SP/rec/args" && grep -qxF "Bash(git worktree:*)" "$SP/rec/args" && grep -qxF "Bash(pnpm type-check:*)" "$SP/rec/args"'
reset
(cd "$SP/deny" && FAKE_MODE=ok bash "$R" agent reviewer --brief-file "$SP/brief.txt" --log-dir "$SP/dlogs" >/dev/null 2>&1)
ok "deny_tools: an agent with no entry gets no --disallowedTools" '! grep -qx -- "--disallowedTools" "$SP/rec/args"'
out=$(cd "$SP/deny" && bash "$R" doctor 2>&1)
ok "doctor reports the deny_tools patterns per agent" 'printf "%s\n" "$out" | grep -q "^deny_tools: applier   3 pattern(s) switched off"'
mkcfg "$SP/denybad" "deny_tools:" "  nobody: Bash(rm:*)"
out=$(cd "$SP/denybad" && bash "$R" plan 2>&1); rc=$?
ok "deny_tools: an unknown agent is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "deny_tools.nobody"'

reset
( cd "$SP/full" && FAKE_MODE=testrun bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/tlogs" >/dev/null 2>&1 ) &
A=$!
sleep 2
st=$(cd "$SP/full" && bash "$R" status applier --log-dir "$SP/tlogs" 2>&1)
ok "tests counter: counts the test runs seen in the stream and the last result" 'printf "%s\n" "$st" | grep -q "^tests:     1 test/eval run(s) so far (last result: fail)"'
wait "$A"
reset
( cd "$SP/full" && FAKE_MODE=edits bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/elogs" >/dev/null 2>&1 ) &
A=$!
sleep 2
st=$(cd "$SP/full" && bash "$R" status applier --log-dir "$SP/elogs" 2>&1)
ok "edit loop: the same file edited 7 times is a loop hint, still WORKING, never stuck" 'printf "%s\n" "$st" | grep -q "^verdict:   WORKING, but it edited 7 times the same file (/w/foo.test.ts)" && ! printf "%s\n" "$st" | grep -q STUCK'
wait "$A"

# ================================================================ require_verdict per agent
mkcfg "$SP/rv" "require_verdict:" "  applier: true" "  reviewer: false" "timeout: 30"
reset
out=$(cd "$SP/rv" && FAKE_MODE=noverdict bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rvlogs" 2>&1); rc=$?
ok "require_verdict: applier true -> an applier report without VERDICT is incomplete, exit 4" '[ $rc -eq 4 ] && printf "%s\n" "$out" | grep -q "no VERDICT line"'
reset
out=$(cd "$SP/rv" && FAKE_MODE=ok bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rvlogs" 2>&1); rc=$?
ok "require_verdict: applier true -> a report with VERDICT is fine" '[ $rc -eq 0 ]'
reset
out=$(cd "$SP/rv" && FAKE_MODE=noverdict bash "$R" agent reviewer --brief-file "$SP/brief.txt" --log-dir "$SP/rvlogs" 2>&1); rc=$?
ok "require_verdict: reviewer false overrides the default" '[ $rc -eq 0 ]'
mkcfg "$SP/rvbad" "require_verdict:" "  nobody: true"
out=$(cd "$SP/rvbad" && bash "$R" plan 2>&1); rc=$?
ok "require_verdict: unknown agent is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "require_verdict.nobody"'
mkcfg "$SP/rvbad2" "require_verdict:" "  applier: sometimes"
out=$(cd "$SP/rvbad2" && bash "$R" plan 2>&1); rc=$?
ok "require_verdict: a value other than true/false is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "use true or false"'

reset
out=$(cd "$SP/rv" && FAKE_MODE=midverdict bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rvlogs" 2>&1); rc=$?
ok "verdict: VERDICT: PASS in the middle of a line, even in bold, counts" '[ $rc -eq 0 ]'
reset
out=$(cd "$SP/rv" && FAKE_MODE=wordverdict bash "$R" agent applier --brief-file "$SP/brief.txt" --log-dir "$SP/rvlogs" 2>&1); rc=$?
ok "verdict: the word verdict without a PASS/FAIL/SKIP/BLOCKED value does not count" '[ $rc -eq 4 ]'

reset
out=$(cd "$SP/full" && FAKE_MODE=passwithfails bash "$R" agent eval --brief-file "$SP/brief.txt" --log-dir "$SP/cvlogs" 2>&1); rc=$?
ok "verdict: eval PASS with '19 fail' in its own score is contradictory, exit 4" '[ $rc -eq 4 ] && printf "%s\n" "$out" | grep -q "contradictory"'
reset
out=$(cd "$SP/full" && FAKE_MODE=passclean bash "$R" agent eval --brief-file "$SP/brief.txt" --log-dir "$SP/cvlogs" 2>&1); rc=$?
ok "verdict: eval PASS with '0 fail' is fine" '[ $rc -eq 0 ]'
reset
out=$(cd "$SP/full" && FAKE_MODE=skipworkload bash "$R" agent eval --brief-file "$SP/brief.txt" --log-dir "$SP/cvlogs" 2>&1); rc=$?
ok "verdict: a SKIP because the work is too large is no verdict, exit 4" '[ $rc -eq 4 ] && printf "%s\n" "$out" | grep -q "because of workload"'
reset
out=$(cd "$SP/full" && FAKE_MODE=skipvalid bash "$R" agent eval --brief-file "$SP/brief.txt" --log-dir "$SP/cvlogs" 2>&1); rc=$?
ok "verdict: a SKIP for an allowed reason (markdown-only diff) stays valid" '[ $rc -eq 0 ]'

# the advisor script itself, with the fake claude
AREPO=$SP/advroot; mkdir -p "$AREPO/src" "$AREPO/.git"; printf 'const a = 1;\n' > "$AREPO/src/code.ts"; printf 'API_KEY=zzz\n' > "$AREPO/.env"; printf 'x\n' > "$AREPO/.git/config"; printf 'outside\n' > "$SP/outside.txt"
advrun() { # advrun <args...>: run the advisor as the runner would for an agent
  ( cd "$AREPO" && OPSX_ADVISOR_STATE=$SP/adv.count OPSX_ADVISOR_LOG=$SP/adv.log OPSX_ADVISOR_MAX=2 OPSX_ADVISOR_MODEL=opus \
    OPSX_ADVISOR_ROOT=$AREPO OPSX_ADVISOR_TIMEOUT=20 ANTHROPIC_BASE_URL=http://private ANTHROPIC_AUTH_TOKEN=$SECRET \
    ANTHROPIC_DEFAULT_OPUS_MODEL=qwen MAX_THINKING_TOKENS=0 FAKE_MODE=advice bash "$ADVSH" "$@" )
}
reset; printf '0\n' > "$SP/adv.count"; : > "$SP/adv.log"
out=$(advrun --file src/code.ts "why does x fail? key sk-abcdefghijklmnopqrstuv"); rc=$?
ok "advisor script: prints the advice and the usage line, exit 0" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q "ADVICE: do the thing" && printf "%s\n" "$out" | grep -q "advisor call 1 of 2"'
ok "advisor script: tool-less, one turn, the right model" 'grep -qx -- "--tools" "$SP/rec/args" && grep -qx -- "--max-turns" "$SP/rec/args" && grep -qx "1" "$SP/rec/args" && grep -qx -- "--model" "$SP/rec/args" && grep -qx "opus" "$SP/rec/args"'
ok "advisor script: private-server environment removed" '! grep -q "^BASE=http" "$SP/rec/env" && ! grep -q "^TOKEN=." "$SP/rec/env" && grep -qx "OPUS=" "$SP/rec/env" && grep -qx "THINK=unset" "$SP/rec/env"'
ok "advisor script: file content sent, credentials redacted" 'grep -q "const a = 1" "$SP/rec/stdin" && ! grep -q "sk-abcdefghijklmnopqrstuv" "$SP/rec/stdin" && grep -q "\[redacted\]" "$SP/rec/stdin"'
ok "advisor script: runs from a scratch dir, not the repo" '[ "$(cat "$SP/rec/cwd")" != "$(cd "$AREPO" && pwd -P)" ]'
ok "advisor script: counter and log updated" '[ "$(cat "$SP/adv.count")" = 1 ] && grep -q "call 1/2 exit=0 model=opus files=\[src/code.ts\]" "$SP/adv.log"'
out=$(advrun "second question"); ok "advisor script: second call allowed" '[ $? -eq 0 ] && [ "$(cat "$SP/adv.count")" = 2 ]'
n=$(calls); out=$(advrun "third question"); rc=$?
ok "advisor script: budget exhausted exits 3 without calling claude" '[ $rc -eq 3 ] && printf "%s\n" "$out" | grep -q "BUDGET USED UP" && [ "$(calls)" -eq "$n" ]'
printf '0\n' > "$SP/adv.count"
for bad in "$SP/outside.txt" ../outside.txt .env .git/config; do
  n=$(calls); out=$(advrun --file "$bad" "q" 2>&1); rc=$?
  ok "advisor script: refuses --file $(basename "$bad")" '[ $rc -eq 2 ] && [ "$(calls)" -eq "$n" ]'
done
out=$(cd "$AREPO" && env -u OPSX_ADVISOR_STATE bash "$ADVSH" "q" 2>&1); rc=$?
ok "advisor script: not enabled without the runner's state" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "not enabled"'
printf '0\n' > "$SP/adv.count"
out=$(cd "$AREPO" && OPSX_ADVISOR_STATE=$SP/adv.count OPSX_ADVISOR_ROOT=$AREPO FAKE_MODE=fail bash "$ADVSH" "q" 2>&1); rc=$?
ok "advisor script: claude failure gives a graceful message, exit 1" '[ $rc -eq 1 ] && printf "%s\n" "$out" | grep -q "ADVISOR UNAVAILABLE"'
out=$(cd "$AREPO" && OPSX_ADVISOR_ROOT=$AREPO FAKE_MODE=pong bash "$ADVSH" --ping 2>&1); rc=$?
ok "advisor script: --ping needs no state and no budget" '[ $rc -eq 0 ] && printf "%s\n" "$out" | grep -q pong'

# status shows the advisor count of a call that used it
sleep 0.1



# ================================================================ report_lint (reviewer / security reports)
mkcfg "$SP/lint" "report_lint:" "  reviewer: true" "  min_read: 3" "timeout: 30"
for f in a b c; do for i in 1 2 3 4 5 6; do echo "line $i" >> "$SP/lint/$f.ts"; done; done
cat > "$SP/lint-brief.txt" <<'EOB'
Review the change.
Dispatcher notes (check each):
1. the expectation in a.ts looks bent toward the code
2. metrics.md holds unsupported numbers
Report: first line VERDICT.
EOB
reset
out=$(cd "$SP/lint" && FAKE_MODE=lintbad bash "$R" agent reviewer --brief-file "$SP/lint-brief.txt" --log-dir "$SP/lintlogs" 2>&1); rc=$?
ok "report_lint: a shallow report (no evidence, notes unanswered, no READ) is incomplete, exit 4" '[ $rc -eq 4 ] && printf "%s\n" "$out" | grep -q "failed the objective lint" && printf "%s\n" "$out" | grep -q "finding without evidence" && printf "%s\n" "$out" | grep -q "dispatcher note 2" && printf "%s\n" "$out" | grep -q "no .READ:"'
reset
out=$(cd "$SP/lint" && FAKE_MODE=lintgood bash "$R" agent reviewer --brief-file "$SP/lint-brief.txt" --log-dir "$SP/lintlogs" 2>&1); rc=$?
ok "report_lint: evidence, answered notes and READ pass" '[ $rc -eq 0 ]'
reset
out=$(cd "$SP/lint" && FAKE_MODE=lintpassp1 bash "$R" agent reviewer --brief-file "$SP/lint-brief.txt" --log-dir "$SP/lintlogs" 2>&1); rc=$?
ok "report_lint: PASS next to a P1 finding is contradictory, exit 4" '[ $rc -eq 4 ] && printf "%s\n" "$out" | grep -q "PASS but 1 P0/P1"'
reset
mkcfg "$SP/lintoff" "report_lint:" "  reviewer: false" "timeout: 30"
out=$(cd "$SP/lintoff" && FAKE_MODE=lintbad bash "$R" agent reviewer --brief-file "$SP/lint-brief.txt" --log-dir "$SP/lintlogs" 2>&1); rc=$?
ok "report_lint: reviewer false (and the default) means no lint" '[ $rc -eq 0 ]'
mkcfg "$SP/lintbad" "report_lint:" "  applier: true"
out=$(cd "$SP/lintbad" && bash "$R" plan 2>&1); rc=$?
ok "report_lint: an unknown key is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "report_lint.applier"'
mkcfg "$SP/lintbad2" "report_lint:" "  reviewer: maybe"
out=$(cd "$SP/lintbad2" && bash "$R" plan 2>&1); rc=$?
ok "report_lint: a value other than true/false is a config error" '[ $rc -eq 2 ] && printf "%s\n" "$out" | grep -q "use true or false"'
LINT=$REPO/skills/opsx-run/opsx-report-lint.sh
printf 'x\ny\n' > "$SP/lint/short.ts"
printf 'VERDICT: FAIL\nREAD: a.ts, b.ts, c.ts\nFINDINGS:\n- [P1] F1: oops - short.ts:9 - line is past the end\n' > "$SP/lint-r1.txt"
out=$(bash "$LINT" --report "$SP/lint-r1.txt" --cwd "$SP/lint" --min-read 3 2>&1); rc=$?
ok "lint: a line number past the end of the file is no evidence" '[ $rc -eq 1 ] && printf "%s\n" "$out" | grep -q "finding without evidence"'
printf 'VERDICT: FAIL\nFINDINGS:\n- [P0] F1: gone - nope.ts:1 - x\nREAD: a.ts, b.ts, nope.ts\n' > "$SP/lint-r2.txt"
out=$(bash "$LINT" --report "$SP/lint-r2.txt" --cwd "$SP/lint" --min-read 2 2>&1); rc=$?
ok "lint: a missing file is no evidence and cannot be listed in READ" '[ $rc -eq 1 ] && printf "%s\n" "$out" | grep -q "nope.ts., which does not exist"'
printf 'VERDICT: SKIP\nSUMMARY: docs only\n' > "$SP/lint-r3.txt"
bash "$LINT" --report "$SP/lint-r3.txt" --cwd "$SP/lint" >/dev/null 2>&1; rc=$?
ok "lint: a SKIP report is accepted" '[ $rc -eq 0 ]'
cat > "$SP/lint.stream" <<'EOS'
{"type":"assistant","message":{"content":[{"type":"tool_use","id":"1","name":"Read","input":{"file_path":"/x/a.ts"}}]}}
{"type":"assistant","message":{"content":[{"type":"tool_use","id":"2","name":"Read","input":{"file_path":"/x/b.ts"}}]}}
EOS
printf 'VERDICT: PASS\nREAD: a.ts, b.ts, c.ts\n' > "$SP/lint-r4.txt"
out=$(bash "$LINT" --report "$SP/lint-r4.txt" --cwd "$SP/lint" --stream "$SP/lint.stream" --min-read 3 2>&1); rc=$?
ok "lint: a READ file no tool call touched is rejected when a stream is given" '[ $rc -eq 1 ] && printf "%s\n" "$out" | grep -q "no tool call in the stream touched it"'

ok "shellcheck (if installed)" '! command -v shellcheck >/dev/null || shellcheck -S warning "$R" "$SELF" "$REPO/skills/opsx-run/opsx-report-lint.sh"'

echo
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
