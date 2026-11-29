# Shared helpers for OpenBot-relay checks (sourced, not a check). Offline only:
# scratch HOME, a fake OpenBot Local scripts API on 127.0.0.1 (fake_openbot.py),
# a logging curl shim (real curl only for 127.0.0.1 URLs), PATH shims for sudo/systemctl/gh,
# a private tmux server. Builds on actions.sh (tmux/pane helpers).
. "$EVAL_ROOT/evals/_lib/actions.sh"
need_json
export OPSX_NOTIFY_POLL=${OPSX_NOTIFY_POLL:-1}
FO="$EVAL_TMP/ob"; mkdir -p "$FO"; export FO
AUTO="$HOME/.config/OpenBot/automation"
OPENBOT_ENV_FILE="$XDG_CONFIG_HOME/tmux-opsx/openbot.env"

# curl shim: log every call; FAKE_CURL_RC makes it fail; real curl only for 127.0.0.1.
cat > "$SHIMS/curl" <<'EOS'
#!/usr/bin/env bash
printf 'curl %s\n' "$*" >> "$SHIM_LOG"
[ -n "${FAKE_CURL_RC:-}" ] && exit "$FAKE_CURL_RC"
for a in "$@"; do case $a in http://127.0.0.1*|--unix-socket*) exec "$REAL_CURL" "$@";; esac; done
echo "curl: (7) blocked by eval shim" >&2; exit 7
EOS
chmod +x "$SHIMS/curl"
curl_log_calls() { grep -c '^curl ' "$SHIM_LOG" 2>/dev/null || true; }

ob_env() {   # ob_env [extra KEY=value lines]
  mkdir -p "$(dirname "$OPENBOT_ENV_FILE")"
  { echo "OPENBOT_AGENT=opsx"; echo "OPENBOT_AUTOMATION_DIR=$AUTO"; for l in "$@"; do echo "$l"; done; } > "$OPENBOT_ENV_FILE"
  chmod 600 "$OPENBOT_ENV_FILE"
}
ob_start() {   # ob_start [token]: start the fake API; sets OB_PID, OB_TOKEN
  rm -f "$AUTO/url"
  python3 -I "$EVAL_ROOT/evals/_lib/fake_openbot.py" "$FO" "$AUTO" ${1:-} >"$EVAL_TMP/ob.log" 2>&1 &
  OB_PID=$!
  local i; for i in $(seq 50); do [ -s "$AUTO/url" ] && break; sleep 0.1; done
  [ -s "$AUTO/url" ] || fail "fake OpenBot API did not start: $(cat "$EVAL_TMP/ob.log")"
  OB_TOKEN=$(cat "$AUTO/token")
}
ob_stop() { [ -n "${OB_PID:-}" ] && { kill "$OB_PID" 2>/dev/null; wait "$OB_PID" 2>/dev/null; }; OB_PID=""; }
ob_cleanup() { ob_stop; TM kill-server 2>/dev/null; rm -rf "$SOCK_DIR"; [ -z "${LISTEN_PID:-}" ] || kill "$LISTEN_PID" 2>/dev/null; true; }
ob_setup() {   # env file + API + private tmux server (+ cleanup trap)
  ob_env "$@"; ob_start; start_tmux
  trap 'ob_cleanup' EXIT
}
ob_msg_count() { [ -f "$FO/messages.jsonl" ] && wc -l < "$FO/messages.jsonl" || echo 0; }
ob_wait_msgs() { local i; for i in $(seq $(( ${2:-10} * 10 ))); do [ "$(ob_msg_count)" -ge "$1" ] && return 0; sleep 0.1; done; return 1; }
ob_text() { jq -r --argjson n "${1:-1}" -s '.[$n-1].text' "$FO/messages.jsonl"; }       # nth message text
ob_field() { jq -r --argjson n "${1:-1}" -s ".[\$n-1].$2" "$FO/messages.jsonl"; }
ob_nonce() { ob_text "${1:-1}" | grep -o 'ANSWER [0-9a-f]\{32\}:' | head -1 | sed 's/ANSWER //; s/://'; }
ob_event() { ob_text "${1:-1}" | sed -n '/^--- opsx event ---$/,/^--- end ---$/p'; }
ob_complete() {   # ob_complete <n> <answer>: delivery of the nth message completes
  local d; d=$(ob_field "$1" delivery)
  jq -n --arg a "$2" '{status:"completed",answer:$a}' > "$FO/deliveries/$d"
}
ob_answers() { cat "$FO/answers.jsonl" 2>/dev/null; }
# wait_file_nonempty <file> [secs]
wait_nonempty() { local i; for i in $(seq $(( ${2:-10} * 10 ))); do [ -s "$1" ] && return 0; sleep 0.1; done; return 1; }
# wait_typed <name> [secs]: the pane log got something
wait_typed() { wait_nonempty "$EVAL_TMP/typed.$1" "${2:-12}"; }

