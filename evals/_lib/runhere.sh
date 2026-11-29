# Helpers for run-here checks (sourced, not a check).
fail() { echo "FAIL: $*"; exit 1; }
SKILL="$EVAL_ROOT/skills/opsx-run/SKILL.md"
README="$EVAL_ROOT/README.md"
WINDOW="$EVAL_ROOT/skills/opsx-run/opsx-window.sh"
# The `--here` section of SKILL.md: from its heading to the next heading of level 1-3.
here_section() {
  [ -f "$SKILL" ] || fail "SKILL.md missing"
  awk '/^### .*apply --here/ {on=1; print; next} on && /^#{1,3} / {exit} on {print}' "$SKILL"
}
need_section() {
  SEC=$(here_section); [ -n "$SEC" ] || fail "no '### ... apply --here' section in SKILL.md"
}
has() { printf '%s\n' "$SEC" | grep -qiE -- "$1"; }
# Private tmux server + scratch HOME; project dir is $EVAL_TMP/proj/<name>.
setup_tmux() {
  command -v tmux >/dev/null || { echo "tmux not on PATH"; exit 77; }
  export HOME="$EVAL_TMP/home" XDG_CONFIG_HOME="$EVAL_TMP/home/.config" XDG_STATE_HOME="$EVAL_TMP/home/.local/state"
  mkdir -p "$XDG_CONFIG_HOME" "$XDG_STATE_HOME"
  TSOCK_DIR=$(mktemp -d /tmp/orh.XXXXXX); chmod 700 "$TSOCK_DIR"
  export TMUX_TMPDIR="$TSOCK_DIR"; TSOCK="rh$$"
  T() { env -u TMUX -u TMUX_PANE tmux -f /dev/null "$@"; }
  trap 'T kill-server 2>/dev/null; rm -rf "$TSOCK_DIR"' EXIT
  PROJ="$EVAL_TMP/proj/shop"; mkdir -p "$PROJ"
}
# run_outside <outfile> <cmd...>: run detached (ppid 1, no TMUX env) so the product's
# /proc ancestor scan cannot recover the runner's TMUX. Writes stdout, then "rc=N".
run_outside() {
  local out=$1; shift
  rm -f "$out" "$out.done"
  setsid -f env -u TMUX -u TMUX_PANE bash -c '
    out=$1; shift; cd "$1"; shift
    "$@" > "$out" 2>"$out.err"; echo "rc=$?" > "$out.done"' _ "$out" "$PROJ" "$@" </dev/null >/dev/null 2>&1
  local i=0; while [ ! -e "$out.done" ] && [ $i -lt 200 ]; do sleep 0.1; i=$((i+1)); done
  [ -e "$out.done" ] || fail "detached command timed out"
  RC=$(sed 's/^rc=//' "$out.done"); OUT=$(cat "$out")
}
