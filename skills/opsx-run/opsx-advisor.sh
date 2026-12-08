#!/usr/bin/env bash
# opsx-advisor.sh — let an external sub-agent (a model on a private LLM server) ask a
# stronger model for advice in the middle of its task.
#
# Usage (called by the sub-agent through its Bash tool):
#   opsx-advisor.sh [--file <path>]... "<question>"      # or the question on stdin
#   opsx-advisor.sh --ping                               # one tiny call, no budget (doctor)
#
# opsx-runner.sh turns this on for an external agent only, by exporting:
#   OPSX_ADVISOR_STATE    counter file (calls used so far)
#   OPSX_ADVISOR_MAX      call budget for this run
#   OPSX_ADVISOR_MODEL    model or alias for the advisor (default fable)
#   OPSX_ADVISOR_LOG      per-call log (question head, files, exit)
#   OPSX_ADVISOR_ROOT     directory --file paths must stay inside (the agent's cwd)
#   OPSX_ADVISOR_TIMEOUT  seconds per call (default 300)
#   OPSX_ADVISOR_BIN      claude binary (default claude)
# Without OPSX_ADVISOR_STATE the advisor is off and this script says so.
#
# The advisor is a separate `claude -p` process with no tools (`--tools ""`), one turn,
# started from a scratch directory, with the private-server environment removed so it uses
# the normal Claude login. It sees only the question and the files named with --file
# (inside the root; secrets-looking files and .git are refused; sizes capped), with
# credential-looking strings redacted. It never edits anything.
# Exit: 0 answer printed, 1 advisor unavailable, 2 usage or not enabled, 3 budget used up.
set -u

err() { printf 'opsx-advisor: %s\n' "$*" >&2; }

PING=0; FILES=(); Q=""
while [ $# -gt 0 ]; do
  case $1 in
    --ping) PING=1; shift ;;
    --file) [ -n "${2:-}" ] || { err "--file needs a path"; exit 2; }; FILES+=("$2"); shift 2 ;;
    -h|--help) sed -n '2,/^set -u/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    --) shift; Q="${Q:+$Q }$*"; break ;;
    *) Q="${Q:+$Q }$1"; shift ;;
  esac
done

MODEL=${OPSX_ADVISOR_MODEL:-fable}
BIN=${OPSX_ADVISOR_BIN:-claude}
TMO=${OPSX_ADVISOR_TIMEOUT:-300}
ROOT=${OPSX_ADVISOR_ROOT:-$PWD}
ROOT=$(cd -- "$ROOT" 2>/dev/null && pwd -P) || { err "OPSX_ADVISOR_ROOT is not a directory"; exit 2; }

if [ "$PING" -eq 0 ]; then
  [ -n "${OPSX_ADVISOR_STATE:-}" ] || { err "the advisor is not enabled for this agent (opsx.runner.advisor.enabled)"; exit 2; }
  [ -n "$Q" ] || { [ -t 0 ] || Q=$(cat); }
  [ -n "$Q" ] || { err 'usage: opsx-advisor.sh [--file <path>]... "<question>"'; exit 2; }
fi

redact() { sed -E 's/sk-[A-Za-z0-9_-]{12,}/[redacted]/g; s/([Aa][Pp][Ii][_-]?[Kk][Ee][Yy]|[Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd])([=:"'"'"' ]+)[^[:space:]"'"'"']{6,}/\1\2[redacted]/g; s/[Bb]earer [A-Za-z0-9._-]{12,}/Bearer [redacted]/g'; }

if [ "$PING" -eq 1 ]; then
  PROMPT='Reply with exactly: pong'
  MAXN=0; COUNT=0
