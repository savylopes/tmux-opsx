# Shared helpers for plan-research checks. Sourced by checks; not a check itself.
PSH="$EVAL_ROOT/skills/opsx-plan/plan.sh"
SKILL="$EVAL_ROOT/skills/opsx-plan/SKILL.md"
GUARD="$EVAL_ROOT/skills/opsx-plan/spike-guard.sh"
QSH="$EVAL_ROOT/skills/opsx-questions/questions.sh"
fail() { echo "FAIL: $*"; exit 1; }
export HOME="$EVAL_TMP/home" XDG_STATE_HOME="$EVAL_TMP/home/.local/state" XDG_CONFIG_HOME="$EVAL_TMP/home/.config"
mkdir -p "$HOME" "$XDG_STATE_HOME" "$XDG_CONFIG_HOME"
mk_repo() {
  R="$EVAL_TMP/repo"; mkdir -p "$R"
  git -C "$R" init -q . 2>/dev/null
  git -C "$R" config user.email e@e; git -C "$R" config user.name e
  echo hi > "$R/README.md"; git -C "$R" add README.md; git -C "$R" commit -qm init
  cd "$R" || exit 1
}
pn() { "$PSH" new "$@"; }      # pn <name> --source s [...]
P() { "$PSH" "$@"; }           # P <subcommand> args...  (cwd is the scratch repo)
need_skill() { [ -f "$SKILL" ] || fail "skills/opsx-plan/SKILL.md missing"; }
need_grep() {  # need_grep <file> [--] <regex> <what>
  local f=$1; shift; [ "$1" = -- ] && shift
  grep -Eiq -- "$1" "$f" || fail "$2 (no match for /$1/ in ${f#$EVAL_ROOT/})"
}
