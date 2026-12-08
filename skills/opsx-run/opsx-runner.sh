#!/usr/bin/env bash
# opsx-runner.sh — run opsx-run sub-agents as separate, finite `claude -p` processes
# against another Anthropic-compatible endpoint (e.g. a company LLM server), so a
# change window's dispatcher can stay on one model while its sub-agents use another.
#
# Usage:
#   opsx-runner.sh plan   [--root <dir>]
#       One line per agent: `<agent> external|inline`, then `# config: <file>`.
#   opsx-runner.sh agent  <agent> --brief-file <f> [--cwd <dir>] [--root <dir>] [--log-dir <dir>] [--advisor-model <m>]
#       Run ops-<agent> (applier|eval|reviewer|security|qa) as `claude -p --agent ops-<agent>`
#       with the brief on stdin. The agent's final report goes to stdout; stderr gets
#       `# log: <path>`. Exit: 0 ok, 2 usage/config, 3 credential missing, 124 timeout,
#       125 stalled (no event for stall_timeout seconds), 126 no free slot within queue_timeout,
#       4 incomplete report (eval/reviewer/security/qa printed no VERDICT line),
#       otherwise claude's status.
#   opsx-runner.sh status [<agent>] [--lines N] [--log-dir <dir>] [--root <dir>]
#       Progress of the newest (or running) call of that agent, read from its live event
#       stream: state, turns, tool calls, seconds since the last event, last N events.
#       `agent` writes the stream to <log-dir>/<agent>-<ts>.stream as it runs and prints
#       `# live: <path>` on stderr at start, so a dispatcher can check on a long call.
#   opsx-runner.sh doctor [--ping] [--root <dir>]
#       Resolved settings and checks, never the secret. --ping runs one tiny claude call.
#
# Settings live in the project's openspec/config.yaml under `opsx.runner` (nested maps,
# 2-space indent, scalar values; no lists/anchors/flow maps):
#
#   opsx:
#     runner:
#       base_url: https://llm.example:4443      # Anthropic-compatible endpoint (required)
#       auth_token_env: OPSX_RUNNER_TOKEN       # env var holding the token, and/or
#       auth_token_keychain: opsx-runner        # macOS keychain / secret-tool service
#       timeout: 1800                           # seconds per call in total (default 1800)
#       stall_timeout: 900                      # seconds without a new stream event before the call is
#                                               #   judged stuck and ended, exit 125 (default 900, 0 = off;
#                                               #   needs the stream; counted without machine sleep time)
#       max_turns: 60                           # claude --max-turns (default 60)
#       claude_bin: claude                      # default claude
#       stream: true                            # live event stream for `status` (needs jq; default true)
#       models:                                 # alias -> model id on that endpoint
#         opus: qwen3-coder:30b-a3b-q8_0
#         sonnet: gpt-oss:120b
#         haiku: gpt-oss:20b
#       agents:                                 # external | inline (default inline)
#         applier: external
#         reviewer: external
#       agent_models:                           # alias for one agent (claude --model)
#         reviewer: sonnet
#       deny_tools:                             # per agent: comma-separated Claude Code tool patterns the
#         applier: Bash(git add .),Bash(git worktree:*)   #   agent is not allowed to use (--disallowedTools; enforced
#                                               #   even in bypass mode). Prose rules in a brief get ignored by
#                                               #   small models; this makes them real.
#       require_verdict:                        # per agent true|false: a report with no `VERDICT: PASS|FAIL|SKIP|BLOCKED` (anywhere on a line, even in bold) ends with
#         applier: true                         #   exit 4 (incomplete). Default true for eval/reviewer/security/qa,
#                                               #   false for the applier (turn it on when its brief asks for one)
#       report_lint:                            # reviewer / security true|false (default false): reject, with exit 4, a report whose
#         reviewer: true                        #   findings have no existing path:line, that leaves a numbered "Dispatcher notes"
#         security: true                        #   item of the brief without a `NOTE <n>: DEFECT|NOT A DEFECT|UNCLEAR - path:line`
#         min_read: 5                           #   line, that says PASS next to a P0/P1 or FAIL with none, or whose `READ:` line lists
#                                               #   fewer than min_read files (default 5) the event stream shows it opened
#       improvements_file: /path/notes.md       # optional: every external agent ends its report with an
#                                               #   IMPROVEMENTS: section; the runner appends those lines
#                                               #   to this file (dispatchers keep their own notes there too)
#       rate_limit:                             # private servers cap parallel calls and requests per key
#         max_parallel: 1                       #   runner calls running at once per endpoint, across all
#                                               #   projects and windows (default 1; extra callers queue)
#         requests_per_minute: 48               #   pace one call: it is paused while its assistant turns in
#                                               #   the last 60 s reach 80% of this (default 0 = off; stream mode)
#         max_retries: 3                        #   retries when the server answers 429/overloaded (default 3)
#         retry_wait: 30                        #   first wait in seconds, doubling each retry (default 30)
#         queue_timeout: 1800                   #   seconds to wait for a free slot, then exit 126 (default 1800)
#       advisor:                                # optional: external agents may ask a stronger model
#         enabled: true                         #   (default false) via opsx-advisor.sh, see below
#         model: opus                           #   advisor model for every agent (else models.conf, see below)
#         agent_models:                         #   per agent, wins over model
#           applier: opus
#         max_calls: 3                          #   budget per agent run (default 3)
#         timeout: 300                          #   seconds per advice call (default 300)
#         agents:                               #   per-agent switch, default true for every external agent
#           qa: false
#       env:                                    # extra env for the child only; defaults:
#         MAX_THINKING_TOKENS: 0                #   MAX_THINKING_TOKENS=0,
#                                               #   CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING=1,
#                                               #   CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
#
# Advisor model per agent, first hit wins: `agent <a> --advisor-model <m>`, advisor.agent_models.<a>,
# advisor.model, `advisor.<a>` in ${XDG_CONFIG_HOME:-~/.config}/tmux-opsx/models.conf, then in the
# shipped models.conf (all `fable`), then fable.
#
# Advisor: with advisor.enabled the runner gives each EXTERNAL agent (never inline ones) an
# `opsx-advisor.sh "<question>" [--file <path>]...` command and appends the rule for using
# it to the brief. It runs a tool-less one-turn `claude -p --model <advisor.model>` on the
# normal Claude login (the private-server environment removed), within a call budget, and
# `status`/`agent` report how many calls were used.
#
# The secret is read at run time from the named env var or keychain service. It is
# never printed, logged, put on a command line, or written to a file; a literal
# `auth_token:` in the config is rejected. The real ANTHROPIC_API_KEY of the caller
# is removed from the child's environment so it is never sent to the endpoint.
set -u

AGENTS="applier eval reviewer security qa"
KNOWN_KEYS="base_url auth_token_env auth_token_keychain timeout max_turns claude_bin stream stall_timeout improvements_file deny_tools.* require_verdict.* report_lint.* rate_limit.* advisor.*"

err()  { printf 'opsx-runner: %s\n' "$*" >&2; }
die()  { err "$*"; exit 2; }

# ---------- config discovery ----------
CONFIG_FILE=""
PROJECT_ROOT=""

find_config_from() {
  local d=$1 f
  [ -d "$d" ] || return 1
  d=$(cd -- "$d" && pwd) || return 1
  while :; do
    for f in "$d/openspec/config.yaml" "$d/openspec/config.yml"; do
      if [ -f "$f" ]; then CONFIG_FILE=$f; PROJECT_ROOT=$d; return 0; fi
    done
    [ "$d" = / ] && break
    d=$(dirname -- "$d")
  done
  return 1
}

