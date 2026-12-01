#!/usr/bin/env bash
# opsx-coverage.sh — coverage of the lines a change added or modified (diff
# coverage), from the project's own coverage report. Used by ops-reviewer.
#
# Usage:
#   opsx-coverage.sh [--base <ref>] [--root <dir>] [--json]
#   opsx-coverage.sh --help
#
#   --base <ref>   compare HEAD with the merge base of <ref> (default: main,
#                  else master)
#   --root <dir>   the repository (default: the git checkout of the current
#                  directory)
#   --json         print one JSON object instead of the text lines
#
# .opsx/coverage.yaml — flat `key: value` lines, # comments:
#   command: <shell command>   writes the report (run once per call)
#   report: <path>             the report, relative to the root
#   format: lcov|cobertura|go  lcov (SF:/DA:), Cobertura XML, Go cover profile
#   min: <0-100>               minimum percentage, default 80
#   exclude: <glob>            changed files to ignore; may repeat
# Unknown keys are warned about. A missing command/report/format or an
# invalid min exits 2 with the key named.
#
# The command runs through `opsx dev` when .opsx/dev.yaml exists, else with
# `sh -c` in the root. Changed lines come from `git diff -U0 <base>...HEAD`
# (added and modified lines, excluded files dropped). Only changed lines the
# report lists as executable count. Report paths are made relative to the
# root (absolute paths, Cobertura <source> dirs, the Go module prefix).
#
# Output:
#   coverage: <covered>/<executable> changed lines (<pct>%), min <min>
#   uncovered <file>:<a>-<b>        one line per range of uncovered lines
#
# Exit codes: 0 at or above min; 1 below min; 2 usage or config error;
# 77 not measurable (no .opsx/coverage.yaml, the command failed, no report,
# the report has no file of the change, no changed line is executable).

set -euo pipefail
export LC_ALL=C

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

usage() { awk 'NR>1 && /^#/ { sub(/^# ?/,""); print; next } NR>1 { exit }' "${BASH_SOURCE[0]}"; }
die() { printf 'opsx-coverage: %s\n' "$*" >&2; exit 2; }

BASE=""
ROOT=""
JSON=0
while [ $# -gt 0 ]; do
  case "$1" in
    --base)   [ $# -ge 2 ] || die "--base needs a ref"; BASE=$2; shift 2 ;;
    --base=*) BASE=${1#--base=}; shift ;;
    --root)   [ $# -ge 2 ] || die "--root needs a directory"; ROOT=$2; shift 2 ;;
    --root=*) ROOT=${1#--root=}; shift ;;
    --json)   JSON=1; shift ;;
    -h|--help|help) usage; exit 0 ;;
    *) die "unknown argument '$1' (try --help)" ;;
  esac
done

if [ -n "$ROOT" ]; then
  cd -- "$ROOT" 2>/dev/null || die "cannot cd to $ROOT"
fi
ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git repository"
cd -- "$ROOT"

json_str() {
  local s=$1
  s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\t'/\\t}; s=${s//$'\n'/\\n}; s=${s//$'\r'/\\r}
  printf '"%s"' "$s"
}

# not_measurable <reason>: exit 77 with a one-line reason.
not_measurable() {
  if [ "$JSON" -eq 1 ]; then
    printf '{"status":"not-measurable","reason":%s}\n' "$(json_str "$1")"
  else
    printf 'coverage: not measured: %s\n' "$1"
  fi
  exit 77
}

# ---------- config ----------
CFG=.opsx/coverage.yaml
[ -f "$CFG" ] || not_measurable "coverage is not configured (no $CFG)"