# ---- install.sh helpers -------------------------------------------------------
export USER=${USER:-$(id -un)}
INST_LOG="$EVAL_TMP/installer.log"; : > "$INST_LOG"; export INST_LOG
FAKE_INSTALLER="$EVAL_TMP/fake-install-server.sh"
printf '#!/usr/bin/env bash\necho "installer-ran $*" >> "$INST_LOG"\nexit 0\n' > "$FAKE_INSTALLER"; chmod +x "$FAKE_INSTALLER"
export OPSX_OPENBOT_INSTALLER="$FAKE_INSTALLER"
# act_as_root: `id -u` reports 0 (the eval cannot run as real root); everything else is real.
act_as_root() {
  REAL_ID=$(command -v id); export REAL_ID
  printf '#!/usr/bin/env bash\n[ "${1:-}" = "-u" ] && [ $# -eq 1 ] && { echo 0; exit 0; }\nexec "$REAL_ID" "$@"\n' > "$SHIMS/id"
  chmod +x "$SHIMS/id"
}
act_as_macos() {
  REAL_UNAME=$(command -v uname); export REAL_UNAME
  printf '#!/usr/bin/env bash\ncase "${1:-}" in ""|-s) echo Darwin;; *) exec "$REAL_UNAME" "$@";; esac\n' > "$SHIMS/uname"; chmod +x "$SHIMS/uname"
}
# fake_openbot_cmd: an `openbot` on PATH that logs its arguments and says it is signed in
fake_openbot_cmd() {
  OBCMD_LOG="$EVAL_TMP/openbot-cmd.log"; : > "$OBCMD_LOG"; export OBCMD_LOG
  printf '#!/usr/bin/env bash\necho "openbot $*" >> "$OBCMD_LOG"\n[ "${1:-}" = status ] && echo "Account: me@example.com"\nexit 0\n' > "$SHIMS/openbot"; chmod +x "$SHIMS/openbot"
}
no_real_openbot() { PATH=$SHIMS command -v openbot >/dev/null 2>&1 && return 1; local p; p=$(command -v openbot 2>/dev/null) && { echo "a real openbot is on PATH: $p"; return 1; }; return 0; }
sudo_calls() { grep -c '^sudo ' "$SHIM_LOG" 2>/dev/null || true; }
# run_install_out <args...>: run install.sh with the scratch HOME; sets IOUT and IRC
run_inst() { IOUT=$(install_nt "$@"); IRC=$?; printf '%s\n' "$IOUT" > "$EVAL_TMP/install.out"; echo "install rc=$IRC"; printf '%s\n' "$IOUT" | tail -${TAILN:-30}; }

# ---- notify-actions helpers ---------------------------------------------------
opts_dump() { TM show-options -w -t "$1" 2>/dev/null; TM show-options -p -t "$2" 2>/dev/null; }   # <win> <pane>
has_32hex() { grep -Eq '[0-9a-f]{32}'; }
# ask_pr <pane> <question> [--option x]...: a PR 42 question (pr.sh note); waits for the push; sets N (nonce)
ask_pr() {
  local p=$1 q=$2; shift 2
  local before; before=$(ob_msg_count)
  pr_setup 42
  pr_note "$p" 42 "$q" "$@" >/dev/null
  ob_wait_msgs "$(( before + 1 ))" 10 || fail "pr.sh note sent no relay message"
  sleep 0.5
  N=$(ob_nonce "$(ob_msg_count)"); [ -n "$N" ] || fail "no ANSWER nonce in the relay message"
}
# ask_claude <pane> <question> <multiSelect> <label>...: the PreToolUse hook for one question
ask_claude() {
  local p=$1 q=$2 ms=$3; shift 3
  local opts="" l; for l in "$@"; do opts="$opts{\"label\":\"$l\"},"; done
  printf '{"hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"%s","multiSelect":%s,"options":[%s]}]}}' "$q" "$ms" "${opts%,}" \
    | TMUX_PANE=$p bash "$NOTIFY_SH" hook claude-pretool >/dev/null 2>&1
}
# listener_up [secs]: start the listener (default 40s) and give it a moment
listener_up() { start_listener "${1:-40}"; sleep 1.5; }
FOUR=$'\n'
# typed_is <name> <expected-text-without-newline> : exactly one typed line with that text
typed_is() { local f="$EVAL_TMP/typed.$1"; [ "$(cat "$f")" = "$2" ] && [ "$(wc -l < "$f")" -eq 1 ]; }
# ob_open_question <n>: the relay agent's question for push <n> is open in OpenBot (GET /pending)
ob_open_question() {
  local q; q=$(ob_event "${1:-1}")
  jq -n --arg q "$q" '{prompts:[{requestId:"req-1",requiresOpenBot:false,questions:[{id:"q1",header:"opsx",question:$q,options:[{label:"main"},{label:"develop"}]}]}],approvals:[],browserTakeovers:[]}' > "$FO/pending.json"
}