discover_config() {
  local start=${1:-$PWD} main
  find_config_from "$start" && return 0
  main=$(git -C "$start" worktree list --porcelain 2>/dev/null | awk '/^worktree /{print substr($0,10); exit}')
  [ -n "$main" ] && find_config_from "$main" && return 0
  return 1
}

# ---------- YAML subset -> flat `a.b.c=value` lines (only opsx.runner.*) ----------
flatten_config() {
  awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    function unquote(v,   q, rest, i) {
      q = substr(v, 1, 1)
      if (q == "\"" || q == "\047") {
        rest = substr(v, 2); i = index(rest, q)
        return i ? substr(rest, 1, i - 1) : rest
      }
      sub(/[ \t]+#.*$/, "", v)
      return trim(v)
    }
    BEGIN { depth = 0; skipind = -1 }
    {
      line = $0; n = NR
      if (line ~ /^[ ]*(#.*)?$/) next
      match(line, /^ */); ind = RLENGTH
      if (skipind >= 0) { if (ind > skipind) next; skipind = -1 }
      if (line ~ /^[ ]*\t/) { print "!tab:" n; next }
      txt = substr(line, ind + 1)
      while (depth > 0 && indk[depth] >= ind) depth--
      under = (depth >= 2 && key[1] == "opsx" && key[2] == "runner")
      if (txt ~ /^-( |$)/) { if (under) print "!list:" n; next }
      if (txt !~ /^[^:#][^:]*:([ ]|$)/) { if (under) print "!syntax:" n; next }
      p = index(txt, ":"); k = trim(substr(txt, 1, p - 1)); v = trim(substr(txt, p + 1))
      depth++; key[depth] = k; indk[depth] = ind
      path = key[1]; for (i = 2; i <= depth; i++) path = path "." key[i]
      if (v ~ /^[|>][-+0-9]*([ \t]+#.*)?$/) { skipind = ind; next }
      if (v == "" || v ~ /^#/) next
      if (v ~ /^[\[{]/ && path ~ /^opsx\.runner\./) { print "!flow:" n; next }
      if (path ~ /^opsx\.runner\./) print path "=" unquote(v)
    }
  ' "$1"
}

CFG=""
load_config() {
  local raw bad
  CFG=""
  discover_config "${ROOT_ARG:-$PWD}" || return 0   # no config file: everything inline
  raw=$(flatten_config "$CONFIG_FILE")
  bad=$(printf '%s\n' "$raw" | grep -m1 '^!' || true)
  if [ -n "$bad" ]; then
    case $bad in
      '!tab:'*)    die "$CONFIG_FILE line ${bad#!tab:}: tabs are not supported, indent with spaces" ;;
      '!list:'*)   die "$CONFIG_FILE line ${bad#!list:}: opsx.runner does not support lists (use nested maps)" ;;
      '!flow:'*)   die "$CONFIG_FILE line ${bad#!flow:}: opsx.runner does not support flow maps or lists ([...] / {...})" ;;
      *)           die "$CONFIG_FILE line ${bad#!*:}: cannot read this line under opsx.runner (use 'key: value' with 2-space nesting)" ;;
    esac
  fi
  CFG=$(printf '%s\n' "$raw" | grep -v '^!' | sed 's/^opsx\.runner\.//' || true)
}

cfg() { # cfg <key> -> value, empty if unset
  printf '%s\n' "$CFG" | awk -F= -v k="$1" '$1 == k { sub(/^[^=]*=/, ""); print; exit }'
}

cfgd() { local v; v=$(cfg "$1"); printf '%s' "${v:-$2}"; } # cfgd <key> <default>

cfg_keys() { printf '%s\n' "$CFG" | awk -F= 'NF { print $1 }'; }

has_runner() { [ -n "$CFG" ]; }

validate_config() {
  local k a m
  has_runner || return 0
  if [ -n "$(cfg auth_token)" ]; then
    die "opsx.runner.auth_token: a literal secret is not allowed in the config; set auth_token_env (an env var name) or auth_token_keychain (a keychain service)"
  fi
  for k in $(cfg_keys); do
    case $k in
      base_url|auth_token_env|auth_token_keychain|timeout|max_turns|claude_bin|stream|stall_timeout|improvements_file) ;;
      deny_tools.*|require_verdict.*|report_lint.*) ;;
      rate_limit.max_parallel|rate_limit.requests_per_minute|rate_limit.max_retries|rate_limit.retry_wait|rate_limit.queue_timeout) ;;
      advisor.enabled|advisor.model|advisor.max_calls|advisor.timeout|advisor.agents.*|advisor.agent_models.*) ;;
      models.*|agent_models.*|agents.*) ;;
      env.*)
        case ${k#env.} in
          *_TOKEN|*_KEY|*SECRET*|*PASSWORD*|*_AUTH|*CREDENTIAL*)
            die "opsx.runner.$k: secrets are not allowed in env; use auth_token_env or auth_token_keychain" ;;
        esac
        case ${k#env.} in
          [A-Za-z_]*) ;; *) die "opsx.runner.$k: not a valid environment variable name" ;;
        esac ;;
      auth_token) ;;
      *) err "warning: unknown key opsx.runner.$k ignored (known: $KNOWN_KEYS, models.*, agents.*, agent_models.*, env.*)" ;;
    esac
  done
  for a in $AGENTS; do
    m=$(cfg "agents.$a")
    case $m in
      ''|external|inline) ;;
      *) die "opsx.runner.agents.$a: invalid mode '$m' (use external or inline)" ;;
    esac
  done
  for a in timeout max_turns stall_timeout rate_limit.max_parallel rate_limit.requests_per_minute rate_limit.max_retries rate_limit.retry_wait rate_limit.queue_timeout; do
    m=$(cfg "$a")
    case $m in ''|*[!0-9]*) [ -z "$m" ] || die "opsx.runner.$a: '$m' is not a whole number" ;; esac
  done
  m=$(cfg rate_limit.max_parallel); [ -z "$m" ] || [ "$m" -ge 1 ] 2>/dev/null || die "opsx.runner.rate_limit.max_parallel: must be at least 1"
  case $(cfg advisor.enabled) in ''|true|false) ;; *) die "opsx.runner.advisor.enabled: use true or false" ;; esac
  for a in advisor.max_calls advisor.timeout; do
    m=$(cfg "$a")
    case $m in ''|*[!0-9]*) [ -z "$m" ] || die "opsx.runner.$a: '$m' is not a whole number" ;; esac
  done
  m=$(cfg advisor.model)
  if [ -n "$m" ] && ! valid_model "$m"; then die "opsx.runner.advisor.model: '$m' is not a valid model name"; fi
  for a in $(cfg_keys | grep '^advisor\.agent_models\.' || true); do
    case ${a#advisor.agent_models.} in applier|eval|reviewer|security|qa) ;; *) die "opsx.runner.$a: unknown agent (use $AGENTS)" ;; esac
    valid_model "$(cfg "$a")" || die "opsx.runner.$a: '$(cfg "$a")' is not a valid model name"
  done
  for a in $(cfg_keys | grep '^advisor\.agents\.' || true); do
    case ${a#advisor.agents.} in applier|eval|reviewer|security|qa) ;; *) die "opsx.runner.$a: unknown agent (use $AGENTS)" ;; esac
    case $(cfg "$a") in true|false) ;; *) die "opsx.runner.$a: use true or false" ;; esac
  done
  for a in $(cfg_keys | grep '^require_verdict\.' || true); do
    case ${a#require_verdict.} in applier|eval|reviewer|security|qa) ;; *) die "opsx.runner.$a: unknown agent (use $AGENTS)" ;; esac
    case $(cfg "$a") in true|false) ;; *) die "opsx.runner.$a: use true or false" ;; esac
  done
  for a in $(cfg_keys | grep '^report_lint\.' || true); do
    case ${a#report_lint.} in reviewer|security|min_read) ;; *) die "opsx.runner.$a: use reviewer, security or min_read" ;; esac
    case ${a#report_lint.} in
      min_read) case $(cfg "$a") in ''|*[!0-9]*) die "opsx.runner.$a: use a number" ;; esac ;;
      *) case $(cfg "$a") in true|false) ;; *) die "opsx.runner.$a: use true or false" ;; esac ;;
    esac
  done
  for a in $(cfg_keys | grep '^deny_tools\.' || true); do
    case ${a#deny_tools.} in applier|eval|reviewer|security|qa) ;; *) die "opsx.runner.$a: unknown agent (use $AGENTS)" ;; esac
  done
  for a in $(cfg_keys | grep '^agent_models\.' || true); do
    case ${a#agent_models.} in applier|eval|reviewer|security|qa) ;; *) die "opsx.runner.$a: unknown agent (use $AGENTS)" ;; esac
  done
}

valid_model() { [[ "$1" =~ ^[A-Za-z0-9._:/@][A-Za-z0-9._:/@-]*$ ]]; }

# models_conf_value <key>: value of `<key> = <model>` from the user models.conf, else the
# shipped one (installed next to this script, or ../../agents/models.conf from the repo).
models_conf_value() {
  local key=$1 dir f v
  dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
  for f in "${XDG_CONFIG_HOME:-$HOME/.config}/tmux-opsx/models.conf" "${OPSX_MODELS_CONF:-}" "$dir/models.conf" "$dir/../../agents/models.conf"; do
    [ -n "$f" ] && [ -f "$f" ] || continue
    v=$(awk -v k="$key" '/^[[:space:]]*#/ || NF==0 {next} { sub(/[[:space:]]*#.*/,""); n=index($0,"="); if (n) { kk=substr($0,1,n-1); gsub(/[[:space:]]/,"",kk); if (kk==k) { vv=substr($0,n+1); gsub(/^[[:space:]]+|[[:space:]]+$/,"",vv); print vv; exit } } }' "$f")
    [ -n "$v" ] && { printf '%s' "$v"; return 0; }
  done
  return 1
}

# advisor_model <agent>: flag > project agent_models > project model > models.conf > fable
advisor_model() {
  local a=$1 v
  for v in "${ARG_ADVISOR_MODEL:-}" "$(cfg "advisor.agent_models.$a")" "$(cfg advisor.model)" "$(models_conf_value "advisor.$a" || true)"; do
    [ -n "$v" ] || continue
    if valid_model "$v" && [ "$v" != inherit ]; then printf '%s' "$v"; return 0; fi
    err "warning: ignoring invalid advisor model '$v' for $a"
  done
  printf 'fable'
}

advisor_on() { # advisor_on <agent>: advisor enabled for this (external) agent?
  [ "$(cfg advisor.enabled)" = true ] || return 1
  [ "$(cfg "advisor.agents.$1")" != false ]
}

agent_mode() { local m; m=$(cfg "agents.$1"); printf '%s' "${m:-inline}"; }

# ---------- credentials ----------
TOKEN=""
resolve_token() {
  local envname kc v=""
  envname=$(cfg auth_token_env); kc=$(cfg auth_token_keychain)
  if [ -z "$envname" ] && [ -z "$kc" ]; then
    die "opsx.runner needs auth_token_env or auth_token_keychain to name the credential"
  fi
  if [ -n "$envname" ]; then
    case $envname in [A-Za-z_]*[!A-Za-z0-9_]*|[0-9]*) die "opsx.runner.auth_token_env: '$envname' is not a valid variable name" ;; esac
    v=${!envname:-}
  fi
  if [ -z "$v" ] && [ -n "$kc" ]; then
    if command -v security >/dev/null 2>&1 && [ "$(uname)" = Darwin ]; then
      v=$(security find-generic-password -s "$kc" -w 2>/dev/null || true)
    elif command -v secret-tool >/dev/null 2>&1; then
      v=$(secret-tool lookup service "$kc" 2>/dev/null || true)
    fi
  fi
  if [ -z "$v" ]; then
    err "credential not found: ${envname:+env var $envname}${envname:+${kc:+ or }}${kc:+keychain service $kc}"
    return 3
  fi
  TOKEN=$v
  return 0
}

