#!/usr/bin/env bash
# plan.sh — deterministic parts of /opsx-plan.
#
#   plan.sh new <name> --source <source> [--kind plan|spike] [--budget N] [--rounds N] [--max-spikes N] [--repo <dir>]
#   plan.sh name <name> --source <source> [--repo <dir>]
#   plan.sh window <plan> [--open [--cli c] [--model m] [--parent-model m] [--brief-only]] [--repo <dir>]   (brief on stdin)
#   plan.sh note <plan> <key> (text on stdin) | evidence <plan> <run>:<qid> <path> <line> <excerpt> | page <plan>
#   plan.sh open|status|budget|conformance|ready <plan> [--repo <dir>] | list [--kind plan|spike] [--repo <dir>]
#   plan.sh link <plan> <run-id> | charge <plan> <n> | fits <plan> <n> [--repo <dir>]
#   plan.sh estimate settle|challenge --questions N [--rounds R]
#   plan.sh uncovered <plan> <item> <reason> | scope <plan> <item> in|out <reason>
#   plan.sh answer <plan> <item> | accept <plan> <crit> | criterion add <plan> <crit> <source>   (text on stdin)
#   plan.sh cover <plan> <crit> <item> covered|partial | attack <plan> <crit> weakened|invalidated
#   plan.sh continue <plan> [--budget N] [--repo <dir>]
#   plan.sh spike probe [--network] | spike new|exec|done|abort <plan> <id> ...   (see below)
#
# Plans live in the repository's git-ignored .opsx/plans/: the plan file
# .opsx/plans/<name>.md (written by the skill, skeleton by `new`) and the state
# directory .opsx/plans/<name>/ (meta, runs, charges, uncovered.tsv,
# criteria.tsv, cover.tsv, attacks.tsv, scope.tsv, accepted, answers/, spikes/).
# Names: [A-Za-z0-9-], 1-30 characters. Item, criterion and spike ids:
# [A-Za-z0-9-], 1-20 characters. --repo <dir> (default: the git top level of the
# current directory, as for questions.sh) goes after the subcommand's
# arguments; from inside a spike worktree the main checkout is used.
#
# new         creates the plan (meta: kind, source, budget, rounds, max_spikes),
#             writes the skeleton plan file with its nine headings, adds
#             .opsx/plans/ to .gitignore once and prints the name. A name another
#             source owns gets -2, -3, ...; the same name with the same source is
#             refused (use /opsx-plan <name> --continue). Defaults: budget 40,
#             rounds 2, max-spikes 3. Exit 2 for an unsafe name.
#             --kind spike (made by /opsx-spike): a spike-only plan with budget 1,
#             rounds 0 and max-spikes 1 (another --budget, --rounds or
#             --max-spikes value exits 2) and a skeleton with ## Question,
#             ## Spike plan and ## Result. Its only spike is s1. conformance,
#             ready, continue, page and window exit 2 on it. A plan without a
#             kind line in its meta is kind=plan.
# name        prints the name `new` would give followed by `new`, or by `exists`
#             when a plan of that source already holds it. Writes nothing.
# window      the plan's own tmux window (the only command that runs tmux). It
#             looks up a live window tagged @opsx_plan=<plan> and
#             @opsx_plan_repo=<checkout> (never by name), selects it and prints
#             `window <id> plan <plan> reused` (`here` when called from inside
#             it). With none: exit 1, or with --open read the brief on stdin, run
#             fork.sh open --window --write --cwd <checkout> (a native fork of the
#             conversation where the CLI can, else the brief), name the window
#             plan-<plan>, tag it and print `window <id> plan <plan> opened`.
#             Exit 3, naming --here, without tmux (no $TMUX, also not in the
#             process chain, or no tmux binary). fork.sh is $OPSX_FORK_SH, else
#             ../fork/fork.sh, else fork.sh on PATH.
# note        saves prose for the plan page (stdin, sanitized like answer) as
#             notes/<key>.md. Keys: summary, scope-in, scope-out, risks, G1,
#             C<n>, <run>:<qid>, spike:<id>; exit 2 for any other.
# evidence    records cited evidence for a question or decision of a linked run
#             in evidence.tsv, only when questions.sh cite accepts it (exit 1
#             otherwise).
# page        renders the plan page with plan-page.py from the plan's files and
#             publishes it: the plan's folder in
#             ${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/plans/<project>/ is
#             rebuilt in a temp dir and swapped in (no stale file survives), the
#             index of plans is rebuilt from every folder's .meta, and
#             expose.sh up --dir <that dir> --name plans --project <project>
#             --hide '*.sha256' --csp <policy> publishes it (the page uses
#             /explain's design, read from ../explain/SKILL.md's template block,
#             and explain's CSP without the Mermaid file) (expose.sh is
#             $OPSX_EXPOSE_SH when set, else ../expose/expose.sh, else on PATH).
#             The last line is the page URL <base>/<plan>/, or, when expose is
#             missing, not configured or fails, `# local only` and the page's
#             file path. No other command renders or publishes.
# open        prints the plan file path; exit 1 when the plan does not exist.
# status      prints the plan: name, kind=plan|spike, source, file, budget line,
#             linked runs, spikes, criteria, not-covered items, out-of-scope
#             items, ready.
# list        prints one line per plan of the checkout, newest first:
#             <name> <kind> <created> <source>; a spike plan's line adds
#             state=<open|done|aborted|none> verdict=<v|->. --kind keeps one kind.
#             Reads only each plan's meta and spike.meta; a plan that fails the
#             safety checks (a symlink, a missing meta) is skipped.
# link        links a questions.sh run (.opsx/questions/<run-id>/ must exist).
# charge      records <n> subagents spent outside a linked run (the plan's own
#             coverage check).
# budget      prints budget=<b> used=<u> left=<l>. used = every subagents= of each
#             linked run's `questions.sh status` (questions and coverage line)
#             + the charges + one per spike created (each starts a subagent,
#             also when it is aborted before any exec).
# estimate    worst case: settle 3*N*R (R defaults to 3), challenge 2*N.
# fits        exit 0 when <n> <= left, 1 otherwise.
# uncovered   records an item as not covered, with the reason.
# continue    adds N (default 40) to the budget, prints the not-covered items
#             (<item>\t<reason>) and clears them, keeping a copy in
#             uncovered.last (so a session that dies mid-continue loses
#             nothing); exit 1 for a missing plan.
# answer      saves the user's answer (stdin, at most 1 MiB, control characters
#             stripped) as answers/<item>.md and prints its repo-relative path,
#             citable with questions.sh cite --.
# criterion add  stores G1 (the goal) or C<n> (an acceptance criterion); text on
#             stdin. Exit 2 for any other id.
# cover       records that <item> satisfies <crit> (covered or partial).
# attack      records a validated attack on <crit>: weakened caps the cover
#             records made before it at partial, invalidated discards them. A
#             cover record added after the attack (new research) counts in full.
# conformance prints one line per criterion:
#             <crit> covered|partial|missing items=<ids|-> <text>
#             with ` [out of scope: <reason>]` appended when it is scoped out.
# scope       marks an item or a C criterion in or out of scope (the last
#             record wins); out items are listed by status (out-of-scope) and
#             do not feed the proposal. G1 cannot be scoped out.
# accept      the user accepts <crit> as it is; the reason (stdin) is saved as
#             answers/<crit>.accept.md (apart from answer's answers/<item>.md)
#             and its repo-relative path printed.
# ready       exit 0 when G1 exists and is not invalidated (unless accepted),
#             and every C criterion is covered, accepted or scoped out; else
#             exit 1 and print `blocking <crit> <state> <text>` per criterion.
#
# spike new <plan> <id> [--network] [--timeout S]
#             creates a detached worktree of HEAD (no branch) at
#             ${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/spikes/<project>-<plan>-<id>/
#             and prints its path. Timeout default 120 s, at most 600. Refused
#             when the plan already has max-spikes spikes.
# spike probe [--network]
#             prints the lines an exec on this host would be logged with
#             (network, filesystem, sockets, processes, isolation:
#             full|partial), so the approval can show them. Needs no plan.
# spike exec <plan> <id> -- <command...>
#             runs the argv without a shell, in the worktree, under the timeout,
#             stdin from /dev/null, with a scrubbed environment (PATH, scratch
#             HOME/TMPDIR, LANG, TERM, OPSX_SPIKE_EXEC=1) and no controlling
#             terminal. Each layer where the host allows it (else logged
#             "not enforced"): network off without --network (unshare --user
#             --net; network: off), every process killed at the end or the
#             timeout (--pid --fork --kill-child), the filesystem read-only
#             except the worktree and the scratch dir (git is read-only:
#             no ref, reflog, object or worktree git dir is writable), and
#             of /dev only null, zero, full,
#             random and urandom (Landlock; below Landlock ABI 3, which does
#             not check truncation, "filesystem: partial"), sockets of
#             AF_INET/AF_INET6 only (no Unix or vsock socket; "sockets: inet
#             only") and no xattr changes (seccomp); the
#             last two through spike-sandbox.py next to this script. The
#             command can re-open its output (/dev/stdout, /dev/stderr); each
#             file it writes is capped at 1 GiB. The exact modes of the spike's
#             state files, of the directories from the checkout down to the
#             spike, of <checkout>/.git, of the directories above the checkout
#             and of the spikes root and its parents are recorded before it and
#             restored after it; that, and a scratch dir that could not be
#             removed, is flagged in exec.log, execs.tsv and result.md. An
#             exec that cannot be logged fails loudly (exit 2). The timeout
#             and network value in spike.meta are checked again. Appends the
#             command, what was enforced (isolation: full|partial), the output
#             (capped at 64 KiB) and the exit code to spikes/<id>/exec.log and
#             execs.tsv; exits with the command's code, 124 on timeout. plan.sh
#             itself refuses every command inside an exec.
# spike done <plan> <id> --verdict confirmed|refuted|inconclusive
#             copies every added or changed file of the worktree, git-ignored
#             ones included (no symlinks, at most 1 MiB each and 2000 files or
#             20 MiB in all; git there runs confined like an exec; a file left out
#             is listed under "Not copied") to .opsx/plans/<plan>/spikes/<id>/, writes
#             result.md (verdict, network, each exec and its exit code, the
#             files, and any ref created, changed or deleted in the repository
#             or commit made in the worktree since spike new, which is also
#             warned about on stderr) and removes the worktree (by path, then
#             git worktree prune). It does not undo those repository changes.
# spike abort <plan> <id>
#             removes the worktree without copying anything. A worktree that
#             is already gone, lost its .git file or has a changed one is
#             removed by path and pruned, so the spike can still be closed.
#
# Exit status: 0 ok, 1 check failed (fits, ready, open, continue on a missing
# plan, window with no window and no --open, evidence that does not cite),
# 2 usage or input error, 3 window outside tmux (use --here).

# A && B || die is the intended guard idiom here.
# shellcheck disable=SC2015
set -euo pipefail

die() { printf 'plan: %s\n' "$*" >&2; exit 2; }
fail() { printf 'plan: %s\n' "$*" >&2; exit 1; }
usage() { sed -n '3,16p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }
help() { awk 'NR>1 && /^#/ { sub(/^# ?/,""); print; next } NR>1 { exit }' "$0"; exit 0; }

NAME_RE='^[A-Za-z0-9-]{1,30}$'
ITEM_RE='^[A-Za-z0-9-]{1,20}$'
CRIT_RE='^(G1|C[1-9][0-9]{0,3})$'
RUN_RE='^[0-9]{8}-[0-9]{6}-[a-z0-9]{4}$'
TEXT_MAX=1048576
EXEC_OUT_MAX=65536
# RLIMIT_FSIZE of an exec (KiB): no file it writes, its output included, grows
# past 1 GiB (the writer gets SIGXFSZ).
EXEC_FILE_MAX_KB=1048576
COPY_MAX=1048576
COPY_TOTAL_MAX=20971520
COPY_COUNT_MAX=2000
# OPSX_SPIKE_COPY_COUNT_MAX may only lower the file cap (tests use it).
if [[ ${OPSX_SPIKE_COPY_COUNT_MAX:-} =~ ^[0-9]{1,4}$ ]] && [ "$OPSX_SPIKE_COPY_COUNT_MAX" -lt "$COPY_COUNT_MAX" ]; then
  COPY_COUNT_MAX=$OPSX_SPIKE_COPY_COUNT_MAX
fi
SPIKE_SECTIONS=("Question" "Spike plan" "Result")
SECTIONS=("Goal and scope" "Decisions" "Answers" "Spikes" "Conformance" "Found out of scope" "User answers" "Not covered" "Risks and notes for the proposal")
TMPF=""
SCRATCH=""
# scratch_unlock <dir>: u+rwx on every directory in it (not on files: a hard
# link would carry the change elsewhere), so rm -rf can remove what a command
# made unwritable. find runs chmod on a directory before reading it.
scratch_unlock() { if [ -d "$1" ] && [ ! -L "$1" ]; then find "$1" -type d ! -perm -700 -exec chmod u+rwx {} \; 2>/dev/null || true; fi; return 0; }
# on_exit: the cleanup, which cannot change the exit code.
on_exit() {
  local rc=$?
  rm -f "$TMPF" "$TMPF.s" "$TMPF.o" 2>/dev/null || true
  if [ -n "$SCRATCH" ]; then scratch_unlock "$SCRATCH"; rm -rf -- "$SCRATCH" 2>/dev/null || true; fi
  exit "$rc"
}
trap on_exit EXIT

HERE=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
QS=${OPSX_QUESTIONS_SH:-$HERE/../opsx-questions/questions.sh}

is_uint() { [[ $1 =~ ^[0-9]+$ ]] && [ "${#1}" -le 9 ]; }

# strip_ctrl: as questions.sh: C0 (except newline), DEL and UTF-8 C1 removed.
strip_ctrl() {
  LC_ALL=C tr -d '\000-\011\013-\037\177' \
    | LC_ALL=C sed -e ':a' -e $'s/\xc2[\x80-\x9f]//g' -e 'ta'
}
# One-line field: tabs and newlines become spaces, control characters go.
one_line() { printf '%s' "$1" | tr '\t\r\n' '   ' | strip_ctrl; }

# file_mode <path>: its permission bits in octal (GNU or BSD stat), or empty.
file_mode() { stat -c %a -- "$1" 2>/dev/null || stat -f %Lp -- "$1" 2>/dev/null || true; }

canon() {
  if realpath -m / >/dev/null 2>&1; then
    realpath -m -- "$1"
  else
    python3 -I -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$1"
  fi
}

# main_checkout <dir>: the main checkout of the repository that holds <dir>
# (the parent of git's common directory); empty for a bare layout.
main_checkout() {
  local common
  common=$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 0
  case $common in */.git) (cd -- "${common%/.git}" 2>/dev/null && pwd -P) || true ;; esac
}

