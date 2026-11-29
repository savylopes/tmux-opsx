# Helpers for plan-page checks (sourced, not a check). Needs _lib/plan.sh first.
export OPSX_EXPOSE_SH=${OPSX_EXPOSE_SH:-/nonexistent/expose.sh}
PAGES() { printf '%s/tmux-opsx/plans/%s' "$XDG_STATE_HOME" "$(basename "$R")"; }
# page_html <plan>: path of the plan's published index.html
page_html() { printf '%s/%s/index.html' "$(PAGES)" "$1"; }
# new_run <questions-tsv-line>: creates a settle run with one question, echoes its id
new_run() { printf '%s\n' "$1" > "$EVAL_TMP/q.tsv"; "$QSH" run new settle --questions-file "$EVAL_TMP/q.tsv" --repo "$R" | tail -1; }