# Masking is done by perl, never by bash string substitution: on macOS bash 3.2 `${c//pat/rep}`
# is quadratic in the size of the text once `pat` occurs in it, and a stream of a few hundred KB
# that contained the token kept a runner at 100% CPU for half an hour. The token reaches perl only
# through the environment of that one command, never through a command line.
scrub_filter() { # scrub_filter: stdin -> stdout with the token replaced (plain copy without a token)
  if [ -n "$TOKEN" ]; then
    OPSX_SCRUB_TOKEN=$TOKEN perl -pe 'BEGIN { $t = $ENV{OPSX_SCRUB_TOKEN} } s/\Q$t\E/***/g if length $t'
  else
    cat
  fi
}
scrub() { scrub_filter < "$1"; } # scrub <file>: print the file with the token replaced
scrubstr() { scrub_filter; }     # scrubstr: stdin -> stdout with the token replaced

# ---------- live stream helpers ----------
JQ_EVENTS='fromjson? | if .type=="assistant" then (.message.content[]? | if .type=="text" then "say:    "+(.text|gsub("\n";" ")|.[0:200]) elif .type=="tool_use" then "tool:   "+.name+" "+(((.input.command // .input.file_path // .input.pattern // (.input|tostring))|tostring)|gsub("\n";" ")|.[0:160]) else empty end) elif .type=="user" then (.message.content[]? | select(.type=="tool_result") | "  -> "+(((.content|if type=="array" then (map(.text? // "")|join(" ")) else tostring end)|gsub("\n";" "))|.[0:120])) elif .type=="result" then "RESULT: "+(.subtype//"")+" turns="+((.num_turns//0)|tostring) else empty end'
JQ_STATS='[inputs|fromjson?] | {turns:([.[]|select(.type=="assistant")]|length), tools:([.[]|select(.type=="assistant")|.message.content[]?|select(.type=="tool_use")]|length), done:([.[]|select(.type=="result")]|length>0)} | "\(.turns) \(.tools) \(.done)"'

# report_text <file>: the agent's final report. Plain text passes through; a stream gives
# the result event, else (killed/timed out) the last assistant text.
report_text() {
  local f=$1 first
  first=$(grep -m1 -v '^[[:space:]]*$' "$f" 2>/dev/null | head -c1)
  if [ "$first" != "{" ]; then cat "$f"; return 0; fi
  jq -Rr 'fromjson? | select(.type=="result") | .result // empty' "$f" 2>/dev/null | tail -n +1 | awk 'NF{p=1} p' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}' > "$f.rep"
  if [ ! -s "$f.rep" ]; then
    jq -Rr 'fromjson? | select(.type=="assistant") | .message.content[]? | select(.type=="text") | .text' "$f" 2>/dev/null | tail -n 40 > "$f.rep"
  fi
  cat "$f.rep"; rm -f "$f.rep"
}