# repo_root <dir>: the git top level of <dir> (or the cwd), like questions.sh,
# so plans, linked runs and cited answers share one .opsx/. Inside a spike
# worktree (under the spikes state directory) it is the main checkout instead.
#
# Git is not run inside a spike worktree to find it: the worktree, its .git file
# and its git admin directory are writable by an exec. spike new records the
# checkout in <spikes root>/<worktree name>.repo, which an exec cannot write.
repo_root() {
  local d=${1:-.} top sroot rel reg
  [ -d "$d" ] || die "$d is not a directory."
  sroot=$(canon "$(spikes_root)")
  case "$(cd -P -- "$d" && pwd)" in
    "$sroot"/?*)
      rel=$(cd -P -- "$d" && pwd); rel=${rel#"$sroot"/}
      reg=$sroot/${rel%%/*}.repo
      if [ -f "$reg" ] && [ ! -L "$reg" ]; then
        top=$(head -n 1 -- "$reg")
        [ -d "$top" ] || die "the checkout of spike worktree ${rel%%/*} ($top) is gone; pass --repo <dir>."
        printf '%s' "$top"; return 0
      fi
      die "$d is in a spike worktree without a checkout record ($reg, written by spike new; a worktree made before plan.sh kept it, or the record was removed); pass --repo <dir>."
      ;;
  esac
  top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) \
    || die "$d is not in a git repository; pass --repo <dir>."
  top=$(cd -- "$top" && pwd -P)
  printf '%s' "$top"
}

safe_dir() {
  if [ -L "$1" ]; then die "$1 is a symlink; refusing to use it."; fi
  if [ -e "$1" ] && [ ! -d "$1" ]; then die "$1 is not a directory."; fi
}

ensure_gitignore() {
  local gi=$1/.gitignore
  if [ -L "$gi" ]; then die "$gi is a symlink; refusing to edit it."; fi
  if [ -f "$gi" ] && grep -qxE '[[:space:]]*/?\.opsx(/plans)?/?[[:space:]]*' "$gi"; then
    return 0
  fi
  if [ -s "$gi" ] && [ -n "$(tail -c1 "$gi")" ]; then printf '\n' >> "$gi"; fi
  printf '.opsx/plans/\n' >> "$gi"
}

meta_get() { K=$2 awk -F= '$1 == ENVIRON["K"] { sub(/^[^=]*=/, ""); print; exit }' "$1/meta"; }
meta_set() {
  local f=$1/meta k=$2 v=$3
  # Values reach awk through ENVIRON: -v would decode backslash escapes.
  K=$k V=$v awk -F= 'BEGIN{d=0; k=ENVIRON["K"]; v=ENVIRON["V"]} $1 == k { print k "=" v; d=1; next } { print } END { if (!d) print k "=" v }' \
    "$f" > "$f.tmp" && mv "$f.tmp" "$f"
}

# Global option parsing: --repo <dir> anywhere; the rest stays in ARGS.
REPO_OPT=""
ARGS=()
split_args() {
  ARGS=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --repo) [ $# -ge 2 ] || die "--repo needs a directory."; REPO_OPT=$2; shift 2 ;;
      --) ARGS+=("$@"); return 0 ;;
      *) ARGS+=("$1"); shift ;;
    esac
  done
}

ROOT=""
root() { [ -n "$ROOT" ] || ROOT=$(repo_root "${REPO_OPT:-.}"); }

# plan_dir <name>: the existing plan's state directory (exit 1 when missing).
PD=""
plan_dir() {
  local n=$1
  [[ $n =~ $NAME_RE ]] || die "invalid plan name '$n' (use [A-Za-z0-9-], 1-30 characters)."
  root
  safe_dir "$ROOT/.opsx"; safe_dir "$ROOT/.opsx/plans"; safe_dir "$ROOT/.opsx/plans/$n"
  [ -f "$ROOT/.opsx/plans/$n/meta" ] || fail "no plan '$n' in $ROOT/.opsx/plans/."
  PD=$ROOT/.opsx/plans/$n
  plan_no_links "$PD"
  [ ! -L "$ROOT/.opsx/plans/$n.md" ] || die "$ROOT/.opsx/plans/$n.md is a symlink; refusing to use the plan."
}

# plan_no_links <plan dir>: refuse a plan with a symlink anywhere in its
# folder (meta, the .tsv files, notes/, answers/, spikes/ and every file of a
# spike). plan.sh makes none; a planted one could make the page read, or a
# command write, a file outside the plan.
plan_no_links() {
  local l
  l=$(find "$1" -mindepth 1 -type l -print -quit 2>/dev/null) || die "cannot list $1."
  [ -z "$l" ] || die "$l is a symlink; refusing to use the plan (remove the link)."
}

check_item() { [[ $1 =~ $ITEM_RE ]] || die "invalid item id '$1' (use [A-Za-z0-9-], 1-20 characters)."; }
check_crit() { [[ $1 =~ $CRIT_RE ]] || die "invalid criterion id '$1' (use G1 or C1, C2, ...)."; }

# read_stdin_text: stdin (at most 1 MiB), sanitized, into $TMPF; dies when empty.
read_stdin_text() {
  TMPF=$(mktemp 2>/dev/null || mktemp -t opsxplan) || die "could not create a temp file."
  head -c $((TEXT_MAX + 1)) > "$TMPF"
  [ "$(wc -c < "$TMPF")" -le "$TEXT_MAX" ] || die "more than $TEXT_MAX bytes on stdin."
  tr '\t\r' '  ' < "$TMPF" | strip_ctrl > "$TMPF.s" && mv "$TMPF.s" "$TMPF"
  [ -n "$(tr -d ' \n' < "$TMPF")" ] || die "no text on stdin."
}

# ---------------------------------------------------------------------------
# new / open / status / list

skeleton() {
  local name=$1 source=$2 s
  printf '# Plan: %s\n\n' "$name"
  printf 'source: %s\n' "$source"
  printf 'runs: -\n'
  printf 'budget: (run plan.sh budget %s)\n' "$name"
  for s in "${SECTIONS[@]}"; do
    printf '\n## %s\n\n' "$s"
  done
}

# spike_skeleton <name> <source>: the plan file of a spike-only plan.
spike_skeleton() {
  local name=$1 source=$2 s
  printf '# Spike: %s\n\n' "$name"
  printf 'source: %s\n' "$source"
  printf 'kind: spike (made by /opsx-spike)\n'
  for s in "${SPIKE_SECTIONS[@]}"; do
    printf '\n## %s\n\n' "$s"
  done
}

# kind_of <plan dir>: its kind (plan when its meta has no kind line).
kind_of() {
  case "$(meta_get "$1" kind)" in spike) printf 'spike' ;; *) printf 'plan' ;; esac
}
# plan_kind: the kind of the plan in $PD.
plan_kind() { kind_of "$PD"; }

# not_spike <command>: exit 2 when the plan in $PD is a spike-only plan.
not_spike() {
  [ "$(plan_kind)" != spike ] || die "$(basename -- "$PD") is a spike (made by /opsx-spike); this command ($1) is for plans."
}

# free_name <name> <source>: sets FN_NAME to the name `new` gives and FN_STATE
# to `new`, or to `exists` when a plan of that source already holds the name.
# Writes nothing.
FN_NAME=""; FN_STATE=""
free_name() {
  local name=$1 source=$2 base cand n=1 have
  safe_dir "$ROOT/.opsx"; safe_dir "$ROOT/.opsx/plans"
  base=$ROOT/.opsx/plans; cand=$name
  while :; do
    safe_dir "$base/$cand"
    if [ -f "$base/$cand/meta" ]; then
      have=$(meta_get "$base/$cand" source)
      if [ "$have" = "$source" ]; then FN_NAME=$cand; FN_STATE=exists; return 0; fi
    elif [ ! -e "$base/$cand" ] && [ ! -e "$base/$cand.md" ]; then
      FN_NAME=$cand; FN_STATE=new; return 0
    fi
    n=$((n + 1))
    cand=$name-$n
    [[ $cand =~ $NAME_RE ]] || die "no free name for '$name' within 30 characters; pass a shorter name."
  done
}

# name <name> --source <source>: the name `new` would give, and new|exists.
cmd_name() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  local name="" source=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --source) [ $# -ge 2 ] || die "--source needs a value."; source=$2; shift 2 ;;
      -h|--help) help ;;
      -*) die "name: unknown option $1" ;;
      *) [ -z "$name" ] || die "name: one name only."; name=$1; shift ;;
    esac
  done
  [[ $name =~ $NAME_RE ]] || die "invalid plan name '$name' (use [A-Za-z0-9-], 1-30 characters)."
  source=$(one_line "$source")
  [ -n "$source" ] || die "name: --source is required."
  [ "${#source}" -le 300 ] || source=${source:0:300}
  root
  free_name "$name" "$source"
  printf '%s %s\n' "$FN_NAME" "$FN_STATE"
}

cmd_new() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  local name="" source="" budget=40 rounds=2 maxs=3 kind=plan
  local set_b="" set_r="" set_m=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --source) [ $# -ge 2 ] || die "--source needs a value."; source=$2; shift 2 ;;
      --kind) [ $# -ge 2 ] || die "--kind needs plan or spike."; kind=$2; shift 2 ;;
      --budget) [ $# -ge 2 ] || die "--budget needs a number."; budget=$2; set_b=$2; shift 2 ;;
      --rounds) [ $# -ge 2 ] || die "--rounds needs a number."; rounds=$2; set_r=$2; shift 2 ;;
      --max-spikes) [ $# -ge 2 ] || die "--max-spikes needs a number."; maxs=$2; set_m=$2; shift 2 ;;
      -h|--help) help ;;
      -*) die "new: unknown option $1" ;;
      *) [ -z "$name" ] || die "new: one name only."; name=$1; shift ;;
    esac
  done
  case "$kind" in plan|spike) ;; *) die "--kind must be plan or spike." ;; esac
  if [ "$kind" = spike ]; then
    # A spike-only plan has exactly one spike: budget 1, rounds 0, max-spikes 1.
    [ -z "$set_b" ] || [ "$set_b" = 1 ] || die "a spike plan has budget 1 (--budget $set_b refused)."
    [ -z "$set_r" ] || [ "$set_r" = 0 ] || die "a spike plan has rounds 0 (--rounds $set_r refused)."
    [ -z "$set_m" ] || [ "$set_m" = 1 ] || die "a spike plan has max-spikes 1 (--max-spikes $set_m refused)."
    budget=1; rounds=0; maxs=1
  fi
  [[ $name =~ $NAME_RE ]] || die "invalid plan name '$name' (use [A-Za-z0-9-], 1-30 characters)."
  source=$(one_line "$source")
  [ -n "$source" ] || die "new: --source is required (ticket:<KEY>, change:<name>, file:<path>, text:<...>, conversation)."
  [ "${#source}" -le 300 ] || source=${source:0:300}
  is_uint "$budget" && [ "$budget" -ge 1 ] || die "--budget must be a positive number."
  is_uint "$rounds" && [ "$rounds" -le 10 ] || die "--rounds must be 0-10."
  is_uint "$maxs" && [ "$maxs" -le 20 ] || die "--max-spikes must be 0-20."
  root
  local base=$ROOT/.opsx/plans cand
  free_name "$name" "$source"
  cand=$FN_NAME
  if [ "$FN_STATE" = exists ]; then
    if [ "$kind" = spike ]; then
      fail "spike '$cand' already exists for source $source; see its result with plan.sh status $cand, or run /opsx-spike again with --name <new name>."
    fi
    fail "plan '$cand' already exists for source $source; resume it with /opsx-plan $cand --continue."
  fi
  mkdir -p "$base/$cand/answers" "$base/$cand/spikes" || die "cannot create $base/$cand"
  : > "$base/$cand/runs"; : > "$base/$cand/charges"; : > "$base/$cand/uncovered.tsv"
  : > "$base/$cand/criteria.tsv"; : > "$base/$cand/cover.tsv"; : > "$base/$cand/attacks.tsv"
  : > "$base/$cand/scope.tsv"; : > "$base/$cand/accepted"
  if [ "$kind" = spike ]; then
    spike_skeleton "$cand" "$source" > "$base/$cand.md"
  else
    skeleton "$cand" "$source" > "$base/$cand.md"
  fi
  { printf 'kind=%s\nsource=%s\nbudget=%s\nrounds=%s\nmax_spikes=%s\ncreated=%s\n' \
      "$kind" "$source" "$budget" "$rounds" "$maxs" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"; } > "$base/$cand/meta.tmp" \
    && mv "$base/$cand/meta.tmp" "$base/$cand/meta" || die "cannot write $base/$cand/meta"
  ensure_gitignore "$ROOT"
  printf '%s\n' "$cand"
}

