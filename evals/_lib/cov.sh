# Helpers for diff-coverage checks: scratch git repo on main, a feature branch,
# and the opsx-coverage.sh runner. Sourced by checks; not a check itself.
set -u
fail() { echo "FAIL: $*"; exit 1; }
COV="$EVAL_ROOT/skills/opsx-run/opsx-coverage.sh"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_CONFIG_GLOBAL="$EVAL_TMP/gitconfig"; : > "$GIT_CONFIG_GLOBAL"
export HOME="$EVAL_TMP/home"; mkdir -p "$HOME"
mkrepo() {  # mkrepo: empty repo on main with one base commit, cd into it
  R="$EVAL_TMP/repo"; mkdir -p "$R"; cd "$R" || exit 1
  git init -q -b main . || exit 1
  echo base > README; git add -A; git commit -qm base
  git checkout -q -b feature
}
commit_all() { git add -A; git commit -qm change; }
run_cov() {  # run_cov args... -> sets out, rc
  out=$(bash "$COV" "$@" 2>&1 </dev/null); rc=$?
  echo "--- opsx-coverage.sh $* (exit $rc)"; echo "$out"
}
nlines() {  # nlines N: N lines of code
  i=1; while [ $i -le "$1" ]; do echo "line$i"; i=$((i+1)); done
}