# ---------- rate limit: shared slots, 429 detection ----------
# One slot = one running external call. Slots live under the user's runner dir, keyed by the
# endpoint, so every project and every dispatcher window sharing the same server key queue on
# the same set. A slot whose owner process is gone is reclaimed.
SLOT=""; QUEUE_MARK=""
slot_dir() {
  printf '%s/opsx-runner-%s/slots/%s' "${TMPDIR:-/tmp}" "$(id -u)" "$(printf '%s' "$(cfg base_url)" | cksum | cut -d' ' -f1)"
}
release_slot() { [ -n "$SLOT" ] && rm -rf "$SLOT"; SLOT=""; [ -n "$QUEUE_MARK" ] && rm -f "$QUEUE_MARK"; return 0; }
acquire_slot() { # acquire_slot <agent> <max_parallel> <queue_timeout>; 0 = got one, 1 = timed out
  local dir n pid waited=0 max=$2 qt=$3 shown=0 holders
  dir=$(slot_dir); mkdir -p "$dir" && chmod 700 "$dir" 2>/dev/null
  while :; do
    n=1
    while [ "$n" -le "$max" ]; do
      if mkdir "$dir/slot.$n" 2>/dev/null; then
        SLOT=$dir/slot.$n; printf '%s %s\n' "$$" "$1" > "$SLOT/owner"
        [ -n "$QUEUE_MARK" ] && rm -f "$QUEUE_MARK"
        [ "$shown" -eq 1 ] && printf '# got runner slot %s of %s after %ss\n' "$n" "$max" "$waited" >&2
        return 0
      fi
      pid=$(cut -d' ' -f1 "$dir/slot.$n/owner" 2>/dev/null)
      if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then rm -rf "$dir/slot.$n"; continue; fi
      n=$((n + 1))
    done
    if [ "$qt" -gt 0 ] && [ "$waited" -ge "$qt" ]; then return 1; fi
    if [ "$shown" -eq 0 ] || [ $((waited % 120)) -eq 0 ]; then
      holders=$(cat "$dir"/slot.*/owner 2>/dev/null | awk '{printf "%s(pid %s) ", $2, $1}')
      printf '# waiting for a runner slot: %s of %s busy (%s)\n' "$max" "$max" "${holders:-unknown}" >&2
      shown=1
    fi
    [ -n "$QUEUE_MARK" ] && : > "$QUEUE_MARK"
    sleep 2; waited=$((waited + 2))
  done
}

# is_rate_limited <out> <err> <rc>: did the call fail because the server throttled it (429,
# rate limit, overloaded)? Only failed calls count, so the words in a normal report are safe.
RL_PATTERN='(^|[^0-9])429([^0-9]|$)|rate.?limit|too many requests|overloaded|temporarily unavailable'
is_rate_limited() {
  local out=$1 errf=$2 rc=$3 first
  first=$(grep -m1 -v '^[[:space:]]*$' "$out" 2>/dev/null | head -c1)
  if [ "$first" = "{" ]; then
    jq -Rr 'fromjson? | select(.type=="result" and .is_error==true) | (.result // "")' "$out" 2>/dev/null | grep -qiE "$RL_PATTERN" && return 0
  elif [ "$rc" -ne 0 ] && grep -qiE "$RL_PATTERN" "$out" 2>/dev/null; then
    return 0
  fi
  [ "$rc" -ne 0 ] && grep -qiE "$RL_PATTERN" "$errf" 2>/dev/null && return 0
  return 1
}

