#!/usr/bin/env bash
# Fake `curl` that plays OpenBot's Local scripts API, for the tests. Put it on
# PATH as `curl`. Nothing leaves the machine.
#
# State lives in $FAKE_OB (a scratch folder):
#   port, token         the port and token OpenBot "runs" with now; a request
#                       to another port fails like a closed port (exit 7), one
#                       with another bearer token gets 401
#   agents.json         the GET /v1/agents answer (default: one agent opsx)
#   msg_code            when present, POST /messages answers this status
#   auto                when present ("completed <answer>"), new deliveries
#                       start completed with that answer
#   deliveries/<id>.json  GET /deliveries/<id> (404 when missing)
#   pending.json        GET /pending (default: nothing pending)
#   clear_code          POST /context/clear status (default 200)
#   calls/<n>.call      one log per request: ARGV, METHOD, URL, HDR lines (the
#                       -H values and the contents of -H @files), BODY
# $FAKE_CURL_EXIT makes every call fail with that exit code.
set -u
D=${FAKE_OB:?FAKE_OB is not set}
mkdir -p "$D/calls" "$D/deliveries"
# One request at a time (the listener and detached senders run at once).
exec 9>"$D/.lock"; flock 9
seq_n() { local f=$D/$1 n; n=$(( $(cat "$f" 2>/dev/null || echo 0) + 1 )); printf '%s' "$n" > "$f"; printf '%s' "$n"; }
n=$(seq_n counter)
log=$D/calls/$(printf '%06d' "$n").call
method=GET url="" wfmt="" prev="" body="" hdrs=() data=0
for a in "$@"; do
  case "$prev" in
    -X) method=$a ;;
    -H) case $a in @*) while IFS= read -r l; do hdrs+=("$l"); done < "${a#@}" ;; *) hdrs+=("$a") ;; esac ;;
    -w) wfmt=$a ;;
    --data-binary) data=1 ;;
  esac
  case $a in http://*|https://*) url=$a ;; esac
  prev=$a
done
[ "$data" -eq 0 ] || body=$(cat)
{
  printf 'ARGV:'; printf ' %s' "$@"; printf '\n'
  printf 'METHOD: %s\nURL: %s\n' "$method" "$url"
  for h in "${hdrs[@]+"${hdrs[@]}"}"; do printf 'HDR: %s\n' "$h"; done
  printf 'BODY:\n%s\n' "$body"
} > "$log.tmp"
mv "$log.tmp" "$log"
rc=${FAKE_CURL_EXIT:-0}
if [ "$rc" -ne 0 ]; then echo "curl: ($rc) Failed to connect" >&2; exit "$rc"; fi
port=$(cat "$D/port" 2>/dev/null)
case $url in "http://127.0.0.1:$port/"*) ;; *) echo "curl: (7) Failed to connect" >&2; exit 7 ;; esac
path=${url#"http://127.0.0.1:$port"}
auth=""
for h in "${hdrs[@]+"${hdrs[@]}"}"; do case $h in Authorization:*) auth=${h#Authorization: } ;; esac; done
code=200 out='{}'
if [ "$auth" != "Bearer $(cat "$D/token" 2>/dev/null)" ]; then
  code=401 out='{"error":"unauthorized"}'
else
  agents=$(cat "$D/agents.json" 2>/dev/null || printf '[{"id":"agent-opsx","name":"opsx","routines":[]}]')
  has_agent() { printf '%s' "$agents" | jq -e --arg i "$1" 'any(.[]; .id == $i)' >/dev/null 2>&1; }
  case "$method $path" in
    "GET /v1/agents") out=$agents ;;
    "POST /v1/agents/"*/messages)
      a=${path#/v1/agents/}; a=${a%/messages}
      if ! has_agent "$a"; then code=404 out='{"error":"not found"}'
      elif [ -f "$D/msg_code" ]; then code=$(cat "$D/msg_code") out='{"error":"limit"}'
      else
        k=$(seq_n deliveries.n); id=d$k
        if [ -f "$D/auto" ]; then
          read -r st ans < "$D/auto"
          jq -nc --arg id "$id" --arg s "$st" --arg a "$ans" '{id:$id,status:$s,turnId:"t",error:null,answer:$a}' > "$D/deliveries/$id.json"
        else
          jq -nc --arg id "$id" '{id:$id,status:"queued",turnId:null,error:null,answer:null}' > "$D/deliveries/$id.json"
        fi
        code=202 out=$(jq -nc --arg id "$id" --arg a "$a" '{messageId:("m"+$id),deliveries:[{id:$id,recipientAgentId:$a,status:"queued",position:0}]}')
      fi ;;
    "GET /v1/agents/"*/deliveries/*)
      id=${path##*/}
      if [ -f "$D/deliveries/$id.json" ]; then out=$(cat "$D/deliveries/$id.json"); else code=404 out='{"error":"not found"}'; fi ;;
    "GET /v1/agents/"*/pending)
      out=$(cat "$D/pending.json" 2>/dev/null || printf '{"prompts":[],"approvals":[],"browserTakeovers":[]}') ;;
    "POST /v1/agents/"*/prompts/*/answer) out='{"ok":true}' ;;
    "POST /v1/agents/"*/context/clear)
      code=$(cat "$D/clear_code" 2>/dev/null || echo 200); out='{"ok":true}' ;;
    *) code=404 out='{"error":"no route"}' ;;
  esac
fi
printf '%s' "$out"
[ -z "$wfmt" ] || printf '%b' "${wfmt//'%{http_code}'/$code}"
exit 0