C_COMMAND="" C_REPORT="" C_FORMAT="" C_MIN=""
EXCLUDES=()
while IFS= read -r line || [ -n "$line" ]; do
  line=${line%$'\r'}
  trimmed=${line#"${line%%[![:space:]]*}"}
  case "$trimmed" in ''|'#'*) continue ;; esac
  case "$trimmed" in
    *:*) ;;
    *) printf 'opsx-coverage: warning: ignoring line without "key:" in %s: %s\n' "$CFG" "$trimmed" >&2; continue ;;
  esac
  key=${trimmed%%:*}; key=${key%"${key##*[![:space:]]}"}
  val=${trimmed#*:}
  val=${val#"${val%%[![:space:]]*}"}; val=${val%"${val##*[![:space:]]}"}
  if [ "${#val}" -ge 2 ]; then
    inner=${val:1:${#val}-2}
    case "$val" in
      \"*\") [[ "$inner" == *\"* ]] || val=$inner ;;
      \'*\') [[ "$inner" == *\'* ]] || val=$inner ;;
    esac
  fi
  case "$key" in
    command) C_COMMAND=$val ;;
    report)  C_REPORT=$val ;;
    format)  C_FORMAT=$val ;;
    min)     C_MIN=$val ;;
    exclude) [ -n "$val" ] && EXCLUDES+=("$val") ;;
    *) printf 'opsx-coverage: warning: unknown key %s in %s\n' "'$key'" "$CFG" >&2 ;;
  esac
done < "$CFG"

[ -n "$C_COMMAND" ] || die "$CFG: missing key command"
[ -n "$C_REPORT" ]  || die "$CFG: missing key report"
[ -n "$C_FORMAT" ]  || die "$CFG: missing key format"
case "$C_FORMAT" in
  lcov|cobertura|go) ;;
  *) die "$CFG: invalid format '$C_FORMAT' (lcov, cobertura or go)" ;;
esac
MIN=${C_MIN:-80}
if ! [[ "$MIN" =~ ^[0-9]{1,3}$ ]] || [ "$((10#$MIN))" -gt 100 ]; then
  die "$CFG: invalid min '$MIN' (a whole number from 0 to 100)"