# ---------- child process ----------
# run_child <cwd> <brief|-> <out> <err> <agent|-> <alias|-> <max_turns> <timeout> [stall_seconds] [requests_per_minute]
# Everything secret is exported inside the subshell only (never on a command line).
run_child() {
  local cwd=$1 brief=$2 out=$3 errf=$4 agent=$5 alias=$6 turns=$7 tmo=$8 stall=${9:-0} rpm=${10:-0} bin pid wd rc mark stallmark tick idle elapsed last prev reason now d size fifo fpid pacemark pw nwin wi win off paused cap sum i n
  bin=$(cfg claude_bin); bin=${bin:-claude}
  mark=$out.timeout; stallmark=$out.stall; fin=$out.done; pacemark=$out.paused
  rm -f "$mark" "$stallmark" "$fin" "$pacemark"
  # The child's stdout goes through a live filter that masks the token before anything is written
  # to $out, so the live stream never holds it (even if this runner is killed) and nothing has to
  # be masked afterwards. $|=1 keeps the stream live, line by line.
  fifo=$out.fifo; rm -f "$fifo"
  mkfifo "$fifo" || { err "cannot create a fifo for the output filter"; return 2; }
  OPSX_SCRUB_TOKEN=$TOKEN perl -e '$| = 1; $t = $ENV{OPSX_SCRUB_TOKEN}; while (<STDIN>) { s/\Q$t\E/***/g if length $t; print }' < "$fifo" > "$out" &
  fpid=$!
  (
    export ANTHROPIC_BASE_URL; ANTHROPIC_BASE_URL=$(cfg base_url)
    export ANTHROPIC_AUTH_TOKEN=$TOKEN
    unset ANTHROPIC_API_KEY CLAUDE_CODE_OAUTH_TOKEN ANTHROPIC_MODEL ANTHROPIC_SMALL_FAST_MODEL
    local al v k dt t dtarr
    for al in opus sonnet haiku; do
      v=$(cfg "models.$al")
      if [ -n "$v" ]; then
        k=ANTHROPIC_DEFAULT_$(printf '%s' "$al" | tr '[:lower:]' '[:upper:]')_MODEL
        export "$k=$v"
      fi
    done
    if [ "${ADV_ON:-0}" = 1 ]; then
      export OPSX_ADVISOR_STATE=$ADV_STATE OPSX_ADVISOR_LOG=$ADV_LOG OPSX_ADVISOR_MAX=$ADV_MAX \
             OPSX_ADVISOR_MODEL=$ADV_MODEL OPSX_ADVISOR_TIMEOUT=$ADV_TMO OPSX_ADVISOR_ROOT=$cwd \
             OPSX_ADVISOR_BIN=$bin
    fi
    export MAX_THINKING_TOKENS=0 CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
    for k in $(cfg_keys | grep '^env\.' || true); do
      export "${k#env.}=$(cfg "$k")"
    done
    cd -- "$cwd" || exit 2
    args=(-p --permission-mode bypassPermissions --max-turns "$turns")
    if [ "${STREAM:-0}" = 1 ]; then args+=(--output-format stream-json --verbose); else args+=(--output-format text); fi
    [ "$agent" != - ] && args+=(--agent "ops-$agent")
    [ "$alias" != - ] && args+=(--model "$alias")
    if [ "$agent" != - ]; then
      dt=$(cfg "deny_tools.$agent")
      if [ -n "$dt" ]; then
        IFS=',' read -r -a dtarr <<< "$dt"
        args+=(--disallowedTools)
        for t in "${dtarr[@]}"; do
          t=$(printf '%s' "$t" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
          [ -n "$t" ] && args+=("$t")
        done
      fi
    fi
    if [ "$brief" = - ]; then exec "$bin" "${args[@]}" < /dev/null; fi
    exec "$bin" "${args[@]}" < "$brief"
  ) > "$fifo" 2> "$errf" &
  pid=$!
  (
    # Watchdog: ends the call when it runs longer than tmo seconds in total, or (stream mode)
    # when the live event stream has not grown for `stall` seconds. Time is counted in its own
    # ticks, and a tick that took much longer than asked (the machine slept) counts as one
    # tick, so a laptop sleeping mid-call is never mistaken for a stall or a timeout.
    tick=5; { [ "$tmo" -le 20 ] || { [ "$stall" -gt 0 ] && [ "$stall" -le 20 ]; }; } && tick=1
    idle=0; elapsed=0; last=-1; prev=$(date +%s); reason=""
    # pacing: assistant turns (one request each) seen in the last 60 s, one counter per tick
    pw=${OPSX_RUNNER_PACE_WINDOW:-60}; nwin=$((pw / tick)); [ "$nwin" -ge 1 ] || nwin=1
    wi=0; win=(); off=0; paused=0; cap=$((rpm * 8 * pw / 600)); [ "$cap" -ge 1 ] || cap=1
    i=0; while [ "$i" -lt "$nwin" ]; do win[$i]=0; i=$((i + 1)); done
    while :; do
      sleep "$tick"
      [ -f "$fin" ] && exit 0
      now=$(date +%s); d=$((now - prev)); prev=$now
      [ "$d" -gt $((tick * 6 + 10)) ] && d=$tick
      size=$(stat -f %z "$out" 2>/dev/null || stat -c %s "$out" 2>/dev/null || echo 0)
      if [ "$rpm" -gt 0 ]; then
        n=0
        if [ "$size" -gt "$off" ]; then n=$(tail -c +$((off + 1)) "$out" 2>/dev/null | grep -c '"type":"assistant"'); off=$size; fi
        win[$wi]=$n; wi=$(( (wi + 1) % nwin ))
        sum=0; i=0; while [ "$i" -lt "$nwin" ]; do sum=$((sum + win[i])); i=$((i + 1)); done
        if [ "$sum" -ge "$cap" ] && [ "$paused" -eq 0 ]; then
          paused=1; printf '%s\n' "$sum" > "$pacemark"
          pkill -STOP -P "$pid" 2>/dev/null; kill -STOP "$pid" 2>/dev/null
        elif [ "$sum" -lt "$cap" ] && [ "$paused" -eq 1 ]; then
          paused=0; rm -f "$pacemark"
          pkill -CONT -P "$pid" 2>/dev/null; kill -CONT "$pid" 2>/dev/null
        fi
      fi
      # time spent paused for pacing counts neither as idle nor as elapsed
      if [ "$paused" -eq 1 ]; then continue; fi
      elapsed=$((elapsed + d))
      if [ "$stall" -gt 0 ]; then
        if [ "$size" != "$last" ]; then last=$size; idle=0; else idle=$((idle + d)); fi
        if [ "$idle" -ge "$stall" ]; then reason=stall; break; fi
      fi
      if [ "$elapsed" -ge "$tmo" ]; then reason=timeout; break; fi
    done
    [ -f "$fin" ] && exit 0
    if [ "$reason" = stall ]; then : > "$stallmark"; else : > "$mark"; fi
    pkill -CONT -P "$pid" 2>/dev/null; kill -CONT "$pid" 2>/dev/null
    pkill -TERM -P "$pid" 2>/dev/null; kill -TERM "$pid" 2>/dev/null
    sleep 5
    pkill -KILL -P "$pid" 2>/dev/null; kill -KILL "$pid" 2>/dev/null
  ) > /dev/null 2>&1 &
  wd=$!
  wait "$pid"; rc=$?
  wait "$fpid" 2>/dev/null
  rm -f "$fifo"
  : > "$fin"
  pkill -P "$wd" 2>/dev/null; kill "$wd" 2>/dev/null; wait "$wd" 2>/dev/null
  rm -f "$fin" "$pacemark"
  if [ -f "$stallmark" ]; then rm -f "$stallmark"; return 125; fi
  if [ -f "$mark" ]; then rm -f "$mark"; return 124; fi
  return "$rc"
}

# ---------- commands ----------
cmd_plan() {
  local a
  load_config; validate_config
  for a in $AGENTS; do printf '%s %s\n' "$a" "$(agent_mode "$a")"; done
  [ -n "$CONFIG_FILE" ] && printf '# config: %s\n' "$CONFIG_FILE"
  return 0
}

cmd_agent() {
  local agent=${1:-} brief="" cwd="" logdir="" turns tmo alias rc ts log out errf proj rep c impbrief rv
  [ -n "$agent" ] || die "usage: opsx-runner.sh agent <agent> --brief-file <f> [--cwd <dir>] [--root <dir>] [--log-dir <dir>] [--advisor-model <m>]"
  agent=${agent#ops-}   # ops-applier and applier are the same agent
  shift
  while [ $# -gt 0 ]; do
    case $1 in
      --brief-file) brief=${2:-}; shift 2 ;;
      --cwd)        cwd=${2:-}; shift 2 ;;
      --root)       ROOT_ARG=${2:-}; shift 2 ;;
      --log-dir)    logdir=${2:-}; shift 2 ;;
      --advisor-model) ARG_ADVISOR_MODEL=${2:-}; shift 2 ;;
      *) die "agent: unknown option $1" ;;
    esac
  done
  case " $AGENTS " in *" $agent "*) ;; *) die "unknown agent '$agent' (use: $AGENTS)" ;; esac
  load_config; validate_config
  if [ "$(agent_mode "$agent")" != external ]; then
    die "agent $agent is not external (set opsx.runner.agents.$agent: external in openspec/config.yaml); run it with the Agent tool instead"
  fi
  [ -n "$(cfg base_url)" ] || die "opsx.runner.base_url is not set"
  [ -n "$brief" ] && [ -f "$brief" ] || die "--brief-file is required and must be an existing file"
  cwd=${cwd:-$PROJECT_ROOT}
  [ -d "$cwd" ] || die "--cwd '$cwd' is not a directory"
  resolve_token || exit $?
  turns=$(cfg max_turns); turns=${turns:-60}
  tmo=$(cfg timeout); tmo=${tmo:-1800}
  alias=$(cfg "agent_models.$agent"); alias=${alias:--}
  proj=$(basename -- "$PROJECT_ROOT")
  logdir=${logdir:-${TMPDIR:-/tmp}/opsx-runner-$(id -u)/$proj}
  mkdir -p "$logdir" && chmod 700 "$logdir" 2>/dev/null
  ts=$(date -u +%Y%m%dT%H%M%SZ)
  log=$logdir/$agent-$ts.log
  errf=$(mktemp "${TMPDIR:-/tmp}/opsx-runner-err.XXXXXX")
  STREAM=0
  if [ "$(cfg stream)" != false ] && command -v jq >/dev/null 2>&1; then STREAM=1; fi
  if [ "$STREAM" = 1 ]; then
    out=$logdir/$agent-$ts.stream; : > "$out"; chmod 600 "$out" 2>/dev/null
    printf '# live: %s\n' "$out" >&2
    # shellcheck disable=SC2064
    QUEUE_MARK=$out.queued
    trap "rm -f '$errf' '$errf.brief' '$out.timeout' '$out.stall' '$out.done' '$out.rep' '$out.fifo' '$out.paused'; release_slot" EXIT
  else
    out=$(mktemp "${TMPDIR:-/tmp}/opsx-runner-out.XXXXXX")
    # shellcheck disable=SC2064
    trap "rm -f '$out' '$errf' '$errf.brief' '$out.timeout' '$out.done' '$out.fifo'; release_slot" EXIT
  fi
  mp=$(cfg rate_limit.max_parallel); mp=${mp:-1}
  qt=$(cfg rate_limit.queue_timeout); qt=${qt:-1800}
  acquire_slot "$agent" "$mp" "$qt" || { err "no free runner slot after ${qt}s ($mp slot(s) per endpoint); try again later"; exit 126; }
  ADV_ON=0; advbrief=""
  if advisor_on "$agent"; then
    ADV_CMD=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/opsx-advisor.sh
    if [ -x "$ADV_CMD" ]; then
      ADV_ON=1
      ADV_MAX=$(cfg advisor.max_calls); ADV_MAX=${ADV_MAX:-3}
      ADV_MODEL=$(advisor_model "$agent")
      ADV_TMO=$(cfg advisor.timeout); ADV_TMO=${ADV_TMO:-300}
      ADV_LOG=$logdir/$agent-$ts.advisor; ADV_STATE=$ADV_LOG.count
      : > "$ADV_LOG"; printf '0\n' > "$ADV_STATE"; chmod 600 "$ADV_LOG" "$ADV_STATE" 2>/dev/null
      advbrief=$errf.brief
      {
        printf 'ADVISOR (budget %s calls for this run). A stronger model is available to you as an advisor; using it well is part of the task.\n' "$ADV_MAX"
        printf 'Run it through your Bash tool:\n  %s "your question" [--file <path inside your working directory>]...\n' "$ADV_CMD"
        printf '1. Before you start each group of tasks, write two lines in your notes: which parts are complex or ambiguous (a tool configuration you have not seen work, mocks of external services, mutation survivors, a spec that may disagree with the code, anything you are unsure about). If there is any, ask the advisor ONE question about those parts before you implement.\n'
        printf '2. Ask again after two failed attempts at the same problem, and before deciding that a spec scenario is a bug in the production code rather than in your test.\n'
        printf '3. Put the exact failing output or code in the question: the advisor cannot see your files unless you pass them with --file, it has no tools and never edits anything. Never send credentials.\n'
        printf '4. If it says the budget is used up or it is unavailable, decide on your own and note the assumption in your report. State in your report how many advisor calls you made and what you asked.\n'
        printf '\n--- TASK BRIEF ---\n'
        cat "$brief"
      } > "$advbrief"
      brief=$advbrief
      printf '# advisor: on (model %s, budget %s calls)\n' "$ADV_MODEL" "$ADV_MAX" >&2
    else
      err "warning: advisor enabled but $ADV_CMD is not executable; running without it"
    fi
  fi
  IMPR_FILE=$(cfg improvements_file)
  if [ -n "$IMPR_FILE" ]; then
    impbrief=$errf.brief
    {
      cat "$brief"
      printf '\n\n--- REPORT: IMPROVEMENTS ---\nEnd your final report with a section that starts with the line `IMPROVEMENTS:` followed by one line per item, each starting with `- `: anything you noticed that should be improved in this brief, the specs, the tooling, the models or the code (rules you could not follow, steps that were unclear, commands that failed for a tooling reason, things you had to guess). Write `IMPROVEMENTS: none` when there is nothing. Be specific and short.\n'
    } > "$impbrief.new" && mv "$impbrief.new" "$impbrief"
    brief=$impbrief
  fi
  stall=$(cfg stall_timeout); stall=${stall:-900}
  if [ "$STREAM" != 1 ]; then stall=0; fi
  if [ "$ADV_ON" = 1 ] && [ "$stall" -gt 0 ] && [ "$stall" -lt $((ADV_TMO + 60)) ]; then stall=$((ADV_TMO + 60)); fi
  rpm=$(cfg rate_limit.requests_per_minute); rpm=${rpm:-0}
  if [ "$STREAM" != 1 ]; then rpm=0; fi
  retries=$(cfg rate_limit.max_retries); retries=${retries:-3}
  rwait=$(cfg rate_limit.retry_wait); rwait=${rwait:-30}
  attempt=0
  while :; do
    attempt=$((attempt + 1))
    run_child "$cwd" "$brief" "$out" "$errf" "$agent" "$alias" "$turns" "$tmo" "$stall" "$rpm"; rc=$?
    if [ "$rc" -ne 124 ] && [ "$rc" -ne 125 ] && [ "$attempt" -le "$retries" ] && is_rate_limited "$out" "$errf" "$rc"; then
      wait_s=$((rwait * (1 << (attempt - 1)))); [ "$wait_s" -le 600 ] || wait_s=600
      printf '# rate limited by the server (attempt %s of %s): waiting %ss before retrying\n' "$attempt" "$((retries + 1))" "$wait_s" >&2
      cp "$out" "$out.try$attempt" 2>/dev/null; : > "$out"
      : > "$out.ratewait"; sleep "$wait_s"; rm -f "$out.ratewait"
      continue
    fi
    break
  done
  if [ "$attempt" -gt 1 ]; then printf '# rate limit: %s attempt(s) used\n' "$attempt" >&2; fi
  [ -n "$advbrief" ] && rm -f "$advbrief"
  rep=$(report_text "$out")
  if [ -n "$IMPR_FILE" ]; then
    # append the agent's IMPROVEMENTS lines to the shared notes file (masked, one per line)
    printf '%s\n' "$rep" | awk '/^[[:space:]]*IMPROVEMENTS:/ { on = 1; r = $0; sub(/^[[:space:]]*IMPROVEMENTS:[[:space:]]*/, "", r); if (r != "" && tolower(r) != "none") print r; next }
        on && /^[[:space:]]*$/ { on = 0 } on && /^[A-Z][A-Z_ ]+:/ { on = 0 } on { print }' \
      | sed -e 's/^[[:space:]]*[-*][[:space:]]*//' | grep -v '^[[:space:]]*$' | scrubstr > "$errf.impr"
    if [ -s "$errf.impr" ]; then
      { printf '\n## Reported by ops-%s (%s)\n' "$agent" "$ts"; sed 's/^/- /' "$errf.impr"; } >> "$IMPR_FILE" 2>/dev/null \
        && printf '# improvements: %s item(s) appended to %s\n' "$(grep -c '' "$errf.impr")" "$IMPR_FILE" >&2
    fi
    rm -f "$errf.impr"
  fi
  rv=$(cfg "require_verdict.$agent")
  if [ -z "$rv" ]; then case $agent in eval|reviewer|security|qa) rv=true ;; *) rv=false ;; esac; fi
  if [ "$rv" = true ] && [ "$rc" -eq 0 ] && ! printf '%s\n' "$rep" | grep -qE 'VERDICT:[[:space:]]*[*_`]*[[:space:]]*(PASS|FAIL|SKIP|BLOCKED)'; then
    err "ops-$agent exited 0 but its report has no VERDICT line: treating it as incomplete (exit 4)"; rc=4
  fi
  # A verdict that contradicts the report itself is no verdict: an eval that prints PASS next to
  # "N fail" in its own score, and a gate agent that SKIPs because the work is "too large".
  case $agent in
    eval|reviewer|security|qa)
      if [ "$rc" -eq 0 ]; then
        vd=$(printf '%s\n' "$rep" | grep -oE 'VERDICT:[[:space:]]*[*_`]*[[:space:]]*(PASS|FAIL|SKIP|BLOCKED)' | tail -1 | grep -oE 'PASS|FAIL|SKIP|BLOCKED')
        if [ "$agent" = eval ] && [ "$vd" = PASS ]; then
          nf=$(printf '%s\n' "$rep" | grep -oE '[0-9]+ fail' | head -1 | grep -oE '[0-9]+')
          if [ -n "$nf" ] && [ "$nf" -gt 0 ]; then
            err "ops-$agent printed VERDICT: PASS but its own score reports $nf fail: contradictory, treating it as incomplete (exit 4)"; rc=4
          fi
        fi
        if [ "$vd" = SKIP ] && printf '%s\n' "$rep" | grep -qiE 'too large|too many|exceed|tool.usage|time (and|or) tool|limits? for this run|not enough time|workload|too much work'; then
          err "ops-$agent printed VERDICT: SKIP because of workload, which its rules do not allow: treating it as incomplete (exit 4)"; rc=4
        fi
      fi ;;
  esac
  # Reviewer/security reports can be checked objectively (opsx-report-lint.sh): evidence that exists,
  # every dispatcher note answered, a verdict that agrees with the findings, files really read.
  if [ "$rc" -eq 0 ]; then
    case $agent in reviewer|security)
      if [ "$(cfg "report_lint.$agent")" = true ]; then
        lintbin=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/opsx-report-lint.sh
        if [ -x "$lintbin" ]; then
          printf '%s\n' "$rep" > "$errf.rep"
          lmr=$(cfg report_lint.min_read); lmr=${lmr:-5}
          lst=""; [ "${STREAM:-0}" = 1 ] && lst=$out
          lres=$("$lintbin" --report "$errf.rep" --cwd "$cwd" --brief "$brief" --min-read "$lmr" --stream "$lst" 2>&1); lrc=$?
          rm -f "$errf.rep"
          if [ "$lrc" -ne 0 ]; then
            err "ops-$agent report failed the objective lint, treating it as incomplete (exit 4); fix these and rerun:"
            printf '%s\n' "$lres" | sed 's/^/  lint: /' >&2; rc=4
          fi
        else err "warning: report_lint.$agent is on but $lintbin is missing"; fi
      fi ;;
    esac
  fi
  { printf '# agent=%s alias=%s exit=%s cwd=%s\n' "$agent" "$alias" "$rc" "$cwd"; printf '%s' "$rep" | scrubstr; printf '\n--- stderr ---\n'; scrub "$errf"; } > "$log"
  chmod 600 "$log" 2>/dev/null
  printf '%s' "$rep" | scrubstr; printf '\n'
  if [ "$ADV_ON" = 1 ]; then
    printf '# advisor: %s of %s calls used (log: %s)\n' "$(cat "$ADV_STATE" 2>/dev/null || echo 0)" "$ADV_MAX" "$ADV_LOG" >&2
    printf '# advisor_calls=%s\n' "$(cat "$ADV_STATE" 2>/dev/null || echo 0)" >> "$log"
  fi
  printf '# log: %s\n' "$log" >&2
  if [ "$rc" -eq 124 ]; then err "ops-$agent timed out after ${tmo}s"; fi
  if [ "$rc" -eq 125 ]; then
    err "ops-$agent looked stuck: no new event for ${stall}s, so it was ended (partial report above; stream: $out)"
    if [ "$STREAM" = 1 ]; then
      { printf 'opsx-runner: last events before it stalled (%s assistant turns, %s tool calls):\n' \
          "$(jq -Rn "$JQ_STATS" -r < "$out" 2>/dev/null | cut -d' ' -f1)" "$(jq -Rn "$JQ_STATS" -r < "$out" 2>/dev/null | cut -d' ' -f2)"
        jq -Rr "$JQ_EVENTS" < "$out" 2>/dev/null | tail -n 6 | scrubstr; printf '\n'; } >&2
    fi
  fi
  exit "$rc"
}

