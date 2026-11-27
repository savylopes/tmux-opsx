#!/usr/bin/env bash
# PreToolUse hook of the ops-spike subagent (agents/opsx-spike.md), /opsx-plan.
#
# Reads the hook payload (JSON) on stdin and decides by tool:
#   Read, Glob, Grep  allowed.
#   Write, Edit       allowed only when the resolved file_path (realpath -m,
#                     symlinks resolved) lies inside an existing spike worktree:
#                     a directory directly under
#                     ${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/spikes/ that
#                     holds a .git file (git worktree add writes one) whose
#                     gitdir lies in the git common directory of the session's
#                     repository (the payload's cwd, else $CLAUDE_PROJECT_DIR,
#                     else the hook's cwd), so a spike cannot write into
#                     another project's or plan's spike worktree. The .git
#                     file itself is never writable.
#   Bash              allowed only for one command of the shape
#                       <plan.sh> spike exec <plan> <id> -- <argv...>
#                     where <plan.sh> is an absolute path (one plain word, or
#                     printf %q escapes) that resolves to the plan.sh next to this
#                     guard (install.sh puts both in the same directory), and the
#                     command holds none of ; & | ` $ < > ( ) { } [ ] * ? ~ !
#                     and no newline or CR (no operator, substitution,
#                     redirection, glob, brace or tilde expansion; quotes and
#                     backslash escapes stay allowed). The argv after -- is
#                     not restricted: plan.sh runs it without a shell, in the
#                     worktree, under the spike's timeout and network rule.
# Everything else, and a payload that cannot be parsed, is denied with exit 2
# and a reason on stderr, which Claude Code shows the subagent and blocks the
# tool call. An allowed call prints `allow` on stdout and exits 0: the hook
# command (agents/opsx-spike.md) is
#   test "$(bash <guard>)" = allow || exit 2
# so a guard that is missing, unreadable, emptied or cut short (truncate(2)
# by an exec on a host without full Landlock) blocks instead of allowing.
#
# What exec runs (a script such as bash probe.sh, or any other argv) is not
# checked here: plan.sh spike exec confines it (Landlock, seccomp, namespaces
# where the host allows them; README, "Gaps").
set -u

allow() { printf 'allow\n'; exit 0; }
deny() { printf 'spike-guard: %s; ops-spike may only write inside its spike worktree and run plan.sh spike exec\n' "$1" >&2; exit 2; }

command -v jq >/dev/null 2>&1 || deny "jq is missing, cannot read the hook payload"
payload=$(cat) || deny "no hook payload"
tool=$(printf '%s' "$payload" | jq -r 'if (.tool_name | type) == "string" then .tool_name else empty end' 2>/dev/null) \
  || deny "unreadable hook payload"
[ -n "$tool" ] || deny "no tool_name in the hook payload"

canon() {
  if realpath -m / >/dev/null 2>&1; then
    realpath -m -- "$1"
  else
    python3 -I -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$1"
  fi
}

case $tool in
  Read|Glob|Grep) allow ;;

  Write|Edit)
    fp=$(printf '%s' "$payload" | jq -r 'if (.tool_input.file_path | type) == "string" then .tool_input.file_path else empty end' 2>/dev/null) \
      || deny "unreadable hook payload"
    [ -n "$fp" ] || deny "no file_path in the $tool call"
    case $fp in
      *$'\n'*|*$'\r'*) deny "file_path with a line break" ;;
      /*) ;;
      *) deny "file_path is not absolute: ${fp:0:200}" ;;
    esac
    sroot=$(canon "${XDG_STATE_HOME:-$HOME/.local/state}/tmux-opsx/spikes") || deny "cannot resolve the spikes directory"
    abs=$(canon "$fp") || deny "cannot resolve ${fp:0:200}"
    case $abs in
      "$sroot"/*/*) ;;
      *) deny "$tool outside the spike worktrees ($sroot): ${fp:0:200}" ;;
    esac
    rel=${abs#"$sroot"/}
    wt=$sroot/${rel%%/*}
    inner=${rel#*/}
    if [ ! -d "$wt" ] || [ -L "$wt" ] || [ ! -f "$wt/.git" ]; then deny "not inside an existing spike worktree: ${fp:0:200}"; fi
    case "/$inner/" in
      /.git/*) deny "the worktree's .git file is not writable" ;;
    esac
    # Only a worktree of the session's own repository.
    sess=$(printf '%s' "$payload" | jq -r 'if (.cwd | type) == "string" then .cwd else empty end' 2>/dev/null) || sess=""
    [ -n "$sess" ] || sess=${CLAUDE_PROJECT_DIR:-$PWD}
    common=$(git -C "$sess" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) \
      || deny "the session directory is not in a git repository: ${sess:0:200}"
    common=$(canon "$common") || deny "cannot resolve the session's git directory"
    gitline=$(head -n 1 -- "$wt/.git" 2>/dev/null) || deny "cannot read $wt/.git"
    case $gitline in
      'gitdir: '/*) ;;
      *) deny "not a git worktree: $wt" ;;
    esac
    gd=$(canon "${gitline#gitdir: }") || deny "cannot resolve the gitdir of $wt"
    case $gd in
      "$common"/worktrees/?*) ;;
      *) deny "$wt is a spike worktree of another repository" ;;
    esac
    allow
    ;;

  Bash)
    cmd=$(printf '%s' "$payload" | jq -r 'if (.tool_input.command | type) == "string" then .tool_input.command else empty end' 2>/dev/null) \
      || deny "unreadable hook payload"
    [ -n "$cmd" ] || deny "no Bash command in the hook payload"
    case $cmd in
      *$'\n'*|*$'\r'*) deny "multi-line command" ;;
    esac
    case $cmd in
      *[';&|`$<>(){}*?~!']*|*'['*|*']'*) deny "shell metacharacter in the command: ${cmd:0:200}" ;;
    esac
    word='([A-Za-z0-9_./:+@,=%-]|\\[[:print:]])+'
    id='[A-Za-z0-9-]+'
    re="^(${word}) spike exec ${id} ${id} -- [^ ].*\$"
    [[ $cmd =~ $re ]] || deny "command not allowed (only <plan.sh> spike exec <plan> <id> -- <command>): ${cmd:0:200}"
    prog=${BASH_REMATCH[1]}
    prog=$(printf '%s' "$prog" | sed 's/\\\(.\)/\1/g')
    case $prog in
      /*) ;;
      *) deny "plan.sh path is not absolute: ${prog:0:200}" ;;
    esac
    here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || deny "cannot resolve the guard's directory"
    [ -f "$here/plan.sh" ] || deny "no plan.sh next to the guard ($here/plan.sh)"
    [ -f "$prog" ] || deny "plan.sh path does not exist: ${prog:0:200}"
    pdir=$(cd -- "$(dirname -- "$prog")" 2>/dev/null && pwd -P) || deny "cannot resolve ${prog:0:200}"
    [ "$pdir/$(basename -- "$prog")" = "$here/plan.sh" ] || deny "not the installed plan.sh ($here/plan.sh): ${prog:0:200}"
    allow
    ;;

  *) deny "tool $tool is not allowed" ;;
esac