fi
MIN=$((10#$MIN))

# ---------- changed lines ----------
if [ -z "$BASE" ]; then
  if git rev-parse --verify -q "main^{commit}" >/dev/null; then BASE=main
  elif git rev-parse --verify -q "master^{commit}" >/dev/null; then BASE=master
  else die "no main or master branch; pass --base <ref>"
  fi
fi
git rev-parse --verify -q "$BASE^{commit}" >/dev/null || die "unknown base ref '$BASE'"
git merge-base "$BASE" HEAD >/dev/null 2>&1 || die "no merge base between $BASE and HEAD"

SCRATCH=$(mktemp -d "${TMPDIR:-/tmp}/opsx-coverage.XXXXXX")
trap 'rm -rf "$SCRATCH"' EXIT

# One "<file>\t<line>" per added or modified line, from the -U0 hunks.
# Renames are detected (-M), so a moved file counts only its edited lines.
# "+++ " is a header only between "diff --git" and the file's first "@@";
# git ends a name that contains a space with a tab there.
git -c core.quotepath=off diff -U0 -M --no-color --no-ext-diff \
    --src-prefix=a/ --dst-prefix=b/ "$BASE...HEAD" -- \
  | awk '
      /^diff --git / { hdr = 1; f = ""; next }
      hdr && /^\+\+\+ / {
        f = substr($0, 5); sub(/\t$/, "", f)
        if (f == "/dev/null") f = ""
        else sub(/^b\//, "", f)
        next
      }
      /^@@ / {
        hdr = 0
        if (f == "") next
        h = $3; sub(/^\+/, "", h)
        n = split(h, p, ",")
        start = p[1] + 0; cnt = (n > 1) ? p[2] + 0 : 1
        for (i = 0; i < cnt; i++) print f "\t" (start + i)
      }' > "$SCRATCH/changed.all"

# Drop excluded files (one pattern test per changed file, not per line).
: > "$SCRATCH/keep"
if [ -s "$SCRATCH/changed.all" ]; then
  while IFS= read -r f; do
    skip=0
    for g in ${EXCLUDES[@]+"${EXCLUDES[@]}"}; do
      # shellcheck disable=SC2053
      [[ "$f" == $g ]] && { skip=1; break; }
    done
    [ "$skip" -eq 1 ] || printf '%s\n' "$f" >> "$SCRATCH/keep"
  done < <(cut -f1 "$SCRATCH/changed.all" | sort -u)
fi
awk -F'\t' 'NR == FNR { keep[$0] = 1; next } ($1 in keep)' "$SCRATCH/keep" "$SCRATCH/changed.all" > "$SCRATCH/changed"
[ -s "$SCRATCH/changed" ] || not_measurable "no changed line counts (no added or modified lines against $BASE outside the exclude globs)"

# ---------- run the command ----------
rc=0
if [ -f .opsx/dev.yaml ]; then
  if command -v opsx >/dev/null 2>&1; then
    opsx dev sh -c "$C_COMMAND" > "$SCRATCH/cmd.log" 2>&1 </dev/null || rc=$?
  elif [ -f "$HERE/opsx-dev.sh" ]; then
    bash "$HERE/opsx-dev.sh" sh -c "$C_COMMAND" > "$SCRATCH/cmd.log" 2>&1 </dev/null || rc=$?
  else
    not_measurable ".opsx/dev.yaml exists but neither opsx nor opsx-dev.sh was found to run the command"
  fi
else
  sh -c "$C_COMMAND" > "$SCRATCH/cmd.log" 2>&1 </dev/null || rc=$?
fi
if [ "$rc" -ne 0 ]; then
  tail -n 20 "$SCRATCH/cmd.log" >&2 || true
  not_measurable "the coverage command failed (exit $rc): $C_COMMAND"
fi

REPORT=$C_REPORT
case "$REPORT" in /*) ;; *) REPORT=$ROOT/$REPORT ;; esac
[ -f "$REPORT" ] || not_measurable "the command ran but wrote no report at $C_REPORT"

# ---------- parse the report into "<path>\t<line>\t<hits>" ----------
case "$C_FORMAT" in
  lcov)
    awk '
      /^SF:/ { f = substr($0, 4); sub(/\r$/, "", f); next }
      /^DA:/ && f != "" {
        s = substr($0, 4); sub(/\r$/, "", s)
        split(s, p, ",")
        print f "\t" (p[1] + 0) "\t" (p[2] + 0)
      }
      /^end_of_record/ { f = "" }' "$REPORT" > "$SCRATCH/raw"
    ;;
  go)
    awk '
      NR == 1 && /^mode:/ { next }
      NF >= 3 {
        c = $NF + 0
        loc = $1
        k = match(loc, /:[0-9]+\.[0-9]+,[0-9]+\.[0-9]+$/)
        if (!k) next
        f = substr(loc, 1, k - 1); r = substr(loc, k + 1)
        split(r, se, ","); split(se[1], a, "."); split(se[2], b, ".")
        for (l = a[1] + 0; l <= b[1] + 0; l++) print f "\t" l "\t" c
      }' "$REPORT" > "$SCRATCH/raw"
    ;;
  cobertura)
    command -v python3 >/dev/null 2>&1 || not_measurable "python3 is needed to read a Cobertura report"
    if ! python3 -I - "$REPORT" > "$SCRATCH/raw" 2> "$SCRATCH/py.err" <<'PY'
import sys
import xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
sources = [s.text.strip() for s in root.iter("source") if s.text and s.text.strip()]
out = sys.stdout
for cls in root.iter("class"):
    fn = cls.get("filename")
    if not fn:
        continue
    fn = fn.replace("\t", " ").replace("\n", " ")
    names = [fn] + [s.rstrip("/") + "/" + fn for s in sources if not fn.startswith("/")]
    lines = cls.find("lines")
    if lines is None:
        continue
    for ln in lines.iter("line"):
        try:
            num = int(ln.get("number"))
            hits = int(float(ln.get("hits", "0")))
        except (TypeError, ValueError):
            continue
        for n in names:
            out.write("%s\t%d\t%d\n" % (n, num, hits))
PY
    then
      not_measurable "cannot parse the Cobertura report $C_REPORT: $(tail -n 1 "$SCRATCH/py.err")"
    fi
    ;;
esac

# Paths relative to the root: strip ./, the root (also its physical path) and
# the Go module prefix; then join with the changed lines in one pass.
PHYS=$(pwd -P)
GOMOD=""
[ -f go.mod ] && GOMOD=$(awk '$1 == "module" { print $2; exit }' go.mod)

awk -F'\t' -v root="$ROOT" -v phys="$PHYS" -v gomod="$GOMOD" -v unc="$SCRATCH/uncovered" '
  function rel(p) {
    sub(/^\.\//, "", p)
    if (index(p, root "/") == 1) return substr(p, length(root) + 2)
    if (index(p, phys "/") == 1) return substr(p, length(phys) + 2)
    return p
  }
  FNR == NR { changed[$1 "\t" $2] = 1; cfile[$1] = 1; next }
  {
    f = rel($1)
    if (!(f in cfile) && gomod != "" && index(f, gomod "/") == 1) f = substr(f, length(gomod) + 2)
    if (!(f in cfile)) next
    seen = 1
    k = f "\t" $2
    if (!(k in changed)) next
    h = $3 + 0
    if (!(k in hits) || h > hits[k]) hits[k] = h
  }
  END {
    printf "" > unc
    if (!seen) { print "NOFILE"; exit }
    exe = 0; cov = 0
    for (k in hits) { exe++; if (hits[k] > 0) cov++; else print k > unc }
    if (exe == 0) { print "NOEXEC"; exit }
    print cov "\t" exe
  }' "$SCRATCH/changed" "$SCRATCH/raw" > "$SCRATCH/totals"

totals=$(cat "$SCRATCH/totals")
case "$totals" in
  NOFILE) not_measurable "the report $C_REPORT has no file of the change" ;;
  NOEXEC) not_measurable "no changed line is executable in the report" ;;
esac
COVERED=${totals%%$'\t'*}
EXECUTABLE=${totals##*$'\t'}
PCT=$((COVERED * 100 / EXECUTABLE))

# Uncovered changed lines, sorted, merged into ranges of consecutive lines.
sort -t "$(printf '\t')" -k1,1 -k2,2n "$SCRATCH/uncovered" \
  | awk -F'\t' '
      { l = $2 + 0
        if (n && f == $1 && e == l - 1) { e = l; next }
        if (n) print f "\t" s "\t" e
        n = 1; f = $1; s = l; e = l }
      END { if (n) print f "\t" s "\t" e }' > "$SCRATCH/ranges"

if [ "$JSON" -eq 1 ]; then
  status=fail; [ $((COVERED * 100)) -ge $((MIN * EXECUTABLE)) ] && status=pass
  printf '{"status":"%s","covered":%d,"executable":%d,"percent":%d,"min":%d,"base":%s,"uncovered":[' \
    "$status" "$COVERED" "$EXECUTABLE" "$PCT" "$MIN" "$(json_str "$BASE")"
  awk -F'\t' '
    function jstr(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return "\"" s "\"" }
    { printf "%s{\"file\":%s,\"start\":%d,\"end\":%d}", (NR > 1 ? "," : ""), jstr($1), $2, $3 }' "$SCRATCH/ranges"
  printf ']}\n'
else
  printf 'coverage: %d/%d changed lines (%d%%), min %d\n' "$COVERED" "$EXECUTABLE" "$PCT" "$MIN"
  awk -F'\t' '{ printf "uncovered %s:%d-%d\n", $1, $2, $3 }' "$SCRATCH/ranges"
fi
[ $((COVERED * 100)) -ge $((MIN * EXECUTABLE)) ] && exit 0
exit 1