cmd_status() {
  local agent="" lines=15 logdir="" proj f age now mt stats turns tools done state pid stl rep verdict tests editloop
  while [ $# -gt 0 ]; do
    case $1 in
      --lines)   lines=${2:-15}; shift 2 ;;
      --log-dir) logdir=${2:-}; shift 2 ;;
      --root)    ROOT_ARG=${2:-}; shift 2 ;;
      -*) die "status: unknown option $1" ;;
      *) agent=${1#ops-}; shift ;;
    esac
  done
  command -v jq >/dev/null 2>&1 || die "status needs jq"
  load_config
  stl=$(cfg stall_timeout); stl=${stl:-900}; [ "$stl" -gt 0 ] || stl=900
  proj=$(basename -- "${PROJECT_ROOT:-$PWD}")
  logdir=${logdir:-${TMPDIR:-/tmp}/opsx-runner-$(id -u)/$proj}
  # shellcheck disable=SC2012
  f=$(ls -t "$logdir"/${agent:-*}-*.stream 2>/dev/null | head -1)
  [ -n "$f" ] || { printf 'no stream found in %s (agent=%s)\n' "$logdir" "${agent:-any}"; return 1; }
  now=$(date +%s); mt=$(stat -f %m "$f" 2>/dev/null || stat -c %Y "$f"); age=$((now-mt))
  stats=$(jq -Rn "$JQ_STATS" -r < "$f" 2>/dev/null); set -- $stats
  turns=${1:-0}; tools=${2:-0}; done=${3:-false}
  pid=$(pgrep -f "agent ops-${agent:-[a-z]*}" | head -1)
  if [ -f "$f.ratewait" ]; then state="waiting to retry after a rate-limit answer from the server"
  elif [ -f "$f.queued" ]; then state="waiting for a free runner slot"
  elif [ -f "$f.paused" ]; then state="paused by request pacing ($(cat "$f.paused") assistant turns in the last 60 s)"
  elif [ "$done" = true ]; then state=finished
  elif [ -z "$pid" ] && [ ! -f "$f.queued" ]; then state="not running (ended without a result: killed, timed out or crashed)"
  elif [ "$age" -gt "$(( ${stl:-900} / 2 ))" ]; then state="running but SILENT for ${age}s (the watchdog ends it as stuck after ${stl:-900}s without an event)"
  else state=running; fi
  # verdict: only the absence of events means stuck; failing tests, retries and long
  # debugging while events keep flowing are work, and a repeated command is only a loop hint.
  rep=$(jq -Rr 'fromjson? | select(.type=="assistant") | .message.content[]? | select(.type=="tool_use" and .name!="Edit" and .name!="Write" and .name!="MultiEdit") | "\(.name) \((.input.command // .input.file_path // .input.pattern // (.input|tostring))|tostring)"' "$f" 2>/dev/null \
        | tail -n 30 | awk '{ if ($0==last) n++; else { n=1; last=$0 } } END { print n+0 }')
  tests=$(jq -Rrn '[inputs|fromjson?] | (map(select(.type=="assistant")|.message.content[]?|select(.type=="tool_use" and .name=="Bash" and ((.input.command//"")|test("vitest|test:cov|pnpm (run )?test|opsx-eval")))|.id)) as $ids | (map(select(.type=="user")|.message.content[]?|select(.type=="tool_result" and (.tool_use_id as $t | $ids|index($t))))) as $res | "\($ids|length) \(if ($res|length)==0 then "n/a" else ($res[-1].content|if type=="array" then map(.text//"")|join(" ") else tostring end|if test("[1-9][0-9]* failed|FAIL|Error") then "fail" elif test("passed|PASS|✓") then "pass" else "unknown" end) end)"' < "$f" 2>/dev/null)
  editloop=$(jq -Rr 'fromjson? | select(.type=="assistant") | .message.content[]? | select(.type=="tool_use" and (.name=="Edit" or .name=="Write" or .name=="MultiEdit")) | (.input.file_path // empty)' "$f" 2>/dev/null | tail -n 40 | sort | uniq -c | sort -rn | awk 'NR==1 && $1>=6 { print $1 " " $2 }')
  if [ -f "$f.ratewait" ] || [ -f "$f.queued" ] || [ -f "$f.paused" ]; then verdict="WAITING (not stuck): $state"
  elif [ "$done" = true ]; then verdict=finished
  elif [ -z "$pid" ]; then verdict="ended without a result (killed, timed out or crashed)"
  elif [ "$age" -gt "$stl" ]; then verdict="STUCK: no event for ${age}s (stall_timeout ${stl}s), the watchdog ends the call"
  elif [ "$age" -gt "$(( stl / 2 ))" ]; then verdict="SLOW: no event for ${age}s; not stuck yet, the watchdog ends the call only after ${stl}s without any event"
  elif [ "${rep:-0}" -ge 6 ]; then verdict="WORKING, but it repeated the same command ${rep} times in a row (possible loop, keep watching); events are still flowing"
  elif [ -n "$editloop" ]; then verdict="WORKING, but it edited ${editloop% *} times the same file (${editloop#* }) in its last 40 tool calls (possible loop, keep watching); events are still flowing"
  else verdict="WORKING: events are flowing (last event ${age}s ago); failing tests and retries are normal work, not a stall"; fi
  printf 'stream:    %s\n' "$f"
  printf 'state:     %s\n' "$state"
  printf 'verdict:   %s\n' "$verdict"
  printf 'progress:  %s assistant turns, %s tool calls, last event %ss ago\n' "$turns" "$tools" "$age"
  [ -n "$tests" ] && printf 'tests:     %s test/eval run(s) so far (last result: %s)\n' "${tests% *}" "${tests#* }"
  if [ -f "${f%.stream}.advisor.count" ]; then
    printf 'advisor:   %s calls used so far (%s)\n' "$(cat "${f%.stream}.advisor.count")" "${f%.stream}.advisor"
  fi
  printf -- '--- last %s events ---\n' "$lines"
  jq -Rr "$JQ_EVENTS" < "$f" 2>/dev/null | tail -n "$lines" | scrubstr
  printf '\n'
}