cmd_open() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 1 ] || die "usage: plan.sh open <plan>"
  plan_dir "$1"
  printf '%s\n' "$ROOT/.opsx/plans/$1.md"
}

# list [--kind plan|spike]: one line per plan, newest first (ties by name).
# Only meta and spike.meta are read; a plan folder that is a symlink, holds a
# symlink, has an unsafe name or no regular meta is skipped, never followed.
cmd_list() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  local want=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --kind) [ $# -ge 2 ] || die "--kind needs plan or spike."; want=$2; shift 2 ;;
      -h|--help) help ;;
      *) die "usage: plan.sh list [--kind plan|spike]" ;;
    esac
  done
  case "$want" in ''|plan|spike) ;; *) die "--kind must be plan or spike." ;; esac
  root
  local base=$ROOT/.opsx/plans d n kind created source line sm st verdict
  safe_dir "$ROOT/.opsx"; safe_dir "$base"
  [ -d "$base" ] || return 0
  for d in "$base"/*/; do
    d=${d%/}; n=$(basename -- "$d")
    [[ $n =~ $NAME_RE ]] || continue
    [ -d "$d" ] && [ ! -L "$d" ] && [ -f "$d/meta" ] && [ ! -L "$d/meta" ] || continue
    [ -z "$(find "$d" -mindepth 1 -type l -print -quit 2>/dev/null)" ] || continue
    kind=$(kind_of "$d")
    [ -z "$want" ] || [ "$want" = "$kind" ] || continue
    created=$(one_line "$(meta_get "$d" created)"); [ -n "$created" ] || created=-
    source=$(one_line "$(meta_get "$d" source)")
    line="$n $kind $created $source"
    if [ "$kind" = spike ]; then
      sm=$d/spikes/s1/spike.meta; st=none; verdict=-
      if [ -f "$sm" ]; then
        st=$(awk -F= '$1=="state"{print $2; exit}' "$sm"); st=${st:-open}
        case "$st" in open|done|aborted) ;; *) st=open ;; esac
        verdict=$(awk -F= '$1=="verdict"{print $2; exit}' "$sm")
        case "$verdict" in confirmed|refuted|inconclusive) ;; *) verdict=- ;; esac
      fi
      line="$line state=$st verdict=$verdict"
    fi
    printf '%s\t%s\t%s\n' "$created" "$n" "$line"
  done | LC_ALL=C sort -t "$(printf '\t')" -k1,1r -k2,2 | cut -f3-
}

# compute_budget: sets B_BUDGET B_USED B_LEFT for $PD.
B_BUDGET=0; B_USED=0; B_LEFT=0
# BUDGET_LENIENT=1 (page only): a run whose status cannot be read is listed in
# B_BAD and left out of the sum instead of stopping the command.
BUDGET_LENIENT=0; B_BAD=()
compute_budget() {
  local used=0 run out n s d
  B_BUDGET=$(meta_get "$PD" budget); B_BAD=()
  while IFS= read -r run; do
    [ -n "$run" ] || continue
    if [ "$BUDGET_LENIENT" -eq 1 ]; then
      if ! [[ $run =~ $RUN_RE ]] || ! { [ -x "$QS" ] || [ -f "$QS" ]; } || ! run_readable "$run" \
         || ! out=$(bash "$QS" status "$run" --repo "$ROOT" 2>/dev/null); then
        B_BAD+=("$run"); continue
      fi
    else
      [ -x "$QS" ] || [ -f "$QS" ] || die "questions.sh not found ($QS); install /opsx-answer, /opsx-challenge, /opsx-settle."
      out=$(bash "$QS" status "$run" --repo "$ROOT") || die "questions.sh status $run failed."
    fi
    n=$(printf '%s\n' "$out" | awk '{ for (i = 1; i <= NF; i++) if ($i ~ /^subagents=[0-9]+$/) { sub(/^subagents=/, "", $i); t += $i } } END { print t + 0 }')
    used=$((used + n))
  done < "$PD/runs"
  while IFS= read -r s; do
    [ -n "$s" ] && is_uint "$s" && used=$((used + s))
  done < "$PD/charges"
  for d in "$PD"/spikes/*/; do
    [ -d "$d" ] && [ -f "$d/spike.meta" ] || continue
    used=$((used + 1))
  done
  B_USED=$used
  B_LEFT=$((B_BUDGET - used))
  [ "$B_LEFT" -ge 0 ] || B_LEFT=0
}

cmd_budget() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 1 ] || die "usage: plan.sh budget <plan>"
  plan_dir "$1"
  compute_budget
  printf 'budget=%s used=%s left=%s\n' "$B_BUDGET" "$B_USED" "$B_LEFT"
}

# conformance_lines: one line per criterion, in the order they were added.
# Prints <crit>\t<state>\t<invalidated>\t<scope-out reason>\t<items>\t<text>.
# An attack applies only to the cover records made before it: attacks.tsv
# keeps the cover.tsv line count at the time of the attack (a row without it
# applies to every record). A record made after an attack counts in full, so
# new research can restore a criterion. <invalidated> is 1 when an
# invalidated attack is in force (no covered record after it, whatever a later
# weakened attack does to that record); the scope-out
# reason is `out:<reason>` when the last scope record for the criterion is
# `out`, else `-`.
conformance_lines() {
  awk -F'\t' '
    # A row whose id is not G1 or C<n> (a planted or broken file) is dropped.
    FILENAME == ARGV[1] { if ($1 !~ /^(G1|C[1-9][0-9]?[0-9]?[0-9]?)$/) next; if (!($1 in txt)) { n++; ord[n] = $1 }; txt[$1] = $3; next }
    FILENAME == ARGV[2] {
      if (!($1 in txt)) next
      if (!index("," items[$1] ",", "," $2 ",")) items[$1] = items[$1] (items[$1] == "" ? "" : ",") $2
      # the last record for a (crit, item) pair wins
      st[$1 SUBSEP $2] = $3; ln[$1 SUBSEP $2] = FNR
      next
    }
    FILENAME == ARGV[3] {
      cut = ($3 ~ /^[0-9]+$/) ? $3 + 0 : 1e18
      if ($2 == "invalidated") { inv[$1] = 1; if (cut > icut[$1]) icut[$1] = cut }
      else if ($2 == "weakened") { wk[$1] = 1; if (cut > wcut[$1]) wcut[$1] = cut }
      next
    }
    FILENAME == ARGV[4] { if ($1 != "") { so[$1] = ($2 == "out") ? $3 : "" }; next }
    END {
      for (i = 1; i <= n; i++) {
        c = ord[i]; state = "missing"; m = split(items[c], it, ","); after = 0
        for (j = 1; j <= m; j++) {
          k = c SUBSEP it[j]; v = st[k]
          if (inv[c] && ln[k] <= icut[c]) continue
          if (v == "covered") after = 1
          if (wk[c] && ln[k] <= wcut[c] && v == "covered") v = "partial"
          if (v == "covered") state = "covered"
          else if (v == "partial" && state != "covered") state = "partial"
        }
        # read splits on tabs and drops empty fields: "-" means not out.
        r = (c != "G1" && so[c] != "") ? "out:" so[c] : "-"
        printf "%s\t%s\t%s\t%s\t%s\t%s\n", c, state, ((inv[c] && !after) ? 1 : 0), r, (items[c] == "" ? "-" : items[c]), txt[c]
      }
    }
  ' "$PD/criteria.tsv" "$PD/cover.tsv" "$PD/attacks.tsv" "$PD/scope.tsv"
}

is_accepted() { grep -qxF "$1" "$PD/accepted"; }

# run_readable <run>: the run's folder and its meta and questions.tsv are real
# (no symlink) and present.
run_readable() {
  local d=$ROOT/.opsx/questions/$1
  [ ! -L "$ROOT/.opsx/questions" ] && [ -d "$d" ] && [ ! -L "$d" ] \
    && [ -f "$d/meta" ] && [ ! -L "$d/meta" ] && [ -f "$d/questions.tsv" ] && [ ! -L "$d/questions.tsv" ]
}

