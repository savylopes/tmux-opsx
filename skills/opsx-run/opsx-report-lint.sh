#!/usr/bin/env bash
# opsx-report-lint.sh: objective check of a reviewer/security report, no LLM.
#
#   opsx-report-lint.sh --report <file> --cwd <dir> [--brief <file>] [--stream <file>] [--min-read N]
#
# A small model can print `VERDICT: PASS` next to "findings" that are only remarks and answer
# none of the dispatcher's notes. This lint rejects a report that:
#   1. has a finding ([P0]-[P3] line) with no `path:line` that exists in the checkout;
#   2. leaves a numbered "Dispatcher notes" item of the brief without a `NOTE <n>: ...` line
#      (DEFECT | NOT A DEFECT | UNCLEAR) carrying evidence (UNCLEAR needs none);
#   3. says PASS while listing a P0/P1 finding, or FAIL without any P0/P1 finding;
#   4. has no `READ: a, b, ...` line, or lists fewer than --min-read (default 5) existing files
#      that the event stream shows were really opened (when a stream file is given).
# SKIP reports are only checked for rule 4's absence (nothing to read) and are accepted.
# Prints one problem per line on stdout; exit 0 clean, 1 problems, 2 usage.
set -u

report=""; cwd=""; brief=""; stream=""; minread=5
while [ $# -gt 0 ]; do
  case $1 in
    --report) report=${2:-}; shift 2 ;;
    --cwd) cwd=${2:-}; shift 2 ;;
    --brief) brief=${2:-}; shift 2 ;;
    --stream) stream=${2:-}; shift 2 ;;
    --min-read) minread=${2:-5}; shift 2 ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    *) echo "opsx-report-lint: unknown argument '$1'" >&2; exit 2 ;;
  esac
done
[ -f "$report" ] && [ -d "$cwd" ] || { echo "opsx-report-lint: --report <file> and --cwd <dir> are required" >&2; exit 2; }
case $minread in ''|*[!0-9]*) echo "opsx-report-lint: --min-read must be a number" >&2; exit 2 ;; esac

problems=0
bad() { printf '%s\n' "$1"; problems=$((problems+1)); }

# evidence <text>: succeed when the text holds a path:line whose file exists in cwd and has that line.
EVRE='[][A-Za-z0-9_@./()-]+\.[A-Za-z0-9]+:[0-9]+'
evidence() {
  local tok path line n
  for tok in $(printf '%s\n' "$1" | grep -oE "$EVRE" 2>/dev/null); do
    path=${tok%:*}; line=${tok##*:}
    path=${path#./}; path=${path#"$cwd"/}
    [ -f "$cwd/$path" ] || continue
    n=$(grep -c '' "$cwd/$path" 2>/dev/null || echo 0)
    [ "$line" -ge 1 ] && [ "$line" -le "$n" ] && return 0
  done
  return 1
}

verdict=$(grep -oE 'VERDICT:[[:space:]]*[*_`]*[[:space:]]*(PASS|FAIL|SKIP|BLOCKED)' "$report" | tail -1 | grep -oE 'PASS|FAIL|SKIP|BLOCKED')
[ "$verdict" = SKIP ] && exit 0

# 1. findings carry real evidence
nblock=0
while IFS= read -r l; do
  [ -n "$l" ] || continue
  evidence "$l" || bad "finding without evidence: no existing path:line in \"$(printf '%s' "$l" | cut -c1-90)\""
  case $l in *'[P0]'*|*'[P1]'*) nblock=$((nblock+1)) ;; esac
done <<EOF
$(grep -E '^[[:space:]]*[-*][[:space:]]*[*_`]*\[P[0-3]\]' "$report")
EOF

# 3. verdict and findings agree
if [ "$verdict" = PASS ] && [ "$nblock" -gt 0 ]; then bad "VERDICT: PASS but $nblock P0/P1 finding(s) are listed"; fi
if [ "$verdict" = FAIL ] && [ "$nblock" -eq 0 ]; then bad "VERDICT: FAIL but no P0/P1 finding is listed"; fi

# 2. every numbered dispatcher note answered
if [ -n "$brief" ] && [ -f "$brief" ]; then
  notes=$(awk '
    /Dispatcher notes/ {on=1; next}
    on && (/^Report:/ || /^===/) {on=0}
    on && /^[0-9]+\. / {sub(/\..*/, ""); print}
  ' "$brief")
  for n in $notes; do
    ans=$(grep -iE "^[[:space:]]*[-*]?[[:space:]]*[*_\`]*NOTE[[:space:]]+$n[*_\`]*[[:space:]]*[:.-]" "$report" | head -1)
    if [ -z "$ans" ]; then bad "dispatcher note $n has no 'NOTE $n: DEFECT|NOT A DEFECT|UNCLEAR - <path:line> - <reason>' line"; continue; fi
    if ! printf '%s\n' "$ans" | grep -qiE 'NOT A DEFECT|DEFECT|UNCLEAR'; then bad "NOTE $n has no DEFECT / NOT A DEFECT / UNCLEAR answer"; continue; fi
    if ! printf '%s\n' "$ans" | grep -qi 'UNCLEAR' && ! evidence "$ans"; then bad "NOTE $n answer has no existing path:line evidence"; fi
  done
fi

# 4. READ line, checked against the stream
readline=$(grep -iE '^[[:space:]]*[-*]?[[:space:]]*[*_`]*READ[*_`]*[[:space:]]*:' "$report" | head -1)
if [ -z "$readline" ]; then
  bad "no 'READ: file, file, ...' line listing the files it opened"
else
  list=$(printf '%s\n' "$readline" | sed -E 's/^[^:]*://' | tr ',;' '\n\n' | sed -E 's/^[[:space:]`*"]+//;s/[[:space:]`*"]+$//;s/:[0-9]+(-[0-9]+)?$//' | grep -v '^$')
  seen=0; opened=""
  if [ -n "$stream" ] && [ -f "$stream" ] && command -v jq >/dev/null 2>&1; then
    opened=$(jq -r 'select(.type=="assistant")|.message.content[]?|select(.type=="tool_use")|.input|tostring' "$stream" 2>/dev/null)
  fi
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    f=${f#./}; f=${f#"$cwd"/}
    [ -f "$cwd/$f" ] || { bad "READ lists '$f', which does not exist in the checkout"; continue; }
    if [ -n "$opened" ]; then
      if printf '%s\n' "$opened" | grep -qF -- "$f"; then seen=$((seen+1)); else bad "READ lists '$f' but no tool call in the stream touched it"; fi
    else
      seen=$((seen+1))
    fi
  done <<EOF
$list
EOF
  [ "$seen" -ge "$minread" ] || bad "only $seen verified file(s) in READ, at least $minread are required"
fi

[ "$problems" -eq 0 ]