cmd_doctor() {
  local ping=0 a mode bin cred rc out errf cwd advm advo advrc
  while [ $# -gt 0 ]; do
    case $1 in
      --ping) ping=1; shift ;;
      --root) ROOT_ARG=${2:-}; shift 2 ;;
      *) die "doctor: unknown option $1" ;;
    esac
  done
  load_config; validate_config
  printf 'config:    %s\n' "${CONFIG_FILE:-none found}"
  if ! has_runner; then printf 'runner:    not configured (every agent runs inline)\n'; return 0; fi
  printf 'endpoint:  %s\n' "$(cfg base_url)"
  printf 'models:    opus=%s sonnet=%s haiku=%s\n' "$(cfg models.opus)" "$(cfg models.sonnet)" "$(cfg models.haiku)"
  a=$(cfg timeout); m=$(cfg max_turns)
  printf 'timeout:   %ss  max_turns: %s  stall_timeout: %ss\n' "${a:-1800}" "${m:-60}" "$(cfgd stall_timeout 900)"
  for a in $AGENTS; do
    mode=$(agent_mode "$a")
    printf 'agent:     %-9s %s%s\n' "$a" "$mode" "$( [ -n "$(cfg "agent_models.$a")" ] && printf ' (alias %s)' "$(cfg "agent_models.$a")")"
  done
  for a in $AGENTS; do
    [ -n "$(cfg "deny_tools.$a")" ] && printf 'deny_tools: %-9s %s pattern(s) switched off\n' "$a" "$(printf '%s' "$(cfg "deny_tools.$a")" | tr ',' '\n' | grep -c .)"
  done
  printf 'rate_limit: max_parallel %s, requests_per_minute %s, max_retries %s, retry_wait %ss, queue_timeout %ss\n' \
    "$(cfgd rate_limit.max_parallel 1)" "$(cfgd rate_limit.requests_per_minute '0 (off)')" \
    "$(cfgd rate_limit.max_retries 3)" "$(cfgd rate_limit.retry_wait 30)" "$(cfgd rate_limit.queue_timeout 1800)"
  if [ "$(cfg advisor.enabled)" = true ]; then
    m=$(cfg advisor.max_calls); mode=$(cfg advisor.timeout)
    printf 'advisor:   on, budget %s calls, timeout %ss (external agents only)\n' "${m:-3}" "${mode:-300}"
    for a in $AGENTS; do
      [ "$(agent_mode "$a")" = external ] || continue
      if advisor_on "$a"; then printf 'advisor:   %-9s model %s\n' "$a" "$(advisor_model "$a")"; else printf 'advisor:   %-9s off\n' "$a"; fi
    done
  else
    printf 'advisor:   off\n'
  fi
  bin=$(cfg claude_bin); bin=${bin:-claude}
  if command -v "$bin" >/dev/null 2>&1; then printf 'claude:    found (%s)\n' "$bin"; else printf 'claude:    NOT FOUND (%s)\n' "$bin"; fi
  if resolve_token 2>/dev/null; then cred=found; else cred=MISSING; fi
  printf 'credential: %s (env=%s keychain=%s)\n' "$cred" "$(cfg auth_token_env)" "$(cfg auth_token_keychain)"
  if [ "$ping" -eq 1 ]; then
    [ "$cred" = found ] || { err "cannot ping without a credential"; exit 3; }
    out=$(mktemp "${TMPDIR:-/tmp}/opsx-runner-out.XXXXXX"); errf=$(mktemp "${TMPDIR:-/tmp}/opsx-runner-err.XXXXXX")
    printf 'Reply with exactly: pong\n' > "$out.brief"
    cwd=${PROJECT_ROOT:-$PWD}
    run_child "$cwd" "$out.brief" "$out" "$errf" - - 1 120; rc=$?
    printf 'ping:      exit %s: %s\n' "$rc" "$(scrub "$out" | head -c 120 | tr '\n' ' ')"
    if [ "$(cfg advisor.enabled)" = true ]; then
      advm=$(advisor_model applier); advo=$(OPSX_ADVISOR_MODEL=$advm OPSX_ADVISOR_BIN=$bin bash "$(dirname -- "${BASH_SOURCE[0]}")/opsx-advisor.sh" --ping 2>&1); advrc=$?
      printf 'advisor ping: exit %s: %s\n' "$advrc" "$(printf '%s' "$advo" | head -c 120 | tr '\n' ' ')"
    fi
    rm -f "$out" "$errf" "$out.brief" "$out.timeout" "$out.done"
    exit "$rc"
  fi
  return 0
}

ROOT_ARG=""; ARG_ADVISOR_MODEL=""
[ $# -gt 0 ] || { sed -n '2,/^set -u/p' "$0" | sed -n '2,20p' | sed 's/^# \{0,1\}//' >&2; exit 2; }
sub=$1; shift
case $sub in
  plan)
    while [ $# -gt 0 ]; do
      case $1 in --root) ROOT_ARG=${2:-}; shift 2 ;; *) die "plan: unknown option $1" ;; esac
    done
    cmd_plan ;;
  agent)  cmd_agent "$@" ;;
  status) cmd_status "$@" ;;
  doctor) cmd_doctor "$@" ;;
  -h|--help|help) sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//' ;;
  *) die "unknown command '$sub' (plan, agent, status, doctor)" ;;
esac
