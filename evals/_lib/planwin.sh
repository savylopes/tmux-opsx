# Helpers for plan-window checks (sourced, not a check): a private tmux server and
# fake agent CLIs from _lib/fork.sh, plus a scratch git repo from _lib/plan.sh.
. "$EVAL_ROOT/evals/_lib/fork.sh"
. "$EVAL_ROOT/evals/_lib/plan.sh"
mk_repo
export XDG_STATE_HOME XDG_CONFIG_HOME HOME
# plan_windows <plan>: ids of windows tagged for the plan, one per line
plan_windows() { T list-windows -a -F '#{window_id}|#{@opsx_plan}' | awk -F'|' -v p="$1" '$2 == p { print $1 }'; }
# open_plan <plan>: plan.sh window <plan> --open with a brief on stdin; output in $OUT, status in $RC
open_plan() { local p=$1; shift; OUT=$(printf '%s\n' "run the plan now with --here --name $p" | "$PSH" window "$p" --open --cli claude "$@" 2>&1); RC=$?; }