else
  MAXN=${OPSX_ADVISOR_MAX:-3}
  COUNT=$(cat "$OPSX_ADVISOR_STATE" 2>/dev/null || echo 0)
  case $COUNT in ''|*[!0-9]*) COUNT=0 ;; esac
  if [ "$COUNT" -ge "$MAXN" ]; then
    printf 'ADVISOR BUDGET USED UP (%s of %s calls). Decide on your own, write the assumption you made into your report, and continue.\n' "$COUNT" "$MAXN"
    exit 3
  fi
  # ---- files: inside the root, no secrets, capped
  BODY=""; TOTAL=0; USED=""
  for f in ${FILES[@]+"${FILES[@]}"}; do
    case $f in /*) p=$f ;; *) p=$ROOT/$f ;; esac
    d=$(cd -- "$(dirname -- "$p")" 2>/dev/null && pwd -P) || { err "cannot read $f"; exit 2; }
    p=$d/$(basename -- "$p")
    case $p in "$ROOT"/*) ;; *) err "refusing $f: outside $ROOT"; exit 2 ;; esac
    [ -f "$p" ] || { err "cannot read $f: not a regular file"; exit 2; }
    case "/${p#"$ROOT"/}" in */.git/*) err "refusing $f: inside .git"; exit 2 ;; esac
    case $(basename -- "$p" | tr '[:upper:]' '[:lower:]') in
      .env|.env.*|*.pem|*.key|*.p12|*.pfx|id_rsa*|id_ed25519*|*secret*|*credential*|*.keychain*|.npmrc|.netrc)
        err "refusing $f: looks like a secret file"; exit 2 ;;
    esac
    room=$((80000 - TOTAL)); [ "$room" -gt 0 ] || { err "file budget used up, skipping $f"; continue; }
    cap=30000; [ "$room" -lt "$cap" ] && cap=$room
    chunk=$(head -c "$cap" "$p" | redact)
    TOTAL=$((TOTAL + ${#chunk}))
    BODY="$BODY

=== FILE ${p#"$ROOT"/} ===
$chunk"
    [ "$(wc -c < "$p")" -gt "$cap" ] && BODY="$BODY
[... truncated at $cap bytes ...]"
    USED="$USED ${p#"$ROOT"/}"
  done
  PROMPT="$(printf '%s' "$Q" | redact)${BODY}"
fi

SYS='You are a senior engineer giving advice to a smaller coding model that is stuck or unsure in the middle of a task. You have no tools and cannot see the repository beyond what is pasted below. Answer in at most 250 words: say what is most likely wrong or which choice is right, then the concrete next step (a short code snippet is fine, never a whole file). If the question lacks the information to answer, say exactly what to paste next. Do not ask follow-up questions.'

if [ "$PING" -eq 0 ]; then printf '%s\n' "$((COUNT + 1))" > "$OPSX_ADVISOR_STATE"; fi

WORK=$(mktemp -d "${TMPDIR:-/tmp}/opsx-advisor.XXXXXX") || { err "cannot create a scratch directory"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
rc=0
ans=$(cd "$WORK" && printf '%s' "$PROMPT" | perl -e 'alarm shift; exec @ARGV' "$TMO" \
  env -u ANTHROPIC_BASE_URL -u ANTHROPIC_AUTH_TOKEN -u ANTHROPIC_API_KEY -u ANTHROPIC_MODEL \
      -u ANTHROPIC_SMALL_FAST_MODEL -u ANTHROPIC_DEFAULT_OPUS_MODEL -u ANTHROPIC_DEFAULT_SONNET_MODEL \
      -u ANTHROPIC_DEFAULT_HAIKU_MODEL -u MAX_THINKING_TOKENS -u CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING \
      -u CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC -u CLAUDE_CODE_AUTO_COMPACT_WINDOW -u CLAUDE_CODE_OAUTH_TOKEN \
      "$BIN" -p --model "$MODEL" --tools "" --max-turns 1 --no-session-persistence \
      --system-prompt "$SYS" --output-format text 2>"$WORK/err") || rc=$?

if [ -n "${OPSX_ADVISOR_LOG:-}" ] && [ "$PING" -eq 0 ]; then
  printf '%s call %s/%s exit=%s model=%s files=[%s] q=%s\n' "$(date -u +%FT%TZ)" "$((COUNT + 1))" "$MAXN" "$rc" "$MODEL" "${USED# }" \
    "$(printf '%s' "$Q" | redact | tr '\n' ' ' | head -c 160)" >> "$OPSX_ADVISOR_LOG" 2>/dev/null
fi

if [ "$rc" -ne 0 ] || [ -z "$ans" ]; then
  reason=$(head -c 200 "$WORK/err" | tr '\n' ' ')
  [ "$rc" -eq 142 ] && reason="timed out after ${TMO}s"
  printf 'ADVISOR UNAVAILABLE (%s). Continue on your own and note the open question in your report.\n' "${reason:-exit $rc}"
  [ "$PING" -eq 1 ] && printf 'ping: failed (%s)\n' "${reason:-exit $rc}" >&2
  exit 1
fi
if [ "$PING" -eq 1 ]; then printf '%s\n' "$ans" | head -c 120; printf '\n'; exit 0; fi
printf '%s\n' "$ans" | head -c 6000
printf '\n(advisor call %s of %s used)\n' "$((COUNT + 1))" "$MAXN"
exit 0