cmd_status() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 1 ] || die "usage: plan.sh status <plan>"
  plan_dir "$1"
  compute_budget
  local name=$1 run d id st verdict c state inv out items text
  printf 'plan %s\n' "$name"
  printf 'kind=%s\n' "$(plan_kind)"
  printf 'source %s\n' "$(meta_get "$PD" source)"
  printf 'file .opsx/plans/%s.md\n' "$name"
  printf 'budget=%s used=%s left=%s\n' "$B_BUDGET" "$B_USED" "$B_LEFT"
  printf 'rounds=%s max-spikes=%s\n' "$(meta_get "$PD" rounds)" "$(meta_get "$PD" max_spikes)"
  while IFS= read -r run; do [ -n "$run" ] && printf 'run %s\n' "$run"; done < "$PD/runs"
  for d in "$PD"/spikes/*/; do
    [ -d "$d" ] && [ -f "$d/spike.meta" ] || continue
    id=$(basename -- "$d")
    st=$(awk -F= '$1=="state"{print $2}' "$d/spike.meta")
    verdict=$(awk -F= '$1=="verdict"{print $2}' "$d/spike.meta")
    printf 'spike %s %s verdict=%s\n' "$id" "${st:-open}" "${verdict:--}"
  done
  while IFS=$'\t' read -r c state inv out items text; do
    if is_accepted "$c"; then state="$state accepted"; fi
    if [ "$out" != - ]; then state="$state out-of-scope"; fi
    printf 'criterion %s %s items=%s %s\n' "$c" "$state" "$items" "$text"
  done < <(conformance_lines)
  awk -F'\t' '$1 != "" { r[$1] = $2; if (!($1 in seen)) { seen[$1] = 1; o[++n] = $1 } } END { for (i = 1; i <= n; i++) printf "not-covered %s %s\n", o[i], r[o[i]] }' "$PD/uncovered.tsv"
  awk -F'\t' '$1 != "" { s[$1] = $2; r[$1] = $3; if (!($1 in seen)) { seen[$1] = 1; o[++n] = $1 } } END { for (i = 1; i <= n; i++) if (s[o[i]] == "out") printf "out-of-scope %s %s\n", o[i], r[o[i]] }' "$PD/scope.tsv"
  if ready_check >/dev/null; then printf 'ready yes\n'; else printf 'ready no\n'; fi
}

# ---------------------------------------------------------------------------
# runs and budget

cmd_link() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 2 ] || die "usage: plan.sh link <plan> <run-id>"
  local run=$2
  [[ $run =~ $RUN_RE ]] || die "invalid run id '$run'."
  plan_dir "$1"
  safe_dir "$ROOT/.opsx/questions"; safe_dir "$ROOT/.opsx/questions/$run"
  [ -f "$ROOT/.opsx/questions/$run/meta" ] || die "no run '$run' in $ROOT/.opsx/questions/."
  grep -qxF "$run" "$PD/runs" || printf '%s\n' "$run" >> "$PD/runs"
}

cmd_charge() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 2 ] || die "usage: plan.sh charge <plan> <n>"
  is_uint "$2" && [ "$2" -le 10000 ] || die "charge: <n> must be a number (0-10000)."
  plan_dir "$1"
  printf '%s\n' "$2" >> "$PD/charges"
}

cmd_estimate() {
  local mode=${1:-} n="" r=3
  [ $# -gt 0 ] && shift
  case "$mode" in settle|challenge) ;; -h|--help) help ;; *) die "usage: plan.sh estimate settle|challenge --questions N [--rounds R]" ;; esac
  while [ $# -gt 0 ]; do
    case "$1" in
      --questions) [ $# -ge 2 ] || die "--questions needs a number."; n=$2; shift 2 ;;
      --rounds) [ $# -ge 2 ] || die "--rounds needs a number."; r=$2; shift 2 ;;
      *) die "estimate: unknown argument $1" ;;
    esac
  done
  is_uint "$n" && [ "$n" -ge 1 ] || die "--questions must be a positive number."
  is_uint "$r" && [ "$r" -ge 1 ] && [ "$r" -le 20 ] || die "--rounds must be 1-20."
  if [ "$mode" = settle ]; then printf '%s\n' $((3 * n * r)); else printf '%s\n' $((2 * n)); fi
}

cmd_fits() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 2 ] || die "usage: plan.sh fits <plan> <n>"
  is_uint "$2" || die "fits: <n> must be a number."
  plan_dir "$1"
  compute_budget
  if [ "$2" -le "$B_LEFT" ]; then exit 0; fi
  printf 'plan: needs %s, left %s\n' "$2" "$B_LEFT" >&2
  exit 1
}

cmd_uncovered() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 3 ] || die "usage: plan.sh uncovered <plan> <item> <reason>"
  check_item "$2"
  local reason
  reason=$(one_line "$3"); [ -n "$reason" ] || die "uncovered: a reason is required."
  plan_dir "$1"
  printf '%s\t%s\n' "$2" "${reason:0:500}" >> "$PD/uncovered.tsv"
}

cmd_continue() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  local name="" add=40
  while [ $# -gt 0 ]; do
    case "$1" in
      --budget) [ $# -ge 2 ] || die "--budget needs a number."; add=$2; shift 2 ;;
      -*) die "continue: unknown option $1" ;;
      *) [ -z "$name" ] || die "continue: one plan only."; name=$1; shift ;;
    esac
  done
  [ -n "$name" ] || die "usage: plan.sh continue <plan> [--budget N]"
  is_uint "$add" && [ "$add" -ge 1 ] || die "--budget must be a positive number."
  plan_dir "$name"
  not_spike continue
  local b
  b=$(meta_get "$PD" budget)
  meta_set "$PD" budget $((b + add))
  awk -F'\t' '$1 != "" { r[$1] = $2; if (!($1 in seen)) { seen[$1] = 1; o[++n] = $1 } } END { for (i = 1; i <= n; i++) printf "%s\t%s\n", o[i], r[o[i]] }' "$PD/uncovered.tsv"
  # Keep the list until the research has recorded what is still not covered.
  if [ -s "$PD/uncovered.tsv" ]; then
    [ ! -L "$PD/uncovered.last" ] || die "$PD/uncovered.last is a symlink."
    cp "$PD/uncovered.tsv" "$PD/uncovered.last"
  fi
  : > "$PD/uncovered.tsv"
}

# ---------------------------------------------------------------------------
# answers, criteria, conformance, scope, ready

# save_answer <name>: stdin to answers/<name>.md; prints the repo-relative path.
save_answer() {
  local id=$1
  read_stdin_text
  safe_dir "$PD/answers"
  mkdir -p "$PD/answers"
  [ ! -L "$PD/answers/$id.md" ] || die "$PD/answers/$id.md is a symlink."
  cp "$TMPF" "$PD/answers/$id.md"
  printf '%s\n' "${PD#"$ROOT"/}/answers/$id.md"
}

cmd_answer() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 2 ] || die "usage: plan.sh answer <plan> <item>   (answer on stdin)"
  check_item "$2"
  plan_dir "$1"
  save_answer "$2"
}

cmd_criterion() {
  [ "${1:-}" = add ] || die "usage: plan.sh criterion add <plan> G1|C<n> <source>   (text on stdin)"
  shift
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 3 ] || die "usage: plan.sh criterion add <plan> G1|C<n> <source>   (text on stdin)"
  check_crit "$2"
  local src text
  src=$(one_line "$3"); [ -n "$src" ] || die "criterion add: a source is required."
  plan_dir "$1"
  read_stdin_text
  text=$(tr '\n' ' ' < "$TMPF" | tr -s ' ' | sed -E 's/^ //; s/ $//')
  [ "${#text}" -le 2000 ] || text=${text:0:2000}
  # A criterion added again replaces its text (the order stays).
  # The text and source reach awk through ENVIRON, never -v (which turns a
  # literal \n or \t into a newline or tab and could forge criteria rows).
  C=$2 S=${src:0:200} T=$text awk -F'\t' 'BEGIN{OFS="\t"; c=ENVIRON["C"]; s=ENVIRON["S"]; t=ENVIRON["T"]} $1 == c { print c, s, t; d = 1; next } { print } END { if (!d) print c, s, t }' \
    "$PD/criteria.tsv" > "$PD/criteria.tsv.tmp" && mv "$PD/criteria.tsv.tmp" "$PD/criteria.tsv"
}

have_crit() { C=$1 awk -F'\t' '$1 == ENVIRON["C"] { f = 1 } END { exit !f }' "$PD/criteria.tsv"; }

cmd_cover() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 4 ] || die "usage: plan.sh cover <plan> <crit> <item> covered|partial"
  check_crit "$2"; check_item "$3"
  case "$4" in covered|partial) ;; *) die "cover: state must be covered or partial." ;; esac
  plan_dir "$1"
  have_crit "$2" || die "no criterion $2 in plan $1 (plan.sh criterion add first)."
  printf '%s\t%s\t%s\n' "$2" "$3" "$4" >> "$PD/cover.tsv"
}

cmd_attack() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 3 ] || die "usage: plan.sh attack <plan> <crit> weakened|invalidated"
  check_crit "$2"
  case "$3" in weakened|invalidated) ;; *) die "attack: verdict must be weakened or invalidated." ;; esac
  plan_dir "$1"
  have_crit "$2" || die "no criterion $2 in plan $1."
  # The attack applies to the cover records made so far (see conformance_lines).
  printf '%s\t%s\t%s\n' "$2" "$3" "$(wc -l < "$PD/cover.tsv" | tr -d ' ')" >> "$PD/attacks.tsv"
}

cmd_conformance() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 1 ] || die "usage: plan.sh conformance <plan>"
  plan_dir "$1"
  not_spike conformance
  local c state inv out items text
  while IFS=$'\t' read -r c state inv out items text; do
    if [ "$out" != - ]; then
      printf '%s %s items=%s %s [out of scope: %s]\n' "$c" "$state" "$items" "$text" "${out#out:}"
    else
      printf '%s %s items=%s %s\n' "$c" "$state" "$items" "$text"
    fi
  done < <(conformance_lines)
}

cmd_scope() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 4 ] || die "usage: plan.sh scope <plan> <item> in|out <reason>"
  check_item "$2"
  case "$3" in in|out) ;; *) die "scope: must be in or out." ;; esac
  local reason
  reason=$(one_line "$4"); [ -n "$reason" ] || die "scope: a reason is required."
  [ "$2" != G1 ] || [ "$3" != out ] || die "scope: the goal G1 cannot be out of scope (accept it or research more)."
  plan_dir "$1"
  if [[ $2 =~ $CRIT_RE ]]; then have_crit "$2" || die "no criterion $2 in plan $1."; fi
  printf '%s\t%s\t%s\n' "$2" "$3" "${reason:0:500}" >> "$PD/scope.tsv"
}

cmd_accept() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 2 ] || die "usage: plan.sh accept <plan> <crit>   (the user's reason on stdin)"
  check_crit "$2"
  plan_dir "$1"
  have_crit "$2" || die "no criterion $2 in plan $1."
  # <crit>.accept: '.' is outside ITEM_RE, so answer <item> never overwrites it.
  save_answer "$2.accept"
  grep -qxF "$2" "$PD/accepted" || printf '%s\n' "$2" >> "$PD/accepted"
}

# ready_check: prints the blocking criteria; returns 0 when ready.
# A C criterion passes when covered, accepted or scoped out. G1, the goal, has
# to exist and blocks only while an invalidated attack is in force on it (and
# it is not accepted): it need not be covered itself.
ready_check() {
  local c state inv out items text bad=0
  if ! have_crit G1; then printf 'blocking G1 missing (no goal recorded)\n'; bad=1; fi
  while IFS=$'\t' read -r c state inv out items text; do
    is_accepted "$c" && continue
    if [ "$c" = G1 ]; then
      [ "$inv" = 1 ] || continue
      printf 'blocking G1 %s (goal invalidated) %s\n' "$state" "$text"
      bad=1; continue
    fi
    [ "$state" = covered ] && continue
    [ "$out" != - ] && continue
    printf 'blocking %s %s %s\n' "$c" "$state" "$text"
    bad=1
  done < <(conformance_lines)
  return "$bad"
}

cmd_ready() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 1 ] || die "usage: plan.sh ready <plan>"
  plan_dir "$1"
  not_spike ready
  if ready_check; then printf 'ready\n'; exit 0; fi
  exit 1
}

# ---------------------------------------------------------------------------
# plan window (the only command that runs tmux)

# recover_env_var <name>: the variable from the process chain (some CLIs strip
# $TMUX / $TMUX_PANE from the shells they spawn), as fork.sh does.
recover_env_var() {
  local name=$1 pid=$$ i=0 val
  while [ "$pid" -gt 1 ] && [ "$i" -lt 30 ]; do
    if [ -r "/proc/$pid/environ" ]; then
      val=$({ tr '\0' '\n' < "/proc/$pid/environ"; } 2>/dev/null \
            | N=$name awk 'BEGIN { n = ENVIRON["N"] } index($0, n "=") == 1 { print substr($0, length(n) + 2); exit }')
      if [ -n "$val" ]; then printf '%s' "$val"; return 0; fi
    fi
    pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
    [ -n "$pid" ] || break
    i=$((i + 1))
  done
  return 1
}

NO_TMUX_MSG="the plan runs in its own tmux window, and this session is not in tmux; run /opsx-plan with --here to plan in this conversation instead."
# need_tmux: exit 3 (naming --here) unless a tmux server is reachable.
need_tmux() {
  local v
  command -v tmux >/dev/null 2>&1 || { printf 'plan: no tmux on PATH: %s\n' "$NO_TMUX_MSG" >&2; exit 3; }
  if [ -z "${TMUX:-}" ] && v=$(recover_env_var TMUX); then export TMUX=$v; fi
  if [ -z "${TMUX_PANE:-}" ] && v=$(recover_env_var TMUX_PANE); then export TMUX_PANE=$v; fi
  [ -n "${TMUX:-}" ] || { printf 'plan: not in tmux: %s\n' "$NO_TMUX_MSG" >&2; exit 3; }
  tmux display-message -p '#{pid}' >/dev/null 2>&1 \
    || { printf 'plan: the tmux server of TMUX=%s does not answer: %s\n' "$TMUX" "$NO_TMUX_MSG" >&2; exit 3; }
}

# plan_window <plan>: the window id tagged for this plan and checkout, or empty.
plan_window() {
  tmux list-windows -a -F "#{window_id}	#{@opsx_plan}	#{@opsx_plan_repo}" 2>/dev/null \
    | N=$1 R=$ROOT awk -F'\t' '$2 == ENVIRON["N"] && $3 == ENVIRON["R"] { print $1; exit }'
}

find_fork() {
  if [ -n "${OPSX_FORK_SH:-}" ]; then [ -f "$OPSX_FORK_SH" ] && printf '%s' "$OPSX_FORK_SH"; return 0; fi
  if [ -f "$HERE/../fork/fork.sh" ]; then (cd -- "$HERE/../fork" && printf '%s/fork.sh' "$(pwd -P)"); return 0; fi
  command -v fork.sh 2>/dev/null || true
}

cmd_window() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  local name="" open=0 fargs=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --open) open=1; shift ;;
      --cli|--model|--parent-model)
        [ $# -ge 2 ] || die "$1 needs a value."
        case "$2" in ''|-*|*[[:space:]]*) die "$1: invalid value." ;; esac
        fargs+=("$1" "$2"); shift 2 ;;
      --brief-only) fargs+=("$1"); shift ;;
      -h|--help) help ;;
      -*) die "window: unknown option $1" ;;
      *) [ -z "$name" ] || die "window: one plan only."; name=$1; shift ;;
    esac
  done
  [[ $name =~ $NAME_RE ]] || die "invalid plan name '$name' (use [A-Za-z0-9-], 1-30 characters)."
  root
  # The window is opened before `new` runs, so a plan that does not exist yet
  # is fine; an existing spike-only plan is refused before tmux is looked at.
  if [ -f "$ROOT/.opsx/plans/$name/meta" ]; then
    plan_dir "$name"
    not_spike window
  fi
  need_tmux
  local win here=""
  win=$(plan_window "$name")
  if [ -n "$win" ]; then
    [ -n "${TMUX_PANE:-}" ] && here=$(tmux display-message -p -t "$TMUX_PANE" '#{window_id}' 2>/dev/null || true)
    if [ "$here" = "$win" ]; then
      printf 'window %s plan %s here\n' "$win" "$name"; return 0
    fi
    tmux switch-client -t "$win" >/dev/null 2>&1 || true
    tmux select-window -t "$win" >/dev/null 2>&1 || true
    printf 'window %s plan %s reused\n' "$win" "$name"
    return 0
  fi
  [ "$open" -eq 1 ] || { printf 'plan: no window for plan %s\n' "$name" >&2; exit 1; }
  [ -t 0 ] && die "window --open: pipe the brief on stdin."
  local fork out rc pane
  fork=$(find_fork)
  [ -n "$fork" ] || die "fork.sh not found (install /fork); it opens the plan window."
  rc=0
  out=$(cd -- "$ROOT" && bash "$fork" open --window --write --cwd "$ROOT" "${fargs[@]+"${fargs[@]}"}" 2>&1) || rc=$?
  if [ "$rc" -ne 0 ]; then printf '%s\n' "$out" >&2; die "fork.sh open failed (exit $rc); no plan window was opened."; fi
  pane=$(printf '%s\n' "$out" | awk '/^fork [0-9]+ pane %/ { print $4; exit }')
  [ -n "$pane" ] || { printf '%s\n' "$out" >&2; die "fork.sh open printed no pane."; }
  win=$(tmux display-message -p -t "$pane" '#{window_id}' 2>/dev/null) || die "the plan window's pane $pane is gone."
  tmux rename-window -t "$win" "plan-$name" >/dev/null 2>&1 || true
  tmux set-option -w -t "$win" @opsx_plan "$name" >/dev/null 2>&1 \
    && tmux set-option -w -t "$win" @opsx_plan_repo "$ROOT" >/dev/null 2>&1 \
    || die "could not tag window $win for plan $name."
  printf '%s\n' "$out"
  printf 'window %s plan %s opened\n' "$win" "$name"
}

# ---------------------------------------------------------------------------
# plan page: notes, evidence, render and publish (no tmux)

NOTE_RE='^(summary|scope-in|scope-out|risks|G1|C[1-9][0-9]{0,3}|[0-9]{8}-[0-9]{6}-[a-z0-9]{4}:Q[1-9][0-9]{0,3}|spike:[A-Za-z0-9-]{1,20})$'
QKEY_RE='^([0-9]{8}-[0-9]{6}-[a-z0-9]{4}):Q[1-9][0-9]{0,3}$'
# The page design is /explain's: plan-page.py reads the template block of
# explain's SKILL.md (one source of truth). install.sh copies that file into
# this skill's folder as page-template.md, with or without /explain, so the
# page keeps explain's design wherever /opsx-plan is installed; a run from the
# repository uses ../explain/SKILL.md.
page_template() {
  local f
  for f in "$HERE/page-template.md" "$HERE/../explain/SKILL.md"; do
    if [ -f "$f" ] && [ ! -L "$f" ]; then printf '%s' "$f"; return 0; fi
  done
  return 1
}

cmd_note() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 2 ] || die "usage: plan.sh note <plan> <key>   (text on stdin)"
  [[ $2 =~ $NOTE_RE ]] || die "invalid note key '$2' (summary, scope-in, scope-out, risks, G1, C<n>, <run>:<qid>, spike:<id>)."
  plan_dir "$1"
  read_stdin_text
  safe_dir "$PD/notes"; mkdir -p "$PD/notes"
  local f=$PD/notes/${2//:/.}.md
  [ ! -L "$f" ] || die "$f is a symlink."
  cp "$TMPF" "$f"
  printf '%s\n' "${f#"$ROOT"/}"
}

cmd_evidence() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 5 ] || die "usage: plan.sh evidence <plan> <run>:<qid> <path> <line> <excerpt>"
  [[ $2 =~ $QKEY_RE ]] || die "invalid evidence key '$2' (use <run>:<qid>)."
  local run=${BASH_REMATCH[1]} path line excerpt rc=0
  is_uint "$4" || die "evidence: <line> must be a number."
  path=$(one_line "$3"); excerpt=$(one_line "$5"); line=$4
  [ -n "$path" ] && [ -n "$excerpt" ] || die "evidence: a path and an excerpt are required."
  plan_dir "$1"
  grep -qxF "$run" "$PD/runs" || die "run $run is not linked to plan $1 (plan.sh link first)."
  run_readable "$run" && cut -f1 "$ROOT/.opsx/questions/$run/questions.tsv" | grep -qxF "${2#*:}" \
    || die "no question ${2#*:} in run $run."
  bash "$QS" cite --repo "$ROOT" -- "$3" "$4" "$5" >/dev/null 2>&1 || rc=$?
  [ "$rc" -eq 0 ] || fail "evidence not recorded: questions.sh cite refused it (exit $rc)."
  [ ! -L "$PD/evidence.tsv" ] || die "$PD/evidence.tsv is a symlink."
  printf '%s\t%s\t%s\t%s\n' "$2" "${path:0:300}" "$line" "${excerpt:0:500}" >> "$PD/evidence.tsv"
}

pages_root() { printf '%s/tmux-opsx/plans/%s' "${XDG_STATE_HOME:-$HOME/.local/state}" "$(project_name)"; }

EXPOSE=""
find_expose() {
  EXPOSE=""
  if [ -n "${OPSX_EXPOSE_SH:-}" ]; then
    [ -x "$OPSX_EXPOSE_SH" ] && EXPOSE=$OPSX_EXPOSE_SH
    return 0
  fi
  if [ -x "$HERE/../expose/expose.sh" ]; then
    EXPOSE=$(cd -- "$HERE/../expose" && pwd)/expose.sh
  elif command -v expose.sh >/dev/null 2>&1; then
    EXPOSE=$(command -v expose.sh)
  fi
}

cmd_page() {
  split_args "$@"; set -- "${ARGS[@]+"${ARGS[@]}"}"
  [ $# -eq 1 ] || die "usage: plan.sh page <plan>"
  local name=$1
  plan_dir "$name"
  not_spike page
  command -v python3 >/dev/null 2>&1 || die "python3 is required to render the plan page."
  [ -f "$HERE/plan-page.py" ] || die "plan-page.py not found next to plan.sh."
  local tpl
  tpl=$(page_template) || die "the plan page template is missing: neither $HERE/page-template.md nor $HERE/../explain/SKILL.md; reinstall /opsx-plan (install.sh copies explain's template into it)."
  local csp proj m
  csp=$(python3 -I "$HERE/plan-page.py" csp) || die "plan-page.py csp failed."
  m=$(main_checkout "$ROOT"); [ -n "$m" ] || m=$ROOT
  proj=$(basename -- "$m")
  # A linked run that cannot be read is shown as unreadable, not fatal.
  BUDGET_LENIENT=1
  compute_budget
  SCRATCH=$(mktemp -d 2>/dev/null || mktemp -d -t opsxpage) || die "could not create a temp directory."
  local data=$SCRATCH run bad x
  conformance_lines > "$data/conformance.tsv"
  printf 'budget=%s\nused=%s\nleft=%s\n' "$B_BUDGET" "$B_USED" "$B_LEFT" > "$data/budget"
  if ready_check > "$data/ready.b"; then printf 'ready\n' > "$data/ready"; else printf 'not ready\n' > "$data/ready"; fi
  cat "$data/ready.b" >> "$data/ready"
  : > "$data/unreadable"
  while IFS= read -r run; do
    [[ $run =~ $RUN_RE ]] || continue
    bad=0
    for x in "${B_BAD[@]+"${B_BAD[@]}"}"; do [ "$x" != "$run" ] || bad=1; done
    if [ "$bad" -eq 0 ] && run_readable "$run" \
       && bash "$QS" status "$run" --repo "$ROOT" > "$data/$run.status" 2>/dev/null; then
      cp "$ROOT/.opsx/questions/$run/questions.tsv" "$data/$run.questions.tsv" 2>/dev/null || true
      awk -F= '$1 == "mode" { sub(/^[^=]*=/, ""); print; exit }' "$ROOT/.opsx/questions/$run/meta" > "$data/$run.mode" 2>/dev/null || true
    else
      rm -f "$data/$run.status"
      printf '%s\n' "$run" >> "$data/unreadable"
      printf '# run unreadable: %s (questions.sh status failed or its files are missing or symlinked); the page marks it and leaves it out of the budget\n' "$run"
    fi
  done < "$PD/runs"
  printf '%s\n' "$ROOT" > "$data/checkout"

  local pr new old
  pr=$(pages_root)
  ( umask 077; mkdir -p "$pr" ) || die "cannot create $pr"
  safe_dir "$pr"; chmod 700 "$pr" 2>/dev/null || true
  ( umask 077; : >> "$pr/.lock" ) && exec 9>>"$pr/.lock" || die "cannot open $pr/.lock"
  if command -v flock >/dev/null 2>&1; then flock -w 60 9 || die "another render holds $pr/.lock"; fi
  # The pages folder is keyed by the main checkout's folder name and the plan
  # name: a plan of the same name rendered from another checkout (a worktree,
  # or another repository with the same folder name) is replaced. Say so.
  x=$(awk -F= '$1 == "checkout" { sub(/^[^=]*=/, ""); print; exit }' "$pr/$name/.meta" 2>/dev/null || true)
  if [ -n "$x" ] && [ "$x" != "$ROOT" ]; then
    printf '# note: this replaces the page of plan %s rendered from another checkout (%s); pages are keyed by project folder name and plan name only\n' "$name" "$(one_line "$x")"
  fi
  new=$(mktemp -d "$pr/.$name.new.XXXXXX") || die "cannot create a directory in $pr"
  if ! (umask 077; python3 -I "$HERE/plan-page.py" render --plan-dir "$PD" --data "$data" --out "$new" --name "$name" --template "$tpl"); then
    rm -rf -- "$new"; die "plan-page.py could not render plan $name."
  fi
  chmod 700 "$new"
  old=""
  if [ -e "$pr/$name" ] || [ -L "$pr/$name" ]; then
    old=$pr/.$name.old.$$
    mv -f -- "$pr/$name" "$old" || { rm -rf -- "$new"; die "cannot replace $pr/$name"; }
  fi
  mv -- "$new" "$pr/$name" || die "cannot move the new page into $pr/$name"
  [ -z "$old" ] || rm -rf -- "$old"
  # Leftovers of an earlier render that died half-way.
  rm -rf -- "$pr/.$name.new."* "$pr/.$name.old."* 2>/dev/null || true
  (umask 077; python3 -I "$HERE/plan-page.py" index --root "$pr" --template "$tpl" --project "$proj") || die "plan-page.py could not rebuild the index of $pr."
  exec 9>&-

  local file=$pr/$name/index.html out rc url
  printf '# pages: %s\n' "$pr"
  find_expose
  if [ -z "$EXPOSE" ]; then
    printf '# local only: expose is not configured, nothing serves this file; run install.sh --expose-domain <domain> to open it on other devices\n'
    printf '%s\n' "$file"; return 0
  fi
  rc=0
  out=$(cd -- "$ROOT" && OPSX_EXPOSE_NO_COPY=1 "$EXPOSE" up --dir "$pr" --name plans --project "$proj" \
        --hide '*.sha256' --csp "$csp" 2>&1 </dev/null) || rc=$?
  url=$(printf '%s\n' "$out" | sed -e 's/\x1b]8;;[^\x07\x1b]*\(\x07\|\x1b\\\)//g' | awk 'NF { l = $0 } END { print l }')
  if [ "$rc" -eq 0 ] && [[ "$url" == http*://* ]]; then
    printf '# index: %s/\n' "${url%/}"
    printf '%s/%s/\n' "${url%/}" "$name"
    return 0
  fi
  if [ "$rc" -eq 3 ]; then
    printf '# local only: expose is not configured, nothing serves this file; run install.sh --expose-domain <domain> to open it on other devices\n'
  else
    printf '# local only: expose.sh up failed (exit %s): %s\n' "$rc" "$(one_line "${url:-no output}")"
  fi
  printf '%s\n' "$file"
}

# ---------------------------------------------------------------------------
# spikes

spikes_root() { printf '%s/tmux-opsx/spikes' "${XDG_STATE_HOME:-$HOME/.local/state}"; }

project_name() {
  local p m
  m=$(main_checkout "$ROOT"); [ -n "$m" ] || m=$ROOT
  p=$(basename -- "$m")
  p=$(printf '%s' "$p" | LC_ALL=C tr -c 'A-Za-z0-9._-' '_')
  printf '%s' "${p:0:40}"
}

# spike_dir <plan> <id>: sets PD and SD (existing spike).
SD=""
spike_dir() {
  check_item "$2"
  [[ $1 =~ $NAME_RE ]] && spike_modes "$1" "$2"
  plan_dir "$1"
  safe_dir "$PD/spikes"; safe_dir "$PD/spikes/$2"
  [ -f "$PD/spikes/$2/spike.meta" ] || die "no spike '$2' in plan $1."
  SD=$PD/spikes/$2
}
spike_get() { K=$1 awk -F= '$1 == ENVIRON["K"] { sub(/^[^=]*=/, ""); print; exit }' "$SD/spike.meta"; }
spike_set() {
  K=$1 V=$2 awk -F= 'BEGIN{d=0; k=ENVIRON["K"]; v=ENVIRON["V"]} $1 == k { print k "=" v; d=1; next } { print } END { if (!d) print k "=" v }' \
    "$SD/spike.meta" > "$SD/spike.meta.tmp" && mv "$SD/spike.meta.tmp" "$SD/spike.meta"
}

# open_worktree [--may-be-missing]: the spike's worktree, checked to be open and
# under the spikes root. With --may-be-missing (abort) a vanished worktree is
# still returned, so the spike can be closed and git's record pruned.
open_worktree() {
  local wt sroot admin
  [ "$(spike_get state)" = open ] || die "spike $(basename -- "$SD") is $(spike_get state), not open."
  wt=$(spike_get worktree)
  sroot=$(canon "$(spikes_root)")
  case "$(canon "$wt")" in "$sroot"/?*) ;; *) die "spike worktree $wt is not under $sroot." ;; esac
  admin=$(spike_get gitdir)
  if [ "${1:-}" = --may-be-missing ]; then
    # abort: a vanished worktree, one without its .git file or with a changed
    # one is still returned, so the spike can be closed (removed by path).
    printf '%s' "$wt"; return 0
  fi
  if [ -L "$wt" ] || [ ! -d "$wt" ] || [ -L "$wt/.git" ] || [ ! -f "$wt/.git" ]; then
    die "spike worktree $wt is missing or has no .git file (plan.sh spike abort $(basename -- "$PD") $(basename -- "$SD") closes the spike)."
  fi
  # The worktree is writable by the exec; its .git file must still point at the
  # gitdir recorded at spike new, or git run here could read a planted config.
  if [ -n "$admin" ] && [ "$(cat -- "$wt/.git")" != "gitdir: $admin" ]; then
    die "the .git file of spike worktree $wt was changed; refusing to run git there (plan.sh spike abort $(basename -- "$PD") $(basename -- "$SD") removes it)."
  fi
  printf '%s' "$wt"
}

# wt_git <wt> <git args...>: git in the spike worktree, which the exec shaped
# (a nested repository's config, .gitattributes filters, config.worktree), so
# it runs confined like an exec where the host allows it: no network, the
# filesystem read-only, inet sockets only, a scrubbed environment, no optional
# locks; with the gitdir and common dir recorded at spike new and no fsmonitor.
# wt_git_prepare (in the main shell, before wt_git) probes the layers once,
# creates the scratch HOME and sets WT_GIT_CONFINED to yes or no.
WT_GIT_CONFINED=no
WT_GIT_PRE=()
wt_git_prepare() {
  SCRATCH=$(mktemp -d 2>/dev/null || mktemp -d -t opsxspike) || die "could not create a scratch directory."
  SCRATCH=$(cd -P -- "$SCRATCH" && pwd)
  sandbox_probe
  unshare_flags no
  WT_GIT_PRE=("${UNSHARE[@]+"${UNSHARE[@]}"}")
  WT_GIT_PRE+=(env -i PATH="${PATH:-/usr/bin:/bin}" HOME="$SCRATCH" TMPDIR="$SCRATCH" LANG="${LANG:-C.UTF-8}" GIT_OPTIONAL_LOCKS=0 OPSX_SPIKE_EXEC=1)
  WT_GIT_CONFINED=no
  if [ "$SB_FS_FULL" = yes ] && [ "$SB_SOCK" = yes ] && [ "$UNS_NET" = yes ]; then WT_GIT_CONFINED=yes; fi
}
wt_git() {
  local wt=$1 admin common envv=() sb=(); shift
  admin=$(spike_get gitdir); common=$(spike_get commondir)
  if [ -n "$admin" ] && [ -n "$common" ]; then envv=(GIT_DIR="$admin" GIT_COMMON_DIR="$common" GIT_WORK_TREE="$wt"); fi
  if [ -n "$PY" ]; then
    sb=("$PY" -I "$HERE/spike-sandbox.py" run)
    [ "$SB_FS" = yes ] && sb_landlock
    sb_seccomp
    sb+=(--)
  fi
  ( cd -- "$wt" && exec "${WT_GIT_PRE[@]}" "${envv[@]+"${envv[@]}"}" "${sb[@]+"${sb[@]}"}" git -c core.fsmonitor=false "$@" )
}

spike_new() {
  local plan="" id="" net=no to=120
  while [ $# -gt 0 ]; do
    case "$1" in
      --network) net=yes; shift ;;
      --timeout) [ $# -ge 2 ] || die "--timeout needs seconds."; to=$2; shift 2 ;;
      -*) die "spike new: unknown option $1" ;;
      *) if [ -z "$plan" ]; then plan=$1; elif [ -z "$id" ]; then id=$1; else die "spike new: too many arguments."; fi; shift ;;
    esac
  done
  [ -n "$plan" ] && [ -n "$id" ] || die "usage: plan.sh spike new <plan> <id> [--network] [--timeout S]"
  check_item "$id"
  is_uint "$to" && [ "$to" -ge 1 ] && [ "$to" -le 600 ] || die "--timeout must be 1-600 seconds."
  plan_dir "$plan"
  if [ "$(plan_kind)" = spike ] && [ "$id" != s1 ]; then
    die "$plan is a spike (made by /opsx-spike); its only spike is s1."
  fi
  safe_dir "$PD/spikes"
  [ ! -e "$PD/spikes/$id" ] || die "spike $id already exists in plan $plan."
  local max count=0 d sroot wt
  max=$(meta_get "$PD" max_spikes)
  for d in "$PD"/spikes/*/; do [ -f "$d/spike.meta" ] && count=$((count + 1)); done
  [ "$count" -lt "${max:-0}" ] || fail "plan $plan already has $count of its $max spikes (--max-spikes)."
  sroot=$(spikes_root)
  mkdir -p "$sroot" || die "cannot create $sroot"
  wt=$sroot/$(project_name)-$plan-$id
  [ ! -e "$wt" ] || die "$wt already exists; remove it or pick another spike id."
  git -C "$ROOT" rev-parse --verify -q HEAD >/dev/null || die "the repository has no commit to branch a spike from."
  # The refs before anything is created, so a failure leaves nothing behind.
  local refs
  refs=$(repo_refs) || die "cannot list the refs of the repository; no spike was created."
  git -C "$ROOT" worktree add --detach -q "$wt" HEAD >/dev/null 2>&1 || die "git worktree add failed for $wt."
  local gitfile admin common
  gitfile=$(cat -- "$wt/.git"); admin=${gitfile#gitdir: }
  common=$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir)
  [ "$gitfile" != "$admin" ] && [ -d "$admin" ] && [ -d "$common" ] || die "unexpected .git file in $wt."
  printf '%s\n' "$ROOT" > "$wt.repo"
  mkdir -p "$PD/spikes/$id"
  : > "$PD/spikes/$id/exec.log"; : > "$PD/spikes/$id/execs.tsv"
  printf '%s\n' "$refs" | sed '/^$/d' > "$PD/spikes/$id/refs.before"
  printf 'state=open\nrefs=recorded\nworktree=%s\nnetwork=%s\ntimeout=%s\ncreated=%s\nhead=%s\ngitdir=%s\ncommondir=%s\n' \
    "$wt" "$net" "$to" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(git -C "$ROOT" rev-parse HEAD)" "$admin" "$common" > "$PD/spikes/$id/spike.meta"
  printf '%s\n' "$wt"
}

# Isolation probes (once per run, with the exact flags the exec then uses).
# unshare_flags <net yes|no>: sets UNSHARE (array) and UNS_NET/UNS_PID (yes|no).
UNSHARE=(); UNS_NET=no; UNS_PID=no
unshare_flags() {
  UNSHARE=(); UNS_NET=no; UNS_PID=no
  command -v unshare >/dev/null 2>&1 || return 0
  local pid=(--pid --fork --kill-child)
  # A PID namespace only with spike-sandbox.py as its init: a command running
  # as PID 1 itself would never see the TERM that timeout sends.
  if [ -z "$PY" ]; then
    if [ "$1" = no ] && unshare --user --net true >/dev/null 2>&1; then UNSHARE=(unshare --user --net --); UNS_NET=yes; fi
    return 0
  fi
  if [ "$1" = no ] && unshare --user --net "${pid[@]}" true >/dev/null 2>&1; then
    UNSHARE=(unshare --user --net "${pid[@]}" --); UNS_NET=yes; UNS_PID=yes
  elif unshare --user "${pid[@]}" true >/dev/null 2>&1; then
    UNSHARE=(unshare --user "${pid[@]}" --); UNS_PID=yes
    if [ "$1" = no ] && unshare --user --net true >/dev/null 2>&1; then UNSHARE=(unshare --user --net --); UNS_NET=yes; UNS_PID=no; fi
  elif [ "$1" = no ] && unshare --user --net true >/dev/null 2>&1; then
    UNSHARE=(unshare --user --net --); UNS_NET=yes
  fi
}
# sandbox_probe: sets PY (absolute python3 or empty), LL_ABI (the Landlock ABI,
# 0 without), SB_FS (yes: Landlock is applied), SB_SOCK (yes: seccomp) and
# SB_FS_FULL from spike-sandbox.py probe, which applies each layer in a child
# to test it. Below ABI 3 Landlock does not check truncation (truncate(2) by
# path, or open(O_RDONLY|O_TRUNC)), so an exec could empty any file the user
# owns (the guard, settings.json, spike.meta): the filesystem counts as
# enforced only with ABI 3+. Below it seccomp still denies truncate(2)
# (SB_DENY_TRUNC, --deny-truncate) as hardening, which leaves O_TRUNC open.
PY=""; SB_FS=no; SB_SOCK=no; SB_FS_FULL=no; SB_DENY_TRUNC=no; LL_ABI=0
sandbox_probe() {
  local out a
  PY=$(command -v python3 2>/dev/null || true)
  [ -n "$PY" ] && [ -f "$HERE/spike-sandbox.py" ] || { PY=""; return 0; }
  out=$("$PY" -I "$HERE/spike-sandbox.py" probe 2>/dev/null) || return 0
  a=$(printf '%s\n' "$out" | sed -n 's/^landlock=\([0-9]\{1,3\}\)$/\1/p' | head -n 1)
  LL_ABI=${a:-0}
  [ "$LL_ABI" -ge 1 ] && SB_FS=yes
  case $out in *seccomp=yes*) SB_SOCK=yes ;; esac
  if [ "$SB_FS" = yes ] && [ "$LL_ABI" -lt 3 ] && [ "$SB_SOCK" = yes ]; then SB_DENY_TRUNC=yes; fi
  if [ "$LL_ABI" -ge 3 ]; then SB_FS_FULL=yes; fi
  return 0
}
# sb_landlock: the Landlock options of spike-sandbox.py run (to append to sb):
# every top-level entry of / but /dev as --top, listed here on the host, since
# inside the user namespace / may not be listable (AppArmor).
sb_landlock() {
  local e
  sb+=(--landlock)
  for e in /* /.[!.]*; do
    [ -e "$e" ] || continue
    case $e in /dev|*$'\n'*) continue ;; esac
    sb+=(--top "$e")
  done
}
# sb_seccomp: the seccomp options of spike-sandbox.py run (to append to sb).
sb_seccomp() {
  [ "$SB_SOCK" = yes ] || return 0
  sb+=(--seccomp)
  [ "$SB_DENY_TRUNC" = yes ] && sb+=(--deny-truncate)
  return 0
}

# isolation_lines <network yes|no>: after sandbox_probe and unshare_flags, sets
# netlog, fslog, socklog, proclog and iso, the lines an exec is logged with
# (also what plan.sh spike probe prints before a spike is approved).
isolation_lines() {
  local net=$1 gaps=()
  if [ "$net" = yes ] && [ "$SB_FS_FULL" = no ]; then netlog="network: on (approved; spike.meta not protected from earlier execs)"
  elif [ "$net" = yes ]; then netlog="network: on (approved)"
  elif [ "$UNS_NET" = yes ]; then netlog="network: off"
  else netlog="network: not enforced"; fi
  if [ "$SB_FS_FULL" = yes ]; then fslog="filesystem: read-only outside the worktree"
  elif [ "$SB_FS" = yes ]; then fslog="filesystem: partial (landlock ABI $LL_ABI lacks truncate)"
  else fslog="filesystem: not enforced"; fi
  if [ "$SB_SOCK" = yes ]; then socklog="sockets: inet only"; else socklog="sockets: not enforced"; fi
  if [ "$UNS_PID" = yes ]; then proclog="processes: killed when the command ends"; else proclog="processes: not enforced"; fi
  [ "$net" = no ] && [ "$UNS_NET" = no ] && gaps+=(network)
  [ "$SB_FS_FULL" = no ] && gaps+=(filesystem)
  [ "$SB_SOCK" = no ] && gaps+=(sockets)
  [ "$UNS_PID" = no ] && gaps+=(processes)
  if [ "${#gaps[@]}" -eq 0 ]; then iso="isolation: full"
  else iso="isolation: partial ($(IFS=,; printf '%s' "${gaps[*]}" | sed 's/,/, /g') not enforced)"; fi
}

# spike probe [--network]: the isolation an exec would get on this host, before
# any spike exists (for the approval). Needs no plan or repository.
spike_probe() {
  local net=no netlog fslog socklog proclog iso
  while [ $# -gt 0 ]; do
    case "$1" in
      --network) net=yes; shift ;;
      *) die "usage: plan.sh spike probe [--network]" ;;
    esac
  done
  sandbox_probe
  unshare_flags "$net"
  isolation_lines "$net"
  printf '%s\n' "$netlog" "$fslog" "$socklog" "$proclog" "$iso"
}

# spike_modes: an exec can chmod any file the user owns (Landlock has no right
# for it), e.g. its own exec.log to read-only so later execs go unlogged. Each
# spike command restores u+rwx on the state directories from the checkout down
# to the spike and u+rw on its state files, says so on stderr, and records it
# in SPIKE_MODES_FIXED (the exec log gets a line).
SPIKE_MODES_FIXED=""
spike_modes() {
  local plan=$1 id=$2 d f fixed=() whole=yes
  root
  # Stops at the first component that is a symlink or not a directory (an
  # exec may have replaced .opsx with a link elsewhere): nothing below it is
  # touched, since it would resolve outside the checkout.
  for d in "$ROOT" "$ROOT/.opsx" "$ROOT/.opsx/plans" "$ROOT/.opsx/plans/$plan" "$ROOT/.opsx/plans/$plan/spikes" "$ROOT/.opsx/plans/$plan/spikes/$id"; do
    if [ -L "$d" ] || [ ! -d "$d" ]; then whole=no; break; fi
    [ -O "$d" ] || continue
    if [ ! -r "$d" ] || [ ! -w "$d" ] || [ ! -x "$d" ]; then chmod u+rwx -- "$d" 2>/dev/null && fixed+=("$d"); fi
  done
  if [ "$whole" = yes ]; then
    for f in "$ROOT/.opsx/plans/$plan/meta" "$ROOT/.opsx/plans/$plan/spikes/$id/spike.meta" \
             "$ROOT/.opsx/plans/$plan/spikes/$id/exec.log" "$ROOT/.opsx/plans/$plan/spikes/$id/execs.tsv" \
             "$ROOT/.opsx/plans/$plan/spikes/$id/refs.before"; do
      [ -f "$f" ] && [ ! -L "$f" ] && [ -O "$f" ] || continue
      if [ ! -r "$f" ] || [ ! -w "$f" ]; then chmod u+rw -- "$f" 2>/dev/null && fixed+=("$f"); fi
    done
  fi
  if [ "${#fixed[@]}" -gt 0 ]; then
    SPIKE_MODES_FIXED="$SPIKE_MODES_FIXED${SPIKE_MODES_FIXED:+, }$(printf '%s, ' "${fixed[@]}" | sed 's/, $//')"
    printf 'plan: warning: restored the mode of %s (changed since the last spike command, e.g. by an exec)\n' "$(one_line "$(printf '%s ' "${fixed[@]}")")" >&2
  fi
  return 0
}

# modes_record <plan> <id> / modes_restore: around an exec, the exact modes
# (setgid and sticky bits included) of the spike's state files, the chain from
# the checkout down to the spike dir, <checkout>/.git, the directories above
# the checkout, and the spikes root and its parents. Only paths the user owns
# that are not symlinks; restored shallowest first, so a lower path is
# reachable when its turn comes. A path that is gone or became a symlink is
# not followed (nor anything below it) and is flagged NOT restored, like a
# mode chmod could not put back. Each restore goes to SPIKE_MODES_FIXED.
MODE_PATHS=(); MODE_VALS=()
modes_record() {
  local plan=$1 id=$2 c=() a p m
  MODE_PATHS=(); MODE_VALS=()
  a=$ROOT
  while [ "$a" != / ] && [ -n "$a" ]; do a=$(dirname -- "$a"); c+=("$a"); done
  c+=("$ROOT" "$ROOT/.git" "$ROOT/.opsx" "$ROOT/.opsx/plans" "$ROOT/.opsx/plans/$plan" "$ROOT/.opsx/plans/$plan.md"
      "$ROOT/.opsx/plans/$plan/meta" "$ROOT/.opsx/plans/$plan/spikes" "$SD"
      "$SD/spike.meta" "$SD/exec.log" "$SD/execs.tsv" "$SD/refs.before")
  a=$(spikes_root)
  while [ "$a" != / ] && [ -n "$a" ] && [ "$a" != . ]; do c+=("$a"); a=$(dirname -- "$a"); done
  # Deduplicated (the chains meet at $HOME or /), sorted by depth. Nothing
  # below a symlinked component is recorded (it resolves elsewhere).
  local links=() l under
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    under=no
    for l in "${links[@]+"${links[@]}"}"; do case $p in "$l"/*) under=yes ;; esac; done
    [ "$under" = no ] || continue
    if [ -L "$p" ]; then links+=("$p"); continue; fi
    if [ -e "$p" ] && [ -O "$p" ]; then
      m=$(file_mode "$p"); [ -n "$m" ] || continue
      MODE_PATHS+=("$p"); MODE_VALS+=("$m")
    fi
  done < <(printf '%s\n' "${c[@]}" | awk '!seen[$0]++ { n = gsub("/", "/"); print n "\t" $0 }' | LC_ALL=C sort -n -s -k1,1 | cut -f2-)
}
modes_restore() {
  local i p m bad=() b skip
  for (( i = 0; i < ${#MODE_PATHS[@]}; i++ )); do
    p=${MODE_PATHS[$i]}; m=${MODE_VALS[$i]}; skip=no
    for b in "${bad[@]+"${bad[@]}"}"; do case $p in "$b"/*) skip=yes ;; esac; done
    [ "$skip" = no ] || continue
    if [ -L "$p" ] || [ ! -e "$p" ]; then
      bad+=("$p")
      SPIKE_MODES_FIXED="$SPIKE_MODES_FIXED${SPIKE_MODES_FIXED:+, }$p (NOT restored: removed or replaced, was $m)"
      printf 'plan: warning: %s was removed or replaced by the command; its mode (%s) was not restored, check it by hand\n' "$(one_line "$p")" "$m" >&2
      continue
    fi
    [ "$(file_mode "$p")" != "$m" ] || continue
    # Five digits (00755): GNU chmod clears a directory's setuid/setgid bits
    # only with the extra leading zero.
    if chmod "$(printf '%05d' "$m")" -- "$p" 2>/dev/null && [ "$(file_mode "$p")" = "$m" ]; then
      SPIKE_MODES_FIXED="$SPIKE_MODES_FIXED${SPIKE_MODES_FIXED:+, }$p"
      printf 'plan: warning: restored the mode of %s (changed by the command)\n' "$(one_line "$p")" >&2
    else
      SPIKE_MODES_FIXED="$SPIKE_MODES_FIXED${SPIKE_MODES_FIXED:+, }$p (NOT restored: was $m)"
      printf 'plan: warning: the command changed the mode of %s and it could not be restored to %s; fix it by hand\n' "$(one_line "$p")" "$m" >&2
    fi
  done
  return 0
}

spike_exec() {
  [ $# -ge 2 ] || die "usage: plan.sh spike exec <plan> <id> -- <command...>"
  local plan=$1 id=$2
  shift 2
  [ "${1:-}" = -- ] || die "spike exec: put -- before the command."
  shift
  [ $# -ge 1 ] || die "spike exec: no command after --."
  spike_dir "$plan" "$id"
  local wt to net netlog fslog socklog proclog iso cmdq rc=0 n start elapsed
  wt=$(open_worktree)
  # spike.meta is out of the exec's reach where Landlock works; its values are
  # still checked again here rather than trusted.
  to=$(spike_get timeout); net=$(spike_get network)
  is_uint "$to" && [ "$to" -ge 1 ] && [ "$to" -le 600 ] || die "spike.meta of $id holds an invalid timeout ($(one_line "$to")); refusing to run."
  case $net in yes|no) ;; *) die "spike.meta of $id holds an invalid network value ($(one_line "$net")); refusing to run." ;; esac
  cmdq=$(printf '%q ' "$@"); cmdq=${cmdq% }
  TMPF=$(mktemp 2>/dev/null || mktemp -t opsxplan) || die "could not create a temp file."
  SCRATCH=$(mktemp -d 2>/dev/null || mktemp -d -t opsxspike) || die "could not create a scratch directory."
  SCRATCH=$(cd -P -- "$SCRATCH" && pwd)
  sandbox_probe
  unshare_flags "$net"
  local sb=()
  if [ -n "$PY" ]; then
    sb=("$PY" -I "$HERE/spike-sandbox.py" run)
    if [ "$SB_FS" = yes ]; then
      sb_landlock
      sb+=(--write "$(cd -P -- "$wt" && pwd)" --write "$SCRATCH")
      # Nothing of git's is writable: not the shared refs, reflogs, objects,
      # config or hooks, nor the worktree's own git dir. A writable reflog dir
      # would let the exec plant a symlink that the user's next git command
      # appends through (to ~/.bashrc, say). So git inside a spike is
      # read-only: `git branch`, `git checkout` and `git commit` fail there.
      # The capture file, so the command can re-open its own output
      # (> /dev/stdout, tee /dev/stderr); it cannot unlink or replace it.
      sb+=(--dev "$TMPF")
    fi
    sb_seccomp
    sb+=(--)
  fi
  isolation_lines "$net"
  # Before the command: the logs must be appendable, or nothing runs.
  [ -f "$SD/exec.log" ] && [ -w "$SD/exec.log" ] && [ -f "$SD/execs.tsv" ] && [ -r "$SD/execs.tsv" ] && [ -w "$SD/execs.tsv" ] \
    || die "cannot write the exec log of spike $id ($SD/exec.log, execs.tsv); the command was not run."
  local envv=(PATH="${PATH:-/usr/bin:/bin}" HOME="$SCRATCH" TMPDIR="$SCRATCH" LANG="${LANG:-C.UTF-8}" TERM=dumb OPSX_SPIKE_EXEC=1)
  # The logs are opened before the command, so the record can be written
  # even when the command makes their path unreachable (chmod 000 on a
  # directory above the checkout); the command does not inherit them.
  n=$(( $(wc -l < "$SD/execs.tsv") + 1 ))
  exec 7>>"$SD/exec.log" 8>>"$SD/execs.tsv" || die "cannot open the exec log of spike $id; the command was not run."
  # The exact modes of everything the command could chmod that a spike
  # command or another user relies on, restored after it (chmod is not a
  # Landlock right).
  modes_record "$plan" "$id"
  start=$(date +%s)
  # Appended (>>), so a command that re-opens /dev/stdout leaves no NUL hole;
  # ulimit -f caps each file the command writes (its output, scratch files)
  # at EXEC_FILE_MAX_KB.
  ( exec 7>&- 8>&-; cd -- "$wt" || exit 125; ulimit -f "$EXEC_FILE_MAX_KB" 2>/dev/null; exec timeout -k 5 "$to" "${UNSHARE[@]+"${UNSHARE[@]}"}" env -i "${envv[@]}" "${sb[@]+"${sb[@]}"}" "$@" ) </dev/null >>"$TMPF" 2>&1 || rc=$?
  elapsed=$(( $(date +%s) - start ))
  # timeout exits 124, or 137 when the command ignored TERM and was killed.
  if [ "$rc" -eq 137 ] && [ "$elapsed" -ge "$to" ]; then rc=124; fi
  # The command may have changed the modes of the logs (chmod is not covered
  # by Landlock): restore them, and fail loudly when the record cannot be made.
  # From / down, so a lower directory is reachable when it is restored.
  modes_restore
  spike_modes "$plan" "$id"
  # The scratch dir now, so a leftover is logged: the command may have made
  # parts of it unwritable (chmod 555 on a subdirectory).
  local leftover=""
  scratch_unlock "$SCRATCH"
  rm -rf -- "$SCRATCH" 2>/dev/null || true
  if [ -e "$SCRATCH" ] || [ -L "$SCRATCH" ]; then
    leftover="warning: scratch dir not removed: $(one_line "$SCRATCH")"
    printf 'plan: %s; remove it by hand\n' "$leftover" >&2
  fi
  SCRATCH=""
  local warn=""
  [ -z "$SPIKE_MODES_FIXED" ] || warn="warning: modes restored after the command: $(one_line "$SPIKE_MODES_FIXED")"
  [ -z "$leftover" ] || warn="$warn${warn:+; }$leftover"
  local unlogged="plan: the command ran (exit $rc) but could not be logged in $SD/exec.log or execs.tsv; treat spike $id as suspect"
  {
    printf '=== exec %s %s\n' "$n" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf 'command: %s\n' "$(one_line "$cmdq")"
    printf '%s\n' "$netlog" "$fslog" "$socklog" "$proclog" "environment: scrubbed" "$iso"
    printf 'timeout: %ss\n' "$to"
    printf -- '--- output\n'
    head -c "$EXEC_OUT_MAX" "$TMPF" | strip_ctrl
    [ "$(wc -c < "$TMPF")" -le "$EXEC_OUT_MAX" ] || printf '\n[output truncated at %s bytes]' "$EXEC_OUT_MAX"
    printf '\n--- end output\n'
    if [ "$rc" -eq 124 ]; then printf 'timed out after %ss\n' "$to"; fi
    if [ -n "$warn" ]; then printf '%s\n' "$warn"; fi
    printf 'exit: %s\n' "$rc"
  } >&7 || die "$unlogged."
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$rc" "$netlog" "$(one_line "$cmdq")" "$iso" "$warn" >&8 || die "$unlogged."
  exec 7>&- 8>&-
  head -c "$EXEC_OUT_MAX" "$TMPF" | strip_ctrl || true
  exit "$rc"
}

# repo_refs: every ref of the repository (<ref> <object>, sorted), so spike
# done can report the branches, tags and commits a spike made.
repo_refs() {
  local out
  out=$(git -C "$ROOT" for-each-ref --format='%(refname) %(objectname)') || return 1
  [ -z "$out" ] || printf '%s\n' "$out" | LC_ALL=C sort
}

# remove_worktree <wt>: removed by path (open_worktree checked it is under the
# spikes root), without running git inside it, then pruned from git's list.
remove_worktree() {
  local wt=$1
  # An exec without Landlock (or another session) can lock the worktree (a
  # `locked` file in its admin dir), which prune would skip.
  git -C "$ROOT" worktree unlock "$wt" >/dev/null 2>&1 || true
  if [ -L "$wt" ]; then rm -f -- "$wt"; elif [ -e "$wt" ]; then rm -rf -- "$wt"; fi
  rm -f -- "$wt.repo"
  git -C "$ROOT" worktree prune >/dev/null 2>&1 || true
}

spike_done() {
  local plan="" id="" verdict=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --verdict) [ $# -ge 2 ] || die "--verdict needs a value."; verdict=$2; shift 2 ;;
      -*) die "spike done: unknown option $1" ;;
      *) if [ -z "$plan" ]; then plan=$1; elif [ -z "$id" ]; then id=$1; else die "spike done: too many arguments."; fi; shift ;;
    esac
  done
  [ -n "$plan" ] && [ -n "$id" ] || die "usage: plan.sh spike done <plan> <id> --verdict confirmed|refuted|inconclusive"
  case "$verdict" in confirmed|refuted|inconclusive) ;; *) die "--verdict must be confirmed, refuted or inconclusive." ;; esac
  spike_dir "$plan" "$id"
  local wt entry st path copied=() skipped=() deleted=() size total=0 over=0
  wt=$(open_worktree)
  # refs.before is read before anything is copied: one that cannot be read
  # stops spike done with the spike dir unchanged (spike abort then leaves
  # no partial copy).
  local refs_before="" has_refs=no
  if [ -e "$SD/refs.before" ] || [ -L "$SD/refs.before" ] || [ "$(spike_get refs)" = recorded ]; then
    has_refs=yes
    [ -f "$SD/refs.before" ] && [ ! -L "$SD/refs.before" ] && refs_before=$(cat -- "$SD/refs.before") \
      || die "cannot read $SD/refs.before (removed or made unreadable, e.g. by an exec); the repository changes of spike $id cannot be checked. Compare the refs by hand, then run spike abort."
  fi
  wt_git_prepare
  # Added, changed, untracked and git-ignored files (NUL-separated, no rename
  # pairs; -uall lists each file inside an untracked or ignored directory). The
  # worktree starts as a clean checkout, so every ignored file is the spike's.
  while IFS= read -r -d '' entry; do
    st=${entry:0:2}; path=${entry:3}
    case "$st" in
      R*|C*) IFS= read -r -d '' _ || true ;;   # the original path of a rename follows
    esac
    case "$st" in
      *D*) deleted+=("$path"); continue ;;
    esac
    case "/$path/" in */../*|*/./*|*/.git/*) skipped+=("$path (unsafe path)"); continue ;; esac
    case "${path%%/*}" in result.md|result.md.tmp|exec.log|execs.tsv|spike.meta|spike.meta.tmp|refs.before) skipped+=("$path (reserved name)"); continue ;; esac
    if [ -L "$wt/$path" ]; then skipped+=("$path (symlink)"); continue; fi
    [ -f "$wt/$path" ] || { skipped+=("$path (not a regular file)"); continue; }
    size=$(wc -c < "$wt/$path")
    if [ "$size" -gt "$COPY_MAX" ]; then skipped+=("$path (over $COPY_MAX bytes)"); continue; fi
    # Total caps, so a large ignored tree (node_modules) cannot fill .opsx/plans.
    if [ "${#copied[@]}" -ge "$COPY_COUNT_MAX" ] || [ $((total + size)) -gt "$COPY_TOTAL_MAX" ]; then over=$((over + 1)); continue; fi
    total=$((total + size))
    if mkdir -p "$SD/$(dirname -- "$path")" 2>/dev/null && cp -P -- "$wt/$path" "$SD/$path" 2>/dev/null; then
      copied+=("$path")
    else
      skipped+=("$path (copy failed)")
    fi
  done < <(wt_git "$wt" status --porcelain=v1 -z --untracked-files=all --ignored --ignore-submodules=all)
  [ "$over" -eq 0 ] || skipped+=("$over more files (over the total cap of $COPY_COUNT_MAX files or $COPY_TOTAL_MAX bytes)")
  # Repository changes the spike made: refs created, changed or deleted, and
  # commits in the worktree. Reported, not undone.
  local f repo_changes=() wthead line
  if [ "$has_refs" = yes ]; then
    # Before result.md is written and the worktree removed: a ref list that
    # cannot be read stops spike done (the spike stays open) instead of
    # reporting no change.
    local before=$refs_before now
    now=$(repo_refs) || die "cannot list the refs of the repository; spike $id was not closed."
    while IFS= read -r line; do
      [ -n "$line" ] && repo_changes+=("$line")
    done < <(LC_ALL=C comm -3 <(printf '%s\n' "$before" | sed '/^$/d') <(printf '%s\n' "$now" | sed '/^$/d') \
      | awk -F'\t' '$1 != "" { split($1, a, " "); b[a[1]] = a[2]; seen[a[1]] = 1 }
                    $2 != "" { split($2, a, " "); n[a[1]] = a[2]; seen[a[1]] = 1 }
                    END { for (r in seen) { if (!(r in b)) print "ref created: " r " " n[r]; else if (!(r in n)) print "ref deleted: " r; else print "ref changed: " r " " b[r] " -> " n[r] } }' \
      | LC_ALL=C sort)
  else
    repo_changes+=("refs not checked (spike opened before refs.before was recorded)")
  fi
  wthead=$(wt_git "$wt" rev-parse -q --verify HEAD 2>/dev/null || true)
  if [ -n "$wthead" ] && [ "$wthead" != "$(spike_get head)" ]; then
    repo_changes+=("worktree HEAD moved: $(spike_get head) -> $wthead (a commit or checkout in the spike)")
  fi
  {
    printf '# Spike %s\n\n' "$id"
    printf 'verdict: %s\n' "$verdict"
    printf 'plan: %s\n' "$plan"
    printf 'head: %s\n' "$(spike_get head)"
    printf 'network approved: %s\n' "$(spike_get network)"
    # What the execs actually ran under (execs.tsv, written by plan.sh).
    if [ -s "$SD/execs.tsv" ]; then
      # In the order the states first appear (stable from run to run).
      awk -F'\t' '!($3 in n) { n[$3] = 1; s = s (s == "" ? "" : "; ") $3 }
                  $5 != "" && !($5 in i) { i[$5] = 1; t = t (t == "" ? "" : "; ") $5 }
                  END { print "enforced: " s; if (t != "") print "enforced: " t }' "$SD/execs.tsv"
    else
      printf 'enforced: no exec\n'
    fi
    printf 'timeout: %ss\n' "$(spike_get timeout)"
    if [ "$WT_GIT_CONFINED" = yes ]; then printf 'done: git status ran confined\n\n'; else printf 'done: git status ran not confined (a layer is missing on this host)\n\n'; fi
    printf '## Execs\n\n'
    if [ -s "$SD/execs.tsv" ]; then
      awk -F'\t' '{ printf "- exec %s: `%s` exit=%s (%s%s)%s\n", $1, $4, $2, $3, ($5 != "" ? "; " $5 : ""), ($6 != "" ? " " $6 : "") }' "$SD/execs.tsv"
    else
      printf -- '- none\n'
    fi
    printf '\n## Files\n\n'
    if [ "${#copied[@]}" -gt 0 ]; then for f in "${copied[@]}"; do printf -- '- %s\n' "$(one_line "$f")"; done; else printf -- '- none\n'; fi
    if [ "${#skipped[@]}" -gt 0 ]; then printf '\nNot copied:\n'; for f in "${skipped[@]}"; do printf -- '- %s\n' "$(one_line "$f")"; done; fi
    if [ "${#deleted[@]}" -gt 0 ]; then printf '\nDeleted in the worktree:\n'; for f in "${deleted[@]}"; do printf -- '- %s\n' "$(one_line "$f")"; done; fi
    printf '\n## Repository changes\n\n'
    if [ "${#repo_changes[@]}" -gt 0 ]; then
      printf 'WARNING: the repository changed since spike new (a spike must not create a branch or a commit; another session may also have done this). Review and undo by hand:\n'
      for f in "${repo_changes[@]}"; do printf -- '- %s\n' "$(one_line "$f")"; done
    else
      printf -- '- none\n'
    fi
    printf '\nExec log: exec.log\n'
  } > "$SD/result.md.tmp"
  mv -f "$SD/result.md.tmp" "$SD/result.md"
  spike_set verdict "$verdict"
  spike_set state "done"
  remove_worktree "$wt"
  if [ "${#repo_changes[@]}" -gt 0 ]; then
    printf 'plan: the repository changed since spike new %s (see result.md, ## Repository changes):\n' "$id" >&2
    for f in "${repo_changes[@]}"; do printf '  %s\n' "$(one_line "$f")" >&2; done
  fi
  printf '%s\n' "${SD#"$ROOT"/}/result.md"
}

spike_abort() {
  [ $# -eq 2 ] || die "usage: plan.sh spike abort <plan> <id>"
  spike_dir "$1" "$2"
  local wt
  wt=$(open_worktree --may-be-missing)
  spike_set state aborted
  remove_worktree "$wt"
}

cmd_spike() {
  local sub=${1:-}
  [ $# -gt 0 ] && shift
  # --repo may come anywhere before -- (exec passes everything after -- through).
  local pre=() rest=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --) rest=("$@"); break ;;
      --repo) [ $# -ge 2 ] || die "--repo needs a directory."; REPO_OPT=$2; shift 2 ;;
      *) pre+=("$1"); shift ;;
    esac
  done
  set -- "${pre[@]+"${pre[@]}"}" "${rest[@]+"${rest[@]}"}"
  case "$sub" in
    new) spike_new "$@" ;;
    probe) spike_probe "$@" ;;
    exec) spike_exec "$@" ;;
    done) spike_done "$@" ;;
    abort) spike_abort "$@" ;;
    *) die "usage: plan.sh spike probe [--network] | spike new|exec|done|abort <plan> <id> ..." ;;
  esac
}

# in_spike_exec: true when plan.sh runs inside a spike exec. The exec sets
# OPSX_SPIKE_EXEC=1 (a belt: the command could drop it) and, where unshare
# --user works, runs in a user namespace without a uid map, which it cannot
# leave (empty /proc/self/uid_map). Landlock makes .opsx/plans/ read-only there
# in any case, so no state could be written.
in_spike_exec() {
  [ -n "${OPSX_SPIKE_EXEC:-}" ] && return 0
  [ -r /proc/self/uid_map ] && [ -z "$(cat /proc/self/uid_map 2>/dev/null)" ]
}

cmd=${1:-}
[ $# -gt 0 ] && shift
case "$cmd" in
  -h|--help|help|"") ;;
  *) if in_spike_exec; then die "plan.sh does not run inside a spike exec (a spike cannot create, close or approve spikes or change the plan)."; fi ;;
esac
case "$cmd" in
  new)         cmd_new "$@" ;;
  name)        cmd_name "$@" ;;
  window)      cmd_window "$@" ;;
  note)        cmd_note "$@" ;;
  evidence)    cmd_evidence "$@" ;;
  page)        cmd_page "$@" ;;
  open)        cmd_open "$@" ;;
  status)      cmd_status "$@" ;;
  list)        cmd_list "$@" ;;
  link)        cmd_link "$@" ;;
  charge)      cmd_charge "$@" ;;
  budget)      cmd_budget "$@" ;;
  estimate)    cmd_estimate "$@" ;;
  fits)        cmd_fits "$@" ;;
  uncovered)   cmd_uncovered "$@" ;;
  continue)    cmd_continue "$@" ;;
  answer)      cmd_answer "$@" ;;
  criterion)   cmd_criterion "$@" ;;
  cover)       cmd_cover "$@" ;;
  attack)      cmd_attack "$@" ;;
  conformance) cmd_conformance "$@" ;;
  scope)       cmd_scope "$@" ;;
  accept)      cmd_accept "$@" ;;
  ready)       cmd_ready "$@" ;;
  spike)       cmd_spike "$@" ;;
  -h|--help|help) help ;;
  "") usage 2 ;;
  *) printf 'plan: unknown command %s\n' "$cmd" >&2; usage 2 ;;
esac
