#!/usr/bin/env bash
# tmux-opsx installer — macOS and Linux.
#
# Installs:
#   1. the OpenSpec CLI            (npm -g @fission-ai/openspec)
#   2. OpenSpec skills + /opsx:*   -> global dirs for Claude / Cursor / Codex / OpenCode / Gemini
#      (openspec-propose, openspec-apply-change, … plus slash commands;
#       Codex reads them from ~/.agents/skills and $CODEX_HOME/skills)
#   3. Graphify CLI + /graphify    -> global dirs for Claude / Cursor / Codex / OpenCode / Gemini
#                                   -> ~/.agents/skills/graphify/
#      graphify's always-on wiring goes global too, never into the checkout:
#                                   -> ~/.claude/CLAUDE.md (graphify writes this itself)
#                                   -> marked block in ~/.gemini/GEMINI.md
#                                   -> BeforeTool hook in ~/.gemini/settings.json
#                                   -> ~/.config/opencode/plugins/graphify.js (auto-loaded)
#   4. ops-applier + ops-qa + ops-reviewer + ops-security + ops-eval (+ ops-researcher, see 8f)
#                                   -> ~/.claude/agents/opsx-{applier,qa,reviewer,security,eval}.md
#                                   -> ~/.cursor/agents/opsx-{applier,qa,reviewer,security,eval}.md
#                                   -> ~/.codex/agents/ops-{applier,qa,reviewer,security,eval}.toml
#                                   -> ~/.config/opencode/agents/ops-{applier,qa,reviewer,security,eval}.md
#                                   -> ~/.gemini/agents/opsx-{applier,qa,reviewer,security,eval}.md
#      + ops-pr-monitor (Claude Code only, the /opsx-pr background watcher)
#                                   -> ~/.claude/agents/opsx-pr-monitor.md
#      Claude Code, Cursor and OpenCode files get their frontmatter `model:` from
#      agents/models.conf merged with ~/.config/tmux-opsx/models.conf (never
#      written here); a model the CLI does not accept warns and becomes inherit.
#   5. the /opsx-run skill         -> ~/.claude/skills/opsx-run/
#                                   -> ~/.cursor/skills/opsx-run/
#                                   -> ~/.agents/skills/opsx-run/   (Codex / Agent Skills)
#                                   -> ~/.codex/skills/opsx-run/    (Codex home)
#                                   -> ~/.config/opencode/skills/opsx-run/  (OpenCode)
#                                   -> ~/.gemini/skills/opsx-run/  (Gemini CLI)
#      (opsx-window.sh + opsx-merge.sh + opsx-land.sh + opsx-eval.sh + opsx-preview.sh
#       + opsx-dev.sh + opsx-sessions.sh + models.conf)
#      + opsx-coverage.sh (diff coverage for ops-reviewer)
#   6. browser-use MCP             -> ~/.gemini/settings.json
#                                   -> ~/.codex/config.toml
#                                   -> ~/.config/opencode/opencode.json{,c}
#   7. the memory skill + store    -> ~/.claude/skills/memory/
#                                   -> ~/.cursor/skills/memory/
#                                   -> ~/.agents/skills/memory/
#                                   -> ~/.codex/skills/memory/
#                                   -> ~/.config/opencode/skills/memory/
#                                   -> ~/.gemini/skills/memory/
#                                   -> ~/.agents/memory/ (shared store, created once)
#                                   -> marked block in CLAUDE.md / ~/.codex/AGENTS.md /
#                                      ~/.config/opencode/AGENTS.md / ~/.gemini/GEMINI.md
#                                   -> one-time import of existing Claude Code memories
#   7b. the learn skill            -> ~/.claude/skills/learn/  (and the other five
#                                      skill dirs, like memory; learn.sh)
#                                   -> marked learn block in the same files as memory
#      Learned skills live in each project's .opsx/skills/, never touched here.
#   8. the /fork skill             -> ~/.claude/skills/fork/
#                                   -> ~/.cursor/skills/fork/
#                                   -> ~/.agents/skills/fork/
#                                   -> ~/.codex/skills/fork/
#                                   -> ~/.config/opencode/skills/fork/
#                                   -> ~/.gemini/skills/fork/
#      (fork.sh; fork state lives in ~/.local/state/agent-forks/, never touched here)
#      the /explain skill          -> ~/.claude/skills/explain/  (and the other five
#                                      skill dirs, like /fork; explain.sh; pages live in
#                                      ~/.local/state/agent-forks/explain/, never touched here)
#      the /opsx-review skill      -> ~/.claude/skills/opsx-review/  (and the other five
#                                      skill dirs, like /fork; opsx-review.sh)
#      the /opsx-pr skill          -> ~/.claude/skills/opsx-pr/  (and the other five
#                                      skill dirs, like /fork; pr.sh; PR state lives in
#                                      ~/.local/state/tmux-opsx/pr/, never touched here)
#      the /opsx-task skill        -> ~/.claude/skills/opsx-task/  (and the other five
#                                      skill dirs, like /fork; opsx-task.sh; briefs live
#                                      in each repo's git-ignored .opsx/tasks/, never touched here)
#   8f. /opsx-answer, /opsx-challenge, /opsx-settle unless --skip-questions:
#                                   -> ~/.claude/skills/opsx-{questions,answer,challenge,settle}/
#                                      (and the other five skill dirs, like /fork;
#                                      opsx-questions holds questions.sh + reference.md;
#                                      runs live in each repo's git-ignored .opsx/questions/)
#      + ops-researcher, read-only on every CLI (model: inherit, not in models.conf)
#                                   -> ~/.claude/agents/opsx-researcher.md (Read, Glob, Grep,
#                                      WebSearch, WebFetch only; a PreToolUse hook runs
#                                      opsx-questions/webfetch-guard.sh on every WebFetch)
#                                   -> ~/.cursor/agents/opsx-researcher.md (readonly: true)
#                                   -> ~/.codex/agents/ops-researcher.toml (shell, apps,
#                                      plugins, memories off; Codex cannot make an agent file read-only)
#                                   -> ~/.config/opencode/agents/ops-researcher.md (edit, bash,
#                                      task, todowrite: deny)
#                                   -> ~/.gemini/agents/opsx-researcher.md (read and web tools only)
#   8g. /opsx-plan and /opsx-spike unless --skip-plan:
#                                   -> ~/.claude/skills/opsx-spike/SKILL.md  (and the other five
#                                      skill dirs: the standalone spike skill, next to opsx-plan/
#                                      because it calls opsx-plan/plan.sh)
#                                   -> ~/.claude/skills/opsx-plan/  (and the other five skill
#                                      dirs; plan.sh, plan-page.py, spike-guard.sh, spike-sandbox.py, page-template.md (explain's page template, copied even with --skip-explain); plans live in each repo's
#                                      git-ignored .opsx/plans/, spike worktrees in
#                                      ~/.local/state/tmux-opsx/spikes/, plan pages in ~/.local/state/tmux-opsx/plans/, never touched here)
#      + ops-spike (one approved proof of concept per spike, model: claude.spike)
#                                   -> ~/.claude/agents/opsx-spike.md (a PreToolUse hook runs
#                                      opsx-plan/spike-guard.sh on Write, Edit and Bash)
#                                   -> ~/.cursor/agents/opsx-spike.md (no hook on Cursor)
#                                   -> ~/.config/opencode/agents/ops-spike.md (bash: only
#                                      plan.sh spike exec)
#                                      (none for Codex and Gemini: the parent runs the spike)
#   9. the /expose skill + proxy   ONLY with --expose-domain <domain>:
#                                   -> ~/.claude/skills/expose/  (and the other five
#                                      skill dirs, like /fork; expose.sh)
#                                   -> ~/.config/tmux-opsx/expose.env (domain + Cloudflare
#                                      token, mode 600, never backed up)
#                                   -> ~/.config/tmux-opsx/caddy.json (*.<domain> on :443,
#                                      wildcard cert via DNS-01, admin API on a unix socket)
#                                   -> ~/.config/tmux-opsx/tmux-opsx-caddy.service (Linux)
#                                   -> ~/.local/share/tmux-opsx/bin/caddy (with caddy-dns/cloudflare)
#      The token comes from $CLOUDFLARE_API_TOKEN or a hidden prompt, never from a
#      flag. On Linux it installs, enables and starts the systemd unit itself:
#      directly as root, else through sudo (passwordless, or asking for the
#      password in a terminal); without either, or with OPSX_EXPOSE_NO_SUDO=1,
#      it prints the one command to run. DNS is never changed — add a DNS-only
#      *.<domain> record pointing at this host yourself.
#   9b. push notifications (OpenBot) unless --skip-notify:
#                                   -> opsx-notify.sh in every opsx-run skill dir (item 5)
#                                   -> Stop, Notification (permission_prompt) and PreToolUse
#                                      (AskUserQuestion) hooks merged into ~/.claude/settings.json
#                                      (.bak first; replaced on a rerun, never duplicated)
#      and, with --with-openbot or when OpenBot is already here (the openbot
#      command, or ~/.config/OpenBot/automation):
#                                   -> ~/.config/tmux-opsx/openbot.env (OPENBOT_AGENT=opsx,
#                                      mode 600, no secret; kept on a rerun)
#                                   -> ~/.config/systemd/user/tmux-opsx-notify-listen.service
#                                      (user unit: opsx-notify.sh listen; Linux)
#      With --with-openbot (opt-in; Linux with systemd, Ubuntu 24.04 or 26.04)
#      it also installs the OpenBot server when `openbot` is not on PATH (or
#      with --upgrade-openbot): OpenBot's scripts/install-server.sh from a
#      commit pinned here, checked against a pinned sha256 (or
#      $OPSX_OPENBOT_INSTALLER), run as `bash <file> --user <you>` directly as
#      root, else through sudo (passwordless, or asking in a terminal), else
#      printed. Then `openbot login` (in a terminal, else printed), the steps
#      only the OpenBot app can do, and a reachability check. Without the flag
#      OpenBot is never installed, signed in or run through sudo. On macOS it
#      names the desktop app instead. An earlier ntfy setup (ntfy-server.yml,
#      tmux-opsx-ntfy.service, the opsx-ntfy route, the ntfy binary, NTFY_* keys
#      in notify.env) is removed on every run; the system unit's disable
#      command and the kept ~/.local/state/tmux-opsx/ntfy/ are printed.
#   9c. the opsx-guide skill (tmux-opsx explained to OpenBot and other agents)
#                                   -> ~/.agents/skills/opsx-guide/ (SKILL.md, reference.md, tools.md)
#                                   -> ~/.claude/skills/opsx-guide/
#  10. the opsx command + /opsx-init skill
#                                   -> ~/.local/bin/opsx  (or ~/bin when only that is on PATH)
#                                   -> ~/.claude/skills/opsx-init/  (and the other five
#                                      skill dirs, like /fork; opsx-init.sh)
#      `opsx init` sets up a repo (OpenSpec, config context skeleton, graphify
#      ignore, .opsx/dev.yaml); it only ever writes inside the repo it runs in.
#  11. session restore (Claude Code) unless --skip-restore:
#                                   -> SessionStart hook in ~/.claude/settings.json
#                                      (opsx-sessions.sh hook, matcher startup|resume|clear)
#                                   -> marked block in ~/.tmux.conf above the tpm `run`
#                                      line: @resurrect-hook-post-save-all /
#                                      @resurrect-hook-post-restore-all running
#                                      `<opsx> sessions save|restore` (absolute path; with
#                                      --skip-init `bash <skill>/opsx-sessions.sh save|restore`)
#      The block is only written when the file loads tmux-resurrect and sets
#      neither hook option itself; otherwise the lines are printed. With
#      --restore-at-boot the block also sets @continuum-boot 'on' (kept on later
#      installs) and lingering is checked: the `sudo loginctl enable-linger`
#      command is printed, never run. State: ~/.local/state/tmux-opsx/sessions/,
#      never touched here.
#
# Window CLIs: Claude Code (claude), Cursor CLI (agent), Codex CLI (codex),
# OpenCode (opencode), and Gemini CLI (gemini). At least one must be on PATH.
#
# Usage: ./install.sh [options]
#   --prefix <dir>     Claude config dir (default: ~/.claude, or $CLAUDE_CONFIG_DIR)
#   --skip-openspec    Don't install/upgrade the OpenSpec CLI
#   --skip-graphify    Don't verify/install Graphify or copy its global skill
#   --skip-commands    Don't install global OpenSpec skills / /opsx:* commands
#   --skip-mcp         Don't install the browser-use MCP server
#   --skip-memory      Don't install the memory skill, instruction blocks, store, or import
#   --skip-learn       Don't install the learn skill or its instruction block
#   --skip-fork        Don't install the /fork skill
#   --skip-explain     Don't install the /explain skill
#   --skip-review      Don't install the /opsx-review skill
#   --skip-pr          Don't install the /opsx-pr skill
#   --skip-task        Don't install the /opsx-task skill
#   --skip-questions   Don't install /opsx-answer, /opsx-challenge, /opsx-settle or ops-researcher
#   --skip-plan        Don't install /opsx-plan, /opsx-spike or ops-spike
#   --skip-init        Don't install the opsx command or the /opsx-init skill
#   --skip-restore     Don't install the session restore hook or the ~/.tmux.conf block
#   --restore-at-boot  Also start tmux (and the restore) at system start through
#                      tmux-continuum's @continuum-boot (see item 11)
#   --skip-notify      Don't install push notifications (opsx-notify.sh, the Claude Code
#                      hooks, openbot.env's listener unit); removes them on a rerun
#   --with-openbot     Also install the OpenBot server (Linux with systemd) from its
#                      pinned, sha256-checked install-server.sh, sign it in, and print
#                      the app steps (see item 9b). Not with --skip-notify
#   --upgrade-openbot  Reinstall the OpenBot server at the pinned installer (implies
#                      --with-openbot)
#   --expose-domain <d>  Set up /expose: publish local ports at https://<name>--<project>.<d>
#                      (opt-in; needs $CLOUDFLARE_API_TOKEN or a prompt, see item 9).
#                      Use a domain that serves nothing else: the login cookie
#                      is sent to every host under it
#   --no-backup        Overwrite existing files without keeping a .bak copy
#   --uninstall        Remove everything this script installs (except the CLI)
#   -h, --help         Show this help
#
# Run as your normal user — sudo is not needed. If openspec is already installed
# under /usr/local but that prefix is not writable, the upgrade is skipped and
# the skill files are still installed. Running as root is fine when root is the
# login user (e.g. a VPS); files then go under /root. `sudo ./install.sh` from a
# normal user installs into that user's home, not /root.

set -uo pipefail

EXPLICIT_PREFIX=0
SKIP_OPENSPEC=0
SKIP_GRAPHIFY=0
SKIP_COMMANDS=0
SKIP_MCP=0
SKIP_MEMORY=0
SKIP_LEARN=0
SKIP_FORK=0
SKIP_EXPLAIN=0
SKIP_REVIEW=0
SKIP_PR=0
SKIP_TASK=0
SKIP_QUESTIONS=0
SKIP_PLAN=0
SKIP_INIT=0
SKIP_RESTORE=0
RESTORE_AT_BOOT=0
SKIP_NOTIFY=0
WITH_OPENBOT=0
UPGRADE_OPENBOT=0
EXPOSE_DOMAIN=""
BACKUP=1
UNINSTALL=0
NPM_PKG="@fission-ai/openspec"

# ---------- output helpers ----------
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; D=$'\033[2m'; N=$'\033[0m'
else
  B=""; G=""; Y=""; R=""; D=""; N=""
fi
info() { printf '%s\n' "$*"; }
step() { printf '%s==>%s %s%s%s\n' "$B" "$N" "$B" "$*" "$N"; }
ok()   { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
note() { printf '    %s%s%s\n' "$D" "$*" "$N"; }
die()  { printf '%serror:%s %s\n' "$R" "$N" "$*" >&2; exit 1; }

usage() { awk 'NR>1 && /^#/ { sub(/^# ?/,""); print; next } NR>1 { exit }' "$0"; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --prefix)        PREFIX=${2:?--prefix needs a directory}; EXPLICIT_PREFIX=1; shift 2 ;;
    --skip-openspec) SKIP_OPENSPEC=1; shift ;;
    --skip-graphify) SKIP_GRAPHIFY=1; shift ;;
    --skip-commands) SKIP_COMMANDS=1; shift ;;
    --skip-mcp)      SKIP_MCP=1; shift ;;
    --skip-memory)   SKIP_MEMORY=1; shift ;;
    --skip-learn)    SKIP_LEARN=1; shift ;;
    --skip-fork)     SKIP_FORK=1; shift ;;
    --skip-explain)  SKIP_EXPLAIN=1; shift ;;
    --skip-review)   SKIP_REVIEW=1; shift ;;
    --skip-pr)       SKIP_PR=1; shift ;;
    --skip-task)     SKIP_TASK=1; shift ;;
    --skip-questions) SKIP_QUESTIONS=1; shift ;;
    --skip-plan)     SKIP_PLAN=1; shift ;;
    --skip-init)     SKIP_INIT=1; shift ;;
    --skip-restore)  SKIP_RESTORE=1; shift ;;
    --restore-at-boot) RESTORE_AT_BOOT=1; shift ;;
    --skip-notify)   SKIP_NOTIFY=1; shift ;;
    --with-openbot)  WITH_OPENBOT=1; shift ;;
    --upgrade-openbot) WITH_OPENBOT=1; UPGRADE_OPENBOT=1; shift ;;
    --expose-domain) [ $# -ge 2 ] || die "--expose-domain needs a domain"
                     EXPOSE_DOMAIN=$2; [ -n "$EXPOSE_DOMAIN" ] || die "--expose-domain needs a domain"; shift 2 ;;
    --expose-domain=*) EXPOSE_DOMAIN=${1#--expose-domain=}; [ -n "$EXPOSE_DOMAIN" ] || die "--expose-domain needs a domain"; shift ;;
    --no-backup)     BACKUP=0; shift ;;
    --uninstall)     UNINSTALL=1; shift ;;
    -h|--help)       usage ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
done

if [ "$WITH_OPENBOT" -eq 1 ] && [ "$SKIP_NOTIFY" -eq 1 ]; then
  printf '%serror:%s --with-openbot (or --upgrade-openbot) and --skip-notify cannot be combined: OpenBot is the phone channel of the notifications\n' "$R" "$N" >&2
  exit 2
fi

# --expose-domain: strip a leading '*.', lowercase, then require a DNS name of
# at least two labels. Checked here, before anything is installed.
if [ -n "$EXPOSE_DOMAIN" ]; then
  EXPOSE_DOMAIN_ARG=$EXPOSE_DOMAIN
  EXPOSE_DOMAIN=${EXPOSE_DOMAIN#\*.}
  EXPOSE_DOMAIN=${EXPOSE_DOMAIN%.}
  EXPOSE_DOMAIN=$(printf '%s' "$EXPOSE_DOMAIN" | LC_ALL=C tr 'A-Z' 'a-z')
  if ! [[ "$EXPOSE_DOMAIN" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]] \
     || [ "${#EXPOSE_DOMAIN}" -gt 200 ]; then
    die "invalid --expose-domain '$EXPOSE_DOMAIN_ARG': use a DNS name like dev.example.com (labels of a-z, 0-9 and '-', not starting or ending with '-')"
  fi
fi

# Skill files belong in the invoking user's home. sudo drops ~/.local/bin from
# PATH and sets HOME=/root, which makes both the prefix and CLI checks wrong.
# When a normal user ran `sudo ./install.sh`, install into that user's home.
# When root is the real login (common on a VPS), /root is the right home.
if [ "$(id -u)" -eq 0 ]; then
  if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    REAL_HOME=$(getent passwd "$SUDO_USER" 2>/dev/null | cut -d: -f6)
    REAL_HOME=${REAL_HOME:-/home/$SUDO_USER}
    export HOME="$REAL_HOME"
    for d in "$HOME/.local/bin" "$HOME/bin"; do
      [ -d "$d" ] && PATH="$d:$PATH"
    done
    export PATH
    note "running under sudo — installing into $SUDO_USER's home ($HOME)"
  else
    HOME=${HOME:-/root}
    export HOME
    for d in "$HOME/.local/bin" "$HOME/bin"; do
      [ -d "$d" ] && case ":$PATH:" in *":$d:"*) ;; *) PATH="$d:$PATH" ;; esac
    done
    export PATH
    note "running as root — installing into $HOME"
  fi
fi

if [ "$EXPLICIT_PREFIX" -eq 1 ]; then
  :
elif [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
  PREFIX=$CLAUDE_CONFIG_DIR
else
  PREFIX=$HOME/.claude
fi

run_as_owner() {
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    sudo -u "$SUDO_USER" -H "$@"
  else
    "$@"
  fi
}

# Resolve this script's directory without readlink -f (absent on stock macOS).
SRC=$(cd -- "$(dirname -- "$0")" && pwd)

OS=$(uname -s)
case "$OS" in
  Darwin) PLATFORM="macOS" ;;
  Linux)  PLATFORM="Linux" ;;
  *) die "unsupported platform: $OS (this installer supports macOS and Linux)" ;;
esac

have() { command -v "$1" >/dev/null 2>&1; }

npm_global_prefix() {
  run_as_owner npm config get prefix 2>/dev/null | tr -d '\r\n'
}

npm_prefix_writable() {
  local p
  p=$(npm_global_prefix)
  [ -n "$p" ] && [ -w "$p" ]
}

# Install or upgrade openspec. Never requires sudo for the skill files themselves;
# only the npm global prefix may need elevated permissions to upgrade.
install_openspec() {
  local user_local=$HOME/.local

  if run_as_owner npm install -g "$NPM_PKG" >/dev/null 2>&1; then
    ok "openspec $(openspec --version 2>/dev/null) ($(command -v openspec))"
    return 0
  fi

  # Global prefix not writable — very common when npm uses /usr/local.
  if have openspec; then
    ok "openspec $(openspec --version 2>/dev/null) ($(command -v openspec))"
    warn "skipped upgrade — npm prefix $(npm_global_prefix) is not writable by $(id -un)"
    note "to upgrade later: sudo npm install -g $NPM_PKG"
    note "or move npm to your home: npm config set prefix ~/.local && npm install -g $NPM_PKG"
    return 0
  fi

  # Not on PATH yet — install under ~/.local without touching /usr/local.
  mkdir -p "$user_local/bin" "$user_local/lib/node_modules"
  if run_as_owner npm install --prefix "$user_local" -g "$NPM_PKG" >/dev/null 2>&1; then
    export PATH="$user_local/bin:$PATH"
    ok "openspec $(openspec --version 2>/dev/null) ($user_local/bin/openspec)"
    note "installed under ~/.local — add to your shell profile if needed:"
    note "  export PATH=\"\$HOME/.local/bin:\$PATH\""
    return 0
  fi

  warn "could not install $NPM_PKG"
  note "try: sudo npm install -g $NPM_PKG"
  note "or:  npm config set prefix ~/.local && npm install -g $NPM_PKG"
  return 1
}

graphify_version() {
  graphify --version 2>/dev/null | awk '{print $NF; exit}'
}

# Verify graphify is on PATH, or install it (uv tool / pipx / pip --user).
install_graphify_cli() {
  local user_local=$HOME/.local
  export PATH="$user_local/bin:$PATH"

  if have graphify; then
    ok "graphify $(graphify_version) ($(command -v graphify))"
    return 0
  fi

  if have uv; then
    note "installing graphifyy with uv tool"
    if run_as_owner uv tool install graphifyy >/dev/null 2>&1; then
      hash -r 2>/dev/null || true
      if have graphify; then
        ok "graphify $(graphify_version) ($(command -v graphify))"
        return 0
      fi
    fi
  fi

  if have pipx; then
    note "installing graphifyy with pipx"
    if run_as_owner pipx install graphifyy >/dev/null 2>&1; then
      hash -r 2>/dev/null || true
      if have graphify; then
        ok "graphify $(graphify_version) ($(command -v graphify))"
        return 0
      fi
    fi
  fi

  if have python3; then
    note "installing graphifyy with pip --user"
    if run_as_owner python3 -m pip install --user graphifyy >/dev/null 2>&1 \
       || run_as_owner python3 -m pip install --user graphifyy --break-system-packages >/dev/null 2>&1; then
      hash -r 2>/dev/null || true
      if have graphify; then
        ok "graphify $(graphify_version) ($(command -v graphify))"
        return 0
      fi
    fi
  fi

  warn "could not install graphify"
  note "try: uv tool install graphifyy"
  note "or:  pipx install graphifyy"
  return 1
}

# Copy a graphify skill tree (SKILL.md + references/) into a global skills dir.
copy_graphify_skill_tree() {
  local src=$1 dest=$2 label=$3
  local f
  [ -d "$src" ] || return 1
  [ -f "$src/SKILL.md" ] || return 1
  mkdir -p "$dest" || die "cannot create $dest"
  install_file "$src/SKILL.md" "$dest/SKILL.md"
  [ -f "$src/.graphify_version" ] && install_file "$src/.graphify_version" "$dest/.graphify_version"
  if [ -d "$src/references" ]; then
    mkdir -p "$dest/references"
    for f in "$src/references"/*; do
      [ -f "$f" ] || continue
      install_file "$f" "$dest/references/$(basename "$f")"
    done
  fi
  ok "/graphify -> $dest ($label)"
}

# Merge the Gemini BeforeTool hook graphify generated (in $src_settings) into
# the global ~/.gemini/settings.json, replacing any earlier graphify hook.
upsert_gemini_graphify_hook() {
  local src_settings=$1 dest=$2
  have python3 || return 1
  [ -f "$src_settings" ] || return 1
  mkdir -p "$(dirname "$dest")" || return 1
  HOOK_SRC=$src_settings HOOK_DEST=$dest python3 <<'PYHOOK' || return 1
import json, os, re

src = os.environ["HOOK_SRC"]
dest = os.environ["HOOK_DEST"]

def load(path):
    if not os.path.isfile(path):
        return {}
    raw = open(path, encoding="utf-8-sig").read()
    raw = re.sub(r"/\*.*?\*/", "", raw, flags=re.S)
    raw = re.sub(r"(?m)^\s*//.*?$", "", raw)
    obj = json.loads(raw) if raw.strip() else {}
    return obj if isinstance(obj, dict) else {}

src_hooks = load(src).get("hooks", {})
new_hooks = [h for h in src_hooks.get("BeforeTool", []) if "graphify" in json.dumps(h)]
if not new_hooks:
    raise SystemExit("no graphify BeforeTool hook in " + src)

obj = load(dest)
hooks = obj.setdefault("hooks", {})
if not isinstance(hooks, dict):
    hooks = {}
    obj["hooks"] = hooks
before = hooks.get("BeforeTool", [])
if not isinstance(before, list):
    before = []
hooks["BeforeTool"] = [h for h in before if "graphify" not in json.dumps(h)] + new_hooks

with open(dest + ".tmp", "w", encoding="utf-8") as f:
    json.dump(obj, f, indent=2)
    f.write("\n")
PYHOOK
  replace_if_changed "$dest"
}

# Move $dest.tmp over $dest, keeping a timestamped backup, unless identical.
# Sets REPLACED=1 when $dest was changed or created, 0 when it was identical.
replace_if_changed() {
  local dest=$1
  REPLACED=0
  if [ -f "$dest" ] && cmp -s "$dest" "$dest.tmp"; then
    rm -f "$dest.tmp"
    return 0
  fi
  REPLACED=1
  if [ -e "$dest" ] && [ "$BACKUP" -eq 1 ]; then
    cp "$dest" "$dest.bak.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true
  fi
  mv "$dest.tmp" "$dest" || die "cannot write $dest"
}

# Drop graphify's BeforeTool hook from the global Gemini settings.
remove_gemini_graphify_hook() {
  local dest=$1
  [ -f "$dest" ] || return 0
  grep -q 'graphify' "$dest" 2>/dev/null || return 0
  have python3 || return 1
  HOOK_DEST=$dest python3 <<'PYHOOK' || return 1
import json, os, re

dest = os.environ["HOOK_DEST"]
raw = open(dest, encoding="utf-8-sig").read()
raw = re.sub(r"/\*.*?\*/", "", raw, flags=re.S)
raw = re.sub(r"(?m)^\s*//.*?$", "", raw)
obj = json.loads(raw) if raw.strip() else {}
hooks = obj.get("hooks")
if isinstance(hooks, dict) and isinstance(hooks.get("BeforeTool"), list):
    hooks["BeforeTool"] = [h for h in hooks["BeforeTool"] if "graphify" not in json.dumps(h)]
    if not hooks["BeforeTool"]:
        del hooks["BeforeTool"]
    if not hooks:
        del obj["hooks"]
with open(dest + ".tmp", "w", encoding="utf-8") as f:
    json.dump(obj, f, indent=2)
    f.write("\n")
PYHOOK
  replace_if_changed "$dest"
  ok "removed graphify hook from $(printf '%s' "$dest" | sed "s|$HOME|~|")"
}

# graphify's Gemini install writes its always-on section to ./GEMINI.md and its
# hook to ./.gemini/settings.json — project files. Lift both out of the scratch
# dir into the global Gemini config so every project gets them.
install_graphify_gemini_globals() {
  local scratch=$1 blockfile
  if [ -f "$scratch/GEMINI.md" ]; then
    blockfile=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
    {
      printf '%s\n' "$GRAPHIFY_BLOCK_START"
      cat "$scratch/GEMINI.md"
      [ -n "$(tail -c1 "$scratch/GEMINI.md")" ] && printf '\n'
      printf '%s\n' "$GRAPHIFY_BLOCK_END"
    } > "$blockfile"
    upsert_block_file "$GEMINI_MD" "$GRAPHIFY_BLOCK_START" "$GRAPHIFY_BLOCK_END" "$blockfile"
    rm -f "$blockfile"
    ok "graphify section -> $(printf '%s' "$GEMINI_MD" | sed "s|$HOME|~|") (Gemini CLI)"
  else
    warn "graphify did not generate a GEMINI.md section"
  fi
  if upsert_gemini_graphify_hook "$scratch/.gemini/settings.json" "$GEMINI_SETTINGS"; then
    ok "graphify BeforeTool hook -> $(printf '%s' "$GEMINI_SETTINGS" | sed "s|$HOME|~|") (Gemini CLI)"
  else
    warn "could not add graphify's BeforeTool hook to $GEMINI_SETTINGS"
  fi
}

# graphify's OpenCode install writes ./.opencode/plugins/graphify.js and
# registers it in ./.opencode/opencode.json — project files. OpenCode auto-loads
# ~/.config/opencode/plugins/*.js, so the global copy needs no config entry.
install_graphify_opencode_globals() {
  local scratch=$1
  if [ -f "$scratch/.opencode/plugins/graphify.js" ]; then
    install_file "$scratch/.opencode/plugins/graphify.js" "$OPENCODE_GRAPHIFY_PLUGIN"
    ok "graphify plugin -> $(printf '%s' "$OPENCODE_GRAPHIFY_PLUGIN" | sed "s|$HOME|~|") (OpenCode, auto-loaded)"
  else
    warn "graphify did not generate an OpenCode plugin"
  fi
}

# Install Graphify's packaged skill globally for Claude, Codex, OpenCode, Agent
# Skills and Gemini. The skill files already go to each CLI's global skills dir,
# but graphify drops its Gemini/OpenCode always-on wiring into the *current
# directory*, so run it from a scratch dir (nothing lands in the checkout) and
# move that wiring into the global config dirs afterwards. Cursor has no global
# `graphify install --platform cursor` (that writes a project rule), so copy the
# Claude skill tree into ~/.cursor/skills/graphify.
install_graphify_skills() {
  local p scratch
  [ -n "${CLAUDE_CONFIG_DIR:-}" ] || [ "$PREFIX" = "$HOME/.claude" ] || export CLAUDE_CONFIG_DIR=$PREFIX

  scratch=$(mktemp -d 2>/dev/null || mktemp -d -t tmuxopsx)
  [ -n "$scratch" ] && [ -d "$scratch" ] || die "could not create a temp directory"
  for p in claude codex opencode agents gemini; do
    if (cd "$scratch" && graphify install --platform "$p" >/dev/null 2>&1); then
      ok "graphify install --platform $p"
    else
      warn "graphify install --platform $p failed"
      rm -rf "$scratch"
      return 1
    fi
  done
  install_graphify_gemini_globals "$scratch"
  install_graphify_opencode_globals "$scratch"
  rm -rf "$scratch"

  copy_graphify_skill_tree "$PREFIX/skills/graphify" "$HOME/.cursor/skills/graphify" "Cursor CLI" \
    || copy_graphify_skill_tree "$HOME/.claude/skills/graphify" "$HOME/.cursor/skills/graphify" "Cursor CLI" \
    || warn "could not copy graphify skill into ~/.cursor/skills/graphify"
}

remove_graphify_skill() {
  local dest=$1 label=$2
  if [ -d "$dest" ]; then
    rm -rf "$dest"
    ok "removed $dest ($label)"
  fi
}

# Copy a file, keeping a timestamped backup of anything it replaces.
install_file() {
  local src=$1 dest=$2
  mkdir -p "$(dirname "$dest")" || die "cannot create $(dirname "$dest")"
  if [ -e "$dest" ] && [ "$BACKUP" -eq 1 ]; then
    if ! cmp -s "$src" "$dest"; then
      local bak
      bak="$dest.bak.$(date +%Y%m%d%H%M%S)"
      cp "$dest" "$bak" || die "cannot back up $dest"
      note "backed up existing $(basename "$dest") -> $(basename "$bak")"
    fi
  fi
  cp "$src" "$dest" || die "cannot write $dest"
}

CURSOR_AGENTS_DIR=$HOME/.cursor/agents
CURSOR_SKILLS_DIR=$HOME/.cursor/skills/opsx-run
CURSOR_COMMANDS_DIR=$HOME/.cursor/commands
CODEX_HOME_DIR=${CODEX_HOME:-$HOME/.codex}
CODEX_AGENTS_DIR=$CODEX_HOME_DIR/agents
CODEX_SKILLS_DIR=$CODEX_HOME_DIR/skills/opsx-run
CODEX_OPENSPEC_SKILLS_DIR=$CODEX_HOME_DIR/skills
AGENTS_SKILLS_DIR=$HOME/.agents/skills/opsx-run
AGENTS_OPENSPEC_SKILLS_DIR=$HOME/.agents/skills
OPENCODE_CONFIG_DIR=${OPENCODE_CONFIG_DIR:-$HOME/.config/opencode}
OPENCODE_AGENTS_DIR=$OPENCODE_CONFIG_DIR/agents
OPENCODE_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/opsx-run
OPENCODE_OPENSPEC_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills
OPENCODE_COMMANDS_DIR=$OPENCODE_CONFIG_DIR/commands
GEMINI_HOME_DIR=${GEMINI_HOME:-$HOME/.gemini}
GEMINI_AGENTS_DIR=$GEMINI_HOME_DIR/agents
GEMINI_SKILLS_DIR=$GEMINI_HOME_DIR/skills/opsx-run
GEMINI_OPENSPEC_SKILLS_DIR=$GEMINI_HOME_DIR/skills
GEMINI_COMMANDS_DIR=$GEMINI_HOME_DIR/commands
GEMINI_SETTINGS=$GEMINI_HOME_DIR/settings.json
CODEX_CONFIG=$CODEX_HOME_DIR/config.toml
CURSOR_MEMORY_SKILLS_DIR=$HOME/.cursor/skills/memory
CODEX_MEMORY_SKILLS_DIR=$CODEX_HOME_DIR/skills/memory
AGENTS_MEMORY_SKILLS_DIR=$HOME/.agents/skills/memory
OPENCODE_MEMORY_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/memory
GEMINI_MEMORY_SKILLS_DIR=$GEMINI_HOME_DIR/skills/memory
MEMORY_STORE_DIR=$HOME/.agents/memory
CURSOR_LEARN_SKILLS_DIR=$HOME/.cursor/skills/learn
CODEX_LEARN_SKILLS_DIR=$CODEX_HOME_DIR/skills/learn
AGENTS_LEARN_SKILLS_DIR=$HOME/.agents/skills/learn
OPENCODE_LEARN_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/learn
GEMINI_LEARN_SKILLS_DIR=$GEMINI_HOME_DIR/skills/learn
CURSOR_FORK_SKILLS_DIR=$HOME/.cursor/skills/fork
CODEX_FORK_SKILLS_DIR=$CODEX_HOME_DIR/skills/fork
AGENTS_FORK_SKILLS_DIR=$HOME/.agents/skills/fork
AGENTS_GUIDE_SKILLS_DIR=$HOME/.agents/skills/opsx-guide
OPENCODE_FORK_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/fork
GEMINI_FORK_SKILLS_DIR=$GEMINI_HOME_DIR/skills/fork
CURSOR_EXPLAIN_SKILLS_DIR=$HOME/.cursor/skills/explain
CODEX_EXPLAIN_SKILLS_DIR=$CODEX_HOME_DIR/skills/explain
AGENTS_EXPLAIN_SKILLS_DIR=$HOME/.agents/skills/explain
OPENCODE_EXPLAIN_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/explain
GEMINI_EXPLAIN_SKILLS_DIR=$GEMINI_HOME_DIR/skills/explain
CURSOR_REVIEW_SKILLS_DIR=$HOME/.cursor/skills/opsx-review
CODEX_REVIEW_SKILLS_DIR=$CODEX_HOME_DIR/skills/opsx-review
AGENTS_REVIEW_SKILLS_DIR=$HOME/.agents/skills/opsx-review
OPENCODE_REVIEW_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/opsx-review
GEMINI_REVIEW_SKILLS_DIR=$GEMINI_HOME_DIR/skills/opsx-review
CURSOR_PR_SKILLS_DIR=$HOME/.cursor/skills/opsx-pr
CODEX_PR_SKILLS_DIR=$CODEX_HOME_DIR/skills/opsx-pr
AGENTS_PR_SKILLS_DIR=$HOME/.agents/skills/opsx-pr
OPENCODE_PR_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/opsx-pr
GEMINI_PR_SKILLS_DIR=$GEMINI_HOME_DIR/skills/opsx-pr
CURSOR_TASK_SKILLS_DIR=$HOME/.cursor/skills/opsx-task
CODEX_TASK_SKILLS_DIR=$CODEX_HOME_DIR/skills/opsx-task
AGENTS_TASK_SKILLS_DIR=$HOME/.agents/skills/opsx-task
OPENCODE_TASK_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/opsx-task
GEMINI_TASK_SKILLS_DIR=$GEMINI_HOME_DIR/skills/opsx-task
CURSOR_EXPOSE_SKILLS_DIR=$HOME/.cursor/skills/expose
CODEX_EXPOSE_SKILLS_DIR=$CODEX_HOME_DIR/skills/expose
AGENTS_EXPOSE_SKILLS_DIR=$HOME/.agents/skills/expose
OPENCODE_EXPOSE_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/expose
GEMINI_EXPOSE_SKILLS_DIR=$GEMINI_HOME_DIR/skills/expose
CURSOR_INIT_SKILLS_DIR=$HOME/.cursor/skills/opsx-init
CODEX_INIT_SKILLS_DIR=$CODEX_HOME_DIR/skills/opsx-init
AGENTS_INIT_SKILLS_DIR=$HOME/.agents/skills/opsx-init
OPENCODE_INIT_SKILLS_DIR=$OPENCODE_CONFIG_DIR/skills/opsx-init
GEMINI_INIT_SKILLS_DIR=$GEMINI_HOME_DIR/skills/opsx-init
# /opsx-answer, /opsx-challenge, /opsx-settle and their shared opsx-questions folder.
QUESTIONS_SKILLS="opsx-questions opsx-answer opsx-challenge opsx-settle"
PLAN_SKILL_FILES="SKILL.md plan.sh plan-page.py spike-guard.sh spike-sandbox.py"
# The launcher marks itself with this line; uninstall removes only marked files.
OPSX_LAUNCHER_MARK='# tmux-opsx launcher'
CODEX_AGENTS_MD=$CODEX_HOME_DIR/AGENTS.md
OPENCODE_AGENTS_MD=$OPENCODE_CONFIG_DIR/AGENTS.md
GEMINI_MD=$GEMINI_HOME_DIR/GEMINI.md
OPENCODE_PLUGINS_DIR=$OPENCODE_CONFIG_DIR/plugins
OPENCODE_GRAPHIFY_PLUGIN=$OPENCODE_PLUGINS_DIR/graphify.js
GRAPHIFY_BLOCK_START='<!-- tmux-opsx:graphify:start -->'
GRAPHIFY_BLOCK_END='<!-- tmux-opsx:graphify:end -->'
if [ -f "$OPENCODE_CONFIG_DIR/opencode.jsonc" ]; then
  OPENCODE_CONFIG=$OPENCODE_CONFIG_DIR/opencode.jsonc
else
  OPENCODE_CONFIG=$OPENCODE_CONFIG_DIR/opencode.json
fi

# Copy every openspec-* skill folder from a generated tree into a global skills dir.
install_openspec_skills() {
  local src_skills=$1 dest_skills=$2 label=$3
  local d name count=0
  if [ ! -d "$src_skills" ]; then
    warn "no OpenSpec skills generated for $label ($src_skills missing) — skipping"
    return 0
  fi
  mkdir -p "$dest_skills" || die "cannot create $dest_skills"
  for d in "$src_skills"/openspec-*; do
    [ -d "$d" ] || continue
    name=$(basename "$d")
    mkdir -p "$dest_skills/$name" || die "cannot create $dest_skills/$name"
    if [ -f "$d/SKILL.md" ]; then
      install_file "$d/SKILL.md" "$dest_skills/$name/SKILL.md"
      count=$((count + 1))
    fi
  done
  if [ "$count" -gt 0 ]; then
    ok "$count OpenSpec skills -> $dest_skills ($label)"
  fi
}

# Copy opsx command files (flat opsx-*.md or nested opsx/*.md) into a global dir.
install_openspec_commands() {
  local src_commands=$1 dest_commands=$2 label=$3
  local f name count=0
  [ -d "$src_commands" ] || return 0
  mkdir -p "$dest_commands" || die "cannot create $dest_commands"
  # Cursor / OpenCode style: opsx-propose.md at the commands root.
  for f in "$src_commands"/opsx-*.md "$src_commands"/opsx-*.toml; do
    [ -e "$f" ] || continue
    install_file "$f" "$dest_commands/$(basename "$f")"
    count=$((count + 1))
  done
  # Claude style: commands/opsx/{propose,apply,…}.md
  if [ -d "$src_commands/opsx" ]; then
    mkdir -p "$dest_commands/opsx" || die "cannot create $dest_commands/opsx"
    for f in "$src_commands"/opsx/*; do
      [ -f "$f" ] || continue
      install_file "$f" "$dest_commands/opsx/$(basename "$f")"
      count=$((count + 1))
    done
  fi
  if [ "$count" -gt 0 ]; then
    ok "$count OpenSpec commands -> $dest_commands ($label)"
  fi
}

# Remove globally installed OpenSpec skill folders (openspec-*).
remove_openspec_skills() {
  local dest_skills=$1 label=$2
  local d removed=0
  [ -d "$dest_skills" ] || return 0
  for d in "$dest_skills"/openspec-*; do
    [ -d "$d" ] || continue
    rm -rf "$d"
    removed=$((removed + 1))
  done
  if [ "$removed" -gt 0 ]; then
    ok "removed $removed OpenSpec skills from $dest_skills ($label)"
  fi
}

# Remove globally installed OpenSpec command files.
remove_openspec_commands() {
  local dest_commands=$1 label=$2
  local f removed=0
  [ -d "$dest_commands" ] || return 0
  for f in "$dest_commands"/opsx-*.md "$dest_commands"/opsx-*.toml; do
    [ -e "$f" ] || continue
    rm -f "$f"
    removed=$((removed + 1))
  done
  if [ -d "$dest_commands/opsx" ]; then
    rm -rf "$dest_commands/opsx"
    ok "removed commands/opsx ($label)"
  fi
  if [ "$removed" -gt 0 ]; then
    ok "removed $removed OpenSpec command files from $dest_commands ($label)"
  fi
}

# Install the skill files (SKILL.md + helper scripts) into one destination dir.
install_opsx_run_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/opsx-run/SKILL.md"       "$dest/SKILL.md"
  install_file "$SRC/skills/opsx-run/opsx-window.sh" "$dest/opsx-window.sh"
  install_file "$SRC/skills/opsx-run/opsx-merge.sh"  "$dest/opsx-merge.sh"
  install_file "$SRC/skills/opsx-run/opsx-land.sh"   "$dest/opsx-land.sh"
  install_file "$SRC/skills/opsx-run/opsx-eval.sh"   "$dest/opsx-eval.sh"
  install_file "$SRC/skills/opsx-run/opsx-preview.sh" "$dest/opsx-preview.sh"
  install_file "$SRC/skills/opsx-run/opsx-dev.sh"    "$dest/opsx-dev.sh"
  install_file "$SRC/skills/opsx-run/opsx-sessions.sh" "$dest/opsx-sessions.sh"
  install_file "$SRC/skills/opsx-run/opsx-coverage.sh" "$dest/opsx-coverage.sh"
  install_file "$SRC/agents/models.conf"             "$dest/models.conf"
  if [ "$SKIP_NOTIFY" -eq 0 ]; then
    install_file "$SRC/skills/opsx-run/opsx-notify.sh" "$dest/opsx-notify.sh"
    chmod +x "$dest/opsx-notify.sh" || die "cannot chmod +x $dest/opsx-notify.sh"
  else
    rm -f "$dest/opsx-notify.sh"
  fi
  chmod +x "$dest/opsx-window.sh" || die "cannot chmod +x $dest/opsx-window.sh"
  chmod +x "$dest/opsx-merge.sh"  || die "cannot chmod +x $dest/opsx-merge.sh"
  chmod +x "$dest/opsx-land.sh"   || die "cannot chmod +x $dest/opsx-land.sh"
  chmod +x "$dest/opsx-eval.sh"   || die "cannot chmod +x $dest/opsx-eval.sh"
  chmod +x "$dest/opsx-preview.sh" || die "cannot chmod +x $dest/opsx-preview.sh"
  chmod +x "$dest/opsx-dev.sh"    || die "cannot chmod +x $dest/opsx-dev.sh"
  chmod +x "$dest/opsx-sessions.sh" || die "cannot chmod +x $dest/opsx-sessions.sh"
  chmod +x "$dest/opsx-coverage.sh" || die "cannot chmod +x $dest/opsx-coverage.sh"
  ok "/opsx-run -> $dest ($label)"
}

# Install the memory skill (SKILL.md + templates + import script) into one dest dir.
install_memory_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/memory/SKILL.md" "$dest/SKILL.md"
  mkdir -p "$dest/templates" || die "cannot create $dest/templates"
  install_file "$SRC/skills/memory/templates/memory.md"  "$dest/templates/memory.md"
  install_file "$SRC/skills/memory/templates/MEMORY.md"  "$dest/templates/MEMORY.md"
  install_file "$SRC/skills/memory/import-claude-memory.sh" "$dest/import-claude-memory.sh"
  chmod +x "$dest/import-claude-memory.sh" || die "cannot chmod +x $dest/import-claude-memory.sh"
  ok "memory -> $dest ($label)"
}

# Install the learn skill (SKILL.md + learn.sh) into one dest dir.
install_learn_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/learn/SKILL.md" "$dest/SKILL.md"
  install_file "$SRC/skills/learn/learn.sh" "$dest/learn.sh"
  chmod +x "$dest/learn.sh" || die "cannot chmod +x $dest/learn.sh"
  ok "learn -> $dest ($label)"
}

# Install the /fork skill (SKILL.md + fork.sh) into one dest dir.
install_fork_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/fork/SKILL.md" "$dest/SKILL.md"
  install_file "$SRC/skills/fork/fork.sh"  "$dest/fork.sh"
  chmod +x "$dest/fork.sh" || die "cannot chmod +x $dest/fork.sh"
  ok "/fork -> $dest ($label)"
}

# Install the opsx-guide skill (SKILL.md + reference.md + tools.md) into one dest dir.
install_guide_skill() {
  local dest=$1 label=$2 f
  for f in SKILL.md reference.md tools.md; do
    install_file "$SRC/skills/opsx-guide/$f" "$dest/$f"
  done
  ok "opsx-guide -> $dest ($label)"
}

# Install the /explain skill (SKILL.md + explain.sh) into one dest dir.
install_explain_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/explain/SKILL.md"   "$dest/SKILL.md"
  install_file "$SRC/skills/explain/explain.sh" "$dest/explain.sh"
  chmod +x "$dest/explain.sh" || die "cannot chmod +x $dest/explain.sh"
  ok "/explain -> $dest ($label)"
}

# Install the /opsx-review skill (SKILL.md + opsx-review.sh) into one dest dir.
install_review_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/opsx-review/SKILL.md"       "$dest/SKILL.md"
  install_file "$SRC/skills/opsx-review/opsx-review.sh" "$dest/opsx-review.sh"
  chmod +x "$dest/opsx-review.sh" || die "cannot chmod +x $dest/opsx-review.sh"
  ok "/opsx-review -> $dest ($label)"
}

# Install the /opsx-pr skill (SKILL.md + pr.sh) into one dest dir. pr.sh finds
# opsx-window.sh in the sibling opsx-run skill folder.
install_pr_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/opsx-pr/SKILL.md" "$dest/SKILL.md"
  install_file "$SRC/skills/opsx-pr/pr.sh"    "$dest/pr.sh"
  chmod +x "$dest/pr.sh" || die "cannot chmod +x $dest/pr.sh"
  ok "/opsx-pr -> $dest ($label)"
}

# Install the /opsx-task skill (SKILL.md + opsx-task.sh) into one dest dir.
install_task_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/opsx-task/SKILL.md"     "$dest/SKILL.md"
  install_file "$SRC/skills/opsx-task/opsx-task.sh" "$dest/opsx-task.sh"
  chmod +x "$dest/opsx-task.sh" || die "cannot chmod +x $dest/opsx-task.sh"
  ok "/opsx-task -> $dest ($label)"
}

# The six skill roots the question skills go into, one per line ($CODEX_HOME/skills
# only when it differs from ~/.agents/skills). Call after PREFIX is set.
questions_skill_roots() {
  printf '%s\n' "$PREFIX/skills" "$HOME/.cursor/skills" "$AGENTS_OPENSPEC_SKILLS_DIR"
  [ "$CODEX_OPENSPEC_SKILLS_DIR" = "$AGENTS_OPENSPEC_SKILLS_DIR" ] || printf '%s\n' "$CODEX_OPENSPEC_SKILLS_DIR"
  printf '%s\n' "$OPENCODE_OPENSPEC_SKILLS_DIR" "$GEMINI_OPENSPEC_SKILLS_DIR"
}

# Install opsx-questions (SKILL-less: questions.sh + reference.md) and the three
# SKILL.md folders opsx-answer, opsx-challenge, opsx-settle under one skill root.
install_questions_skills() {
  local root=$1 label=$2 sk
  install_file "$SRC/skills/opsx-questions/questions.sh" "$root/opsx-questions/questions.sh"
  install_file "$SRC/skills/opsx-questions/reference.md" "$root/opsx-questions/reference.md"
  install_file "$SRC/skills/opsx-questions/webfetch-guard.sh" "$root/opsx-questions/webfetch-guard.sh"
  chmod +x "$root/opsx-questions/questions.sh" "$root/opsx-questions/webfetch-guard.sh" \
    || die "cannot chmod +x $root/opsx-questions/questions.sh"
  for sk in opsx-answer opsx-challenge opsx-settle; do
    install_file "$SRC/skills/$sk/SKILL.md" "$root/$sk/SKILL.md"
  done
  ok "/opsx-answer, /opsx-challenge, /opsx-settle -> $root/opsx-{questions,answer,challenge,settle} ($label)"
}

# Install the /opsx-init skill (SKILL.md + opsx-init.sh) into one dest dir.
install_opsx_init_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/opsx-init/SKILL.md"     "$dest/SKILL.md"
  install_file "$SRC/skills/opsx-init/opsx-init.sh" "$dest/opsx-init.sh"
  chmod +x "$dest/opsx-init.sh" || die "cannot chmod +x $dest/opsx-init.sh"
  ok "/opsx-init -> $dest ($label)"
}

# The user's bin dir for the opsx launcher: ~/.local/bin, or ~/bin when that
# is on PATH and ~/.local/bin is not.
user_bin_dir() {
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) printf '%s' "$HOME/.local/bin" ;;
    *":$HOME/bin:"*)        printf '%s' "$HOME/bin" ;;
    *)                      printf '%s' "$HOME/.local/bin" ;;
  esac
}

# Install the /expose skill (SKILL.md + expose.sh) into one dest dir.
install_expose_skill() {
  local dest=$1 label=$2
  install_file "$SRC/skills/expose/SKILL.md"  "$dest/SKILL.md"
  install_file "$SRC/skills/expose/expose.sh" "$dest/expose.sh"
  chmod +x "$dest/expose.sh" || die "cannot chmod +x $dest/expose.sh"
  ok "/expose -> $dest ($label)"
}

# ---------- /expose: token, Caddy, base config, service, DNS check ----------
EXPOSE_CONFIG_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/tmux-opsx
EXPOSE_ENV=$EXPOSE_CONFIG_DIR/expose.env
EXPOSE_CADDY_JSON=$EXPOSE_CONFIG_DIR/caddy.json
EXPOSE_UNIT_NAME=tmux-opsx-caddy
EXPOSE_UNIT=$EXPOSE_CONFIG_DIR/$EXPOSE_UNIT_NAME.service
EXPOSE_STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/tmux-opsx/expose
EXPOSE_SOCK=$EXPOSE_STATE_DIR/caddy-admin.sock
EXPOSE_BIN_DIR=${XDG_DATA_HOME:-$HOME/.local/share}/tmux-opsx/bin
EXPOSE_SYSTEMD_DIR=${OPSX_SYSTEMD_DIR:-/etc/systemd/system}
EXPOSE_TOKEN=""
EXPOSE_TOKEN_SOURCE=""
CADDY_BIN=""
# Set by a rerun that changes an existing setup (see expose_apply_changes).
EXPOSE_OLD_DOMAIN=""
EXPOSE_CONFIG_CHANGED=0
EXPOSE_TOKEN_CHANGED=0

tilde() { printf '%s' "$1" | sed "s|^$HOME|~|"; }

# ---------- session restore (Claude SessionStart hook + ~/.tmux.conf block) ----------
RESTORE_BLOCK_START='# >>> tmux-opsx session restore >>>'
RESTORE_BLOCK_END='# <<< tmux-opsx session restore <<<'

# The tmux config install.sh edits: ~/.tmux.conf, or the XDG one when only
# that exists.
tmux_conf_path() {
  local xdg=${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf
  if [ ! -f "$HOME/.tmux.conf" ] && [ -f "$xdg" ]; then
    printf '%s' "$xdg"
  else
    printf '%s' "$HOME/.tmux.conf"
  fi
}

# Lines of $1 outside our marked block, comments dropped.
tmux_conf_active_lines() {
  awk -v start="$RESTORE_BLOCK_START" -v end="$RESTORE_BLOCK_END" '
    $0 == start { skip = 1; next }
    $0 == end { skip = 0; next }
    skip { next }
    /^[[:space:]]*#/ { next }
    { print }' "$1" 2>/dev/null
}

tmux_conf_loads() { tmux_conf_active_lines "$1" | grep -q -- "$2"; }

# settings.json is edited by two installers (the notify hooks and the session
# restore hook): keep one .bak per run, of the file as it was before this run.
SETTINGS_BACKED_UP=""
backup_settings_once() {
  local f=$1
  [ "$BACKUP" -eq 1 ] && [ -e "$f" ] || return 0
  [ "$SETTINGS_BACKED_UP" = "$f" ] && return 0
  cp "$f" "$f.bak.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true
  SETTINGS_BACKED_UP=$f
}

# Like replace_if_changed, with the once-per-run settings.json backup.
replace_settings_if_changed() {
  local dest=$1
  if [ -f "$dest" ] && cmp -s "$dest" "$dest.tmp"; then
    rm -f "$dest.tmp"
    return 0
  fi
  backup_settings_once "$dest"
  mv "$dest.tmp" "$dest" || die "cannot write $dest"
}

# True when $1 is missing or holds valid JSON.
settings_json_ok() {
  [ -f "$1" ] || return 0
  if have jq; then
    jq empty "$1" >/dev/null 2>&1
  else
    python3 -I -c 'import json,sys; json.load(open(sys.argv[1], encoding="utf-8-sig"))' "$1" >/dev/null 2>&1
  fi
}

# Merge the opsx-sessions.sh SessionStart hook into Claude Code's settings.json
# (matcher startup|resume|clear), replacing an earlier copy of ours. Returns 2
# (file left alone) when settings.json is not valid JSON.
upsert_claude_session_hook() {
  local dest=$1 script=$2
  have python3 || return 1
  settings_json_ok "$dest" || return 2
  mkdir -p "$(dirname "$dest")" || return 1
  HOOK_DEST=$dest HOOK_SCRIPT=$script python3 <<'PYHOOK' || return 1
import json, os, shlex

dest = os.environ["HOOK_DEST"]
cmd = "bash " + shlex.quote(os.environ["HOOK_SCRIPT"]) + " hook"
obj = {}
if os.path.isfile(dest):
    raw = open(dest, encoding="utf-8-sig").read()
    obj = json.loads(raw) if raw.strip() else {}
if not isinstance(obj, dict):
    raise SystemExit(dest + " is not a JSON object")
hooks = obj.get("hooks")
if not isinstance(hooks, dict):
    hooks = {}
    obj["hooks"] = hooks
lst = hooks.get("SessionStart")
if not isinstance(lst, list):
    lst = []
lst = [h for h in lst if "opsx-sessions.sh" not in json.dumps(h)]
lst.append({"matcher": "startup|resume|clear",
            "hooks": [{"type": "command", "command": cmd, "timeout": 10}]})
hooks["SessionStart"] = lst
with open(dest + ".tmp", "w", encoding="utf-8") as f:
    json.dump(obj, f, indent=2)
    f.write("\n")
PYHOOK
  replace_settings_if_changed "$dest"
}

remove_claude_session_hook() {
  local dest=$1
  [ -f "$dest" ] || return 0
  grep -q 'opsx-sessions.sh' "$dest" 2>/dev/null || return 0
  have python3 || { warn "python3 not found — remove the opsx-sessions.sh SessionStart hook from $dest by hand"; return 1; }
  HOOK_DEST=$dest python3 <<'PYHOOK' || { warn "could not edit $dest — remove the opsx-sessions.sh hook by hand"; return 1; }
import json, os

dest = os.environ["HOOK_DEST"]
raw = open(dest, encoding="utf-8-sig").read()
obj = json.loads(raw) if raw.strip() else {}
hooks = obj.get("hooks") if isinstance(obj, dict) else None
if isinstance(hooks, dict) and isinstance(hooks.get("SessionStart"), list):
    hooks["SessionStart"] = [h for h in hooks["SessionStart"] if "opsx-sessions.sh" not in json.dumps(h)]
    if not hooks["SessionStart"]:
        del hooks["SessionStart"]
    if not hooks:
        del obj["hooks"]
with open(dest + ".tmp", "w", encoding="utf-8") as f:
    json.dump(obj, f, indent=2)
    f.write("\n")
PYHOOK
  replace_settings_if_changed "$dest"
  ok "removed the session restore hook from $(tilde "$dest")"
}

# Print the marked block: both resurrect hooks (and @continuum-boot when $3 is 1).
restore_block_text() {
  local save_cmd=$1 restore_cmd=$2 boot=$3
  printf '%s\n' "$RESTORE_BLOCK_START"
  printf "set -g @resurrect-hook-post-save-all '%s'\n" "$save_cmd"
  printf "set -g @resurrect-hook-post-restore-all '%s'\n" "$restore_cmd"
  [ "$boot" -eq 1 ] && printf "set -g @continuum-boot 'on'\n"
  printf '%s\n' "$RESTORE_BLOCK_END"
}

print_restore_lines() {
  note "add these lines to your tmux config above the tpm 'run' line:"
  restore_block_text "$1" "$2" "$3" | sed -n '2,$p' | sed '$d' | while IFS= read -r l; do note "  $l"; done
}

# Add or refresh the marked block above the tpm run line, only when
# tmux-resurrect is loaded and neither resurrect hook option is set elsewhere.
# Sets RESTORE_BLOCK=installed|unchanged|printed.
install_restore_tmux_block() {
  local conf=$1 save_cmd=$2 restore_cmd=$3 boot=$4 blockfile tmp
  RESTORE_BLOCK=printed
  case "$save_cmd$restore_cmd" in
    *"'"*) warn "the opsx path contains a quote — not editing $(tilde "$conf")"
           print_restore_lines "$save_cmd" "$restore_cmd" "$boot"; return 0 ;;
  esac
  if [ ! -f "$conf" ]; then
    warn "no $(tilde "$conf") — session restore needs tmux-resurrect (and tmux-continuum for automatic restores)"
    print_restore_lines "$save_cmd" "$restore_cmd" "$boot"; return 0
  fi
  if ! tmux_conf_loads "$conf" 'tmux-resurrect'; then
    warn "$(tilde "$conf") does not load tmux-resurrect — left unchanged"
    note "install tmux-resurrect (set -g @plugin 'tmux-plugins/tmux-resurrect'), then re-run install.sh, or"
    print_restore_lines "$save_cmd" "$restore_cmd" "$boot"; return 0
  fi
  if tmux_conf_active_lines "$conf" | grep -Eq '@resurrect-hook-post-(save|restore)-all'; then
    warn "$(tilde "$conf") already sets a tmux-resurrect post-save/post-restore hook — left unchanged"
    note "merge the session restore commands into your hook by hand:"
    print_restore_lines "$save_cmd" "$restore_cmd" "$boot"; return 0
  fi
  # Keep the boot line of an earlier --restore-at-boot install.
  if [ "$boot" -eq 0 ] && awk -v s="$RESTORE_BLOCK_START" -v e="$RESTORE_BLOCK_END" \
       '$0 == s { b = 1; next } $0 == e { b = 0 } b && /@continuum-boot/ { f = 1 } END { exit !f }' "$conf"; then
    boot=1
    note "kept @continuum-boot from an earlier --restore-at-boot (delete that line from the block to stop starting at boot)"
  fi
  # Keep a --no-nudge the user added to the block's restore hook.
  if awk -v s="$RESTORE_BLOCK_START" -v e="$RESTORE_BLOCK_END" \
       '$0 == s { b = 1; next } $0 == e { b = 0 } b && /@resurrect-hook-post-restore-all/ && /--no-nudge/ { f = 1 } END { exit !f }' "$conf"; then
    restore_cmd="$restore_cmd --no-nudge"
    note "kept --no-nudge on the restore hook"
  fi
  if [ "$boot" -eq 1 ] && tmux_conf_active_lines "$conf" | grep -q '@continuum-boot'; then
    note "@continuum-boot is already set outside the block — not adding it again"
    boot=0
  fi
  if [ "$boot" -eq 1 ] && ! tmux_conf_loads "$conf" 'tmux-continuum'; then
    warn "@continuum-boot needs tmux-continuum, which $(tilde "$conf") does not load"
  fi
  blockfile=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  restore_block_text "$save_cmd" "$restore_cmd" "$boot" > "$blockfile"
  awk -v start="$RESTORE_BLOCK_START" -v end="$RESTORE_BLOCK_END" -v bf="$blockfile" '
    function block() { while ((getline l < bf) > 0) print l; close(bf); done = 1 }
    $0 == start { skip = 1; next }
    $0 == end { skip = 0; next }
    skip { next }
    !done && /^[[:space:]]*run(-shell)?[[:space:]].*tpm/ { block() }
    { print }
    END { if (!done) block() }' "$conf" > "$tmp"
  rm -f "$blockfile"
  if cmp -s "$conf" "$tmp"; then
    rm -f "$tmp"; RESTORE_BLOCK=unchanged; return 0
  fi
  if [ "$BACKUP" -eq 1 ]; then
    cp "$conf" "$conf.bak.$(date +%Y%m%d%H%M%S)" || die "cannot back up $conf"
  fi
  cat "$tmp" > "$conf" || die "cannot write $conf"
  rm -f "$tmp"
  RESTORE_BLOCK=installed
}

# Start at boot needs a user systemd instance without a login: lingering.
# Prints the sudo command; never runs it.
restore_linger_check() {
  local user out
  user=${SUDO_USER:-${USER:-$(id -un 2>/dev/null)}}
  if [ "$PLATFORM" != Linux ]; then
    note "start at boot: tmux-continuum uses a launchd agent on macOS (no lingering needed)"
    return 0
  fi
  if have loginctl && out=$(loginctl show-user "$user" -p Linger 2>/dev/null); then
    case "$out" in
      *Linger=yes*) ok "lingering is on for $user (tmux starts at boot without a login)"; return 0 ;;
    esac
    warn "lingering is off for $user — without it the tmux server only starts at your first login"
  else
    warn "could not check lingering (loginctl show-user $user -p Linger)"
  fi
  note "run once:  sudo loginctl enable-linger $user"
}

# Value of KEY in a KEY=VALUE file, without sourcing it.
env_file_get() {
  local file=$1 key=$2 k v
  [ -f "$file" ] || return 1
  while IFS='=' read -r k v || [ -n "$k" ]; do
    if [ "$k" = "$key" ]; then printf '%s' "$v"; return 0; fi
  done < "$file"
  return 1
}

# Pick the Cloudflare token: $CLOUDFLARE_API_TOKEN, else a hidden prompt on a
# terminal, else the stored one. Never a command-line argument, never printed.
expose_token_intake() {
  local stored="" tok=""
  stored=$(env_file_get "$EXPOSE_ENV" CLOUDFLARE_API_TOKEN 2>/dev/null) || stored=""
  if [ -n "${CLOUDFLARE_API_TOKEN:-}" ]; then
    tok=$CLOUDFLARE_API_TOKEN
    EXPOSE_TOKEN_SOURCE="from \$CLOUDFLARE_API_TOKEN"
  elif [ -t 0 ]; then
    if [ -n "$stored" ]; then
      printf '  Cloudflare API token for %s (Zone:DNS:Edit; empty keeps the stored one): ' "$EXPOSE_DOMAIN" >&2
    else
      printf '  Cloudflare API token for %s (Zone:DNS:Edit on that zone): ' "$EXPOSE_DOMAIN" >&2
    fi
    IFS= read -rs tok || tok=""
    printf '\n' >&2
    if [ -n "$tok" ]; then
      EXPOSE_TOKEN_SOURCE="entered at the prompt"
    elif [ -n "$stored" ]; then
      tok=$stored
      EXPOSE_TOKEN_SOURCE="kept the stored token"
    fi
  elif [ -n "$stored" ]; then
    tok=$stored
    EXPOSE_TOKEN_SOURCE="kept the stored token"
  fi
  unset CLOUDFLARE_API_TOKEN
  [ -n "$tok" ] || die "--expose-domain needs a Cloudflare API token: set CLOUDFLARE_API_TOKEN (scoped to Zone:DNS:Edit for the zone of $EXPOSE_DOMAIN), or run install.sh from a terminal to be prompted. Nothing was installed."
  [[ "$tok" =~ ^[A-Za-z0-9._-]+$ ]] || die "the Cloudflare API token contains unexpected characters (allowed: A-Z a-z 0-9 . _ -). Nothing was installed."
  EXPOSE_TOKEN=$tok
}

# Ask Cloudflare whether the token is valid. The Authorization header goes to
# curl on stdin (-H @-), so the token never appears on a command line.
# /user/tokens/verify only knows user tokens (My Profile > API Tokens);
# account-owned tokens need OPSX_EXPOSE_SKIP_VERIFY=1.
expose_verify_token() {
  local api=${OPSX_CLOUDFLARE_API:-https://api.cloudflare.com/client/v4} resp
  if [ "${OPSX_EXPOSE_SKIP_VERIFY:-0}" = 1 ]; then
    note "skipped the Cloudflare token check (OPSX_EXPOSE_SKIP_VERIFY=1)"
    return 0
  fi
  if ! resp=$(printf 'Authorization: Bearer %s\n' "$EXPOSE_TOKEN" \
              | curl -sS --max-time 20 -H @- "$api/user/tokens/verify" 2>/dev/null); then
    die "could not reach the Cloudflare API to verify the token ($api). Check the network, or set OPSX_EXPOSE_SKIP_VERIFY=1 to skip the check. Nothing was installed."
  fi
  if printf '%s' "$resp" | grep -Eq '"success"[[:space:]]*:[[:space:]]*true' \
     && printf '%s' "$resp" | grep -Eq '"status"[[:space:]]*:[[:space:]]*"active"'; then
    ok "Cloudflare API token is valid ($EXPOSE_TOKEN_SOURCE)"
  else
    die "the Cloudflare API token is invalid (Cloudflare rejected it, or it is not active). Create a user API token under My Profile > API Tokens, scoped to Zone:DNS:Edit for the zone of $EXPOSE_DOMAIN. Account-owned tokens (Manage Account > API Tokens) cannot be checked through /user/tokens/verify; to use one anyway, set OPSX_EXPOSE_SKIP_VERIFY=1. Nothing was installed."
  fi
}

# Write expose.env (mode 600, mode-700 dir) through a temp file + mv; no .bak.
expose_write_env() {
  local tmp old_token=""
  if [ -f "$EXPOSE_ENV" ]; then
    EXPOSE_OLD_DOMAIN=$(env_file_get "$EXPOSE_ENV" EXPOSE_DOMAIN 2>/dev/null) || EXPOSE_OLD_DOMAIN=""
    old_token=$(env_file_get "$EXPOSE_ENV" CLOUDFLARE_API_TOKEN 2>/dev/null) || old_token=""
    [ "$old_token" = "$EXPOSE_TOKEN" ] || EXPOSE_TOKEN_CHANGED=1
  fi
  mkdir -p "$EXPOSE_CONFIG_DIR" || die "cannot create $EXPOSE_CONFIG_DIR"
  chmod 700 "$EXPOSE_CONFIG_DIR" || die "cannot chmod 700 $EXPOSE_CONFIG_DIR"
  tmp=$( umask 077; mktemp "$EXPOSE_CONFIG_DIR/.expose.env.XXXXXX" ) || die "cannot create a temp file in $EXPOSE_CONFIG_DIR"
  if ! ( umask 077
         printf '# tmux-opsx /expose — written by install.sh --expose-domain. Mode 600; keep it private.\n'
         printf 'EXPOSE_DOMAIN=%s\n' "$EXPOSE_DOMAIN"
         printf 'EXPOSE_ADMIN_SOCKET=%s\n' "$EXPOSE_SOCK"
         printf 'CLOUDFLARE_API_TOKEN=%s\n' "$EXPOSE_TOKEN" ) > "$tmp" \
     || ! chmod 600 "$tmp" || ! mv -f "$tmp" "$EXPOSE_ENV"; then
    rm -f "$tmp"
    die "cannot write $EXPOSE_ENV"
  fi
  ok "$(tilde "$EXPOSE_ENV") (domain $EXPOSE_DOMAIN, token $EXPOSE_TOKEN_SOURCE, mode 600)"
}

caddy_has_cloudflare() {
  "$1" list-modules 2>/dev/null | grep -Eq '^[[:space:]]*dns\.providers\.cloudflare([[:space:]]|$)'
}

# Use $OPSX_CADDY_BIN, or a previously installed Caddy with the Cloudflare DNS
# module, or download one from Caddy's build endpoint.
expose_get_caddy() {
  local os arch extra="" url tmp
  if [ -n "${OPSX_CADDY_BIN:-}" ]; then
    [ -x "$OPSX_CADDY_BIN" ] || die "OPSX_CADDY_BIN=$OPSX_CADDY_BIN is not an executable file"
    caddy_has_cloudflare "$OPSX_CADDY_BIN" \
      || die "$OPSX_CADDY_BIN does not list the dns.providers.cloudflare module (caddy list-modules)"
    CADDY_BIN=$OPSX_CADDY_BIN
    ok "caddy $(tilde "$CADDY_BIN") (from \$OPSX_CADDY_BIN, has dns.providers.cloudflare)"
    return 0
  fi
  CADDY_BIN=$EXPOSE_BIN_DIR/caddy
  if [ -x "$CADDY_BIN" ] && caddy_has_cloudflare "$CADDY_BIN"; then
    ok "caddy $(tilde "$CADDY_BIN") (already installed, has dns.providers.cloudflare)"
    return 0
  fi
  case "$PLATFORM" in macOS) os=darwin ;; *) os=linux ;; esac
  case "$(uname -m)" in
    x86_64|amd64)  arch=amd64 ;;
    aarch64|arm64) arch=arm64 ;;
    armv7*)        arch=arm; extra="&arm=7" ;;
    armv6*)        arch=arm; extra="&arm=6" ;;
    *) die "no Caddy build for CPU $(uname -m); set OPSX_CADDY_BIN to a caddy with caddy-dns/cloudflare" ;;
  esac
  url="https://caddyserver.com/api/download?os=$os&arch=$arch$extra&p=github.com/caddy-dns/cloudflare"
  mkdir -p "$EXPOSE_BIN_DIR" || die "cannot create $EXPOSE_BIN_DIR"
  tmp=$(mktemp "$EXPOSE_BIN_DIR/.caddy.XXXXXX") || die "cannot create a temp file in $EXPOSE_BIN_DIR"
  note "downloading Caddy with caddy-dns/cloudflare ($os/$arch) — this can take a minute"
  if ! curl -fsSL --max-time 600 -o "$tmp" "$url"; then
    rm -f "$tmp"
    die "could not download Caddy from $url"
  fi
  chmod 755 "$tmp"
  if ! caddy_has_cloudflare "$tmp"; then
    rm -f "$tmp"
    die "the downloaded Caddy does not list dns.providers.cloudflare — removed it; re-run later or set OPSX_CADDY_BIN"
  fi
  mv -f "$tmp" "$CADDY_BIN" || { rm -f "$tmp"; die "cannot write $CADDY_BIN"; }
  ok "caddy $(tilde "$CADDY_BIN") (downloaded, has dns.providers.cloudflare)"
}

json_escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

# Base config: one HTTPS server on :443 only (no :80, no redirects), one
# wildcard certificate via ACME DNS-01 through Cloudflare, admin API on a unix
# socket inside a mode-700 state dir. Routes are added live by expose.sh.
expose_write_caddy_config() {
  local sock routes='[]'
  mkdir -p "$EXPOSE_STATE_DIR" || die "cannot create $EXPOSE_STATE_DIR"
  chmod 700 "$EXPOSE_STATE_DIR" || die "cannot chmod 700 $EXPOSE_STATE_DIR"
  if [ "${#EXPOSE_SOCK}" -gt 100 ]; then
    warn "admin socket path is ${#EXPOSE_SOCK} characters; unix sockets are limited to ~104-108, so Caddy may fail to start"
    note "set a shorter XDG_STATE_HOME and re-run: $EXPOSE_SOCK"
  fi
  sock=$(json_escape "$EXPOSE_SOCK")
  cat > "$EXPOSE_CADDY_JSON.tmp" <<JSON || die "cannot write $EXPOSE_CADDY_JSON"
{
  "admin": {
    "listen": "unix/$sock",
    "config": {
      "persist": false
    }
  },
  "apps": {
    "http": {
      "servers": {
        "expose": {
          "listen": [":443"],
          "routes": $routes,
          "tls_connection_policies": [{}],
          "automatic_https": {
            "disable_redirects": true,
            "disable_certificates": true
          }
        }
      }
    },
    "tls": {
      "certificates": {
        "automate": ["*.$EXPOSE_DOMAIN"]
      },
      "automation": {
        "policies": [
          {
            "subjects": ["*.$EXPOSE_DOMAIN"],
            "issuers": [
              {
                "module": "acme",
                "challenges": {
                  "dns": {
                    "provider": {
                      "name": "cloudflare",
                      "api_token": "{env.CLOUDFLARE_API_TOKEN}"
                    }
                  }
                }
              }
            ]
          }
        ]
      }
    }
  }
}
JSON
  local existed=0
  [ -f "$EXPOSE_CADDY_JSON" ] && existed=1
  replace_if_changed "$EXPOSE_CADDY_JSON"
  [ "$existed" -eq 1 ] && [ "$REPLACED" -eq 1 ] && EXPOSE_CONFIG_CHANGED=1
  ok "$(tilde "$EXPOSE_CADDY_JSON") (*.$EXPOSE_DOMAIN on :443, admin socket $(tilde "$EXPOSE_SOCK"))"
  expose_remove_autosave
}

# An earlier build ran Caddy with autosave on, so autosave.json may still hold
# routes with the owner key and share tokens. Delete it when it is ours (it
# names an expose route or the opsx cookies); leave any other Caddy's alone.
expose_remove_autosave() {
  local f=${XDG_CONFIG_HOME:-$HOME/.config}/caddy/autosave.json
  [ -f "$f" ] || return 0
  grep -qE '"expose-fp-|opsx_(auth|key|share)' "$f" 2>/dev/null || return 0
  if rm -f "$f"; then
    ok "removed $(tilde "$f") (an old Caddy autosave that held expose routes and keys)"
  else
    warn "cannot remove $(tilde "$f"); it may hold the owner key — delete it by hand"
  fi
}

expose_unit_user() {
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
    printf '%s' "$SUDO_USER"
  else
    id -un
  fi
}

expose_write_unit() {
  cat > "$EXPOSE_UNIT.tmp" <<UNIT || die "cannot write $EXPOSE_UNIT"
# Written by tmux-opsx install.sh --expose-domain (the domain is in caddy.json)
[Unit]
Description=tmux-opsx expose proxy (Caddy on :443)
After=network-online.target
Wants=network-online.target

[Service]
Type=notify
User=$(expose_unit_user)
Environment="HOME=$HOME"
Environment="XDG_CONFIG_HOME=${XDG_CONFIG_HOME:-$HOME/.config}"
Environment="XDG_STATE_HOME=${XDG_STATE_HOME:-$HOME/.local/state}"
EnvironmentFile=$EXPOSE_ENV
# Caddy starts from caddy.json alone (autosave is off: "persist": false keeps
# the owner key and share tokens out of autosave.json), so a rerun of install.sh
# takes effect on the next start; expose.sh then puts the recorded routes back.
ExecStart="$CADDY_BIN" run --config "$EXPOSE_CADDY_JSON"
ExecStartPost=-"$PREFIX/skills/expose/expose.sh" list --json
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
UNIT
  replace_if_changed "$EXPOSE_UNIT"
  ok "$(tilde "$EXPOSE_UNIT") (systemd unit, runs as $(expose_unit_user), may bind :443)"
}

# How to run the privileged systemd step: directly as root, else through sudo
# when it needs no password or there is a terminal to ask for one. Prints
# "root", "sudo" or nothing (then the caller prints the command instead).
# OPSX_EXPOSE_NO_SUDO=1 keeps install.sh from calling sudo at all.
expose_priv_mode() {
  command -v systemctl >/dev/null 2>&1 || return 0
  if [ "$(id -u)" -eq 0 ]; then echo root; return 0; fi
  [ "${OPSX_EXPOSE_NO_SUDO:-0}" = 1 ] && return 0
  command -v sudo >/dev/null 2>&1 || return 0
  if sudo -n true 2>/dev/null || [ -t 0 ]; then echo sudo; fi
}

# Install, enable and (re)start the service. A rerun that changed the setup
# applies the change to the running proxy: live through the admin API when it
# can, else by restarting the service.
expose_service_step() {
  local cmd mode action verb installed=$EXPOSE_SYSTEMD_DIR/$EXPOSE_UNIT_NAME.service
  local -a p=()
  if [ "$PLATFORM" = macOS ]; then
    expose_apply_changes
    note "macOS: no service is installed (documented gap). Start Caddy with:"
    info "    (set -a; . \"$EXPOSE_ENV\"; set +a; \"$CADDY_BIN\" run --config \"$EXPOSE_CADDY_JSON\")"
    [ "$EXPOSE_TOKEN_CHANGED" -eq 0 ] || warn "the token changed: stop a running Caddy and start it again with the command above"
    return 0
  fi
  expose_write_unit
  # Push a changed caddy.json into a running proxy now.
  expose_apply_changes
  mode=$(expose_priv_mode)
  if [ ! -f "$installed" ]; then
    action=start
  elif ! cmp -s "$EXPOSE_UNIT" "$installed" || [ "$EXPOSE_TOKEN_CHANGED" -eq 1 ] \
       || { [ "$EXPOSE_CONFIG_CHANGED" -eq 1 ] && [ "$EXPOSE_APPLIED" -eq 0 ]; }; then
    action=restart
  elif [ -n "$mode" ] && ! systemctl is-active --quiet "$EXPOSE_UNIT_NAME" 2>/dev/null; then
    action=start
  else
    return 0
  fi
  [ "$mode" = sudo ] && p=(sudo)
  if [ "$action" = start ]; then verb="enable --now"; else verb=restart; fi
  cmd="sudo install -m 644 \"$EXPOSE_UNIT\" $EXPOSE_SYSTEMD_DIR/ && sudo systemctl daemon-reload && sudo systemctl $verb $EXPOSE_UNIT_NAME"
  if [ -n "$mode" ]; then
    [ "$mode" = sudo ] && note "installing the $EXPOSE_UNIT_NAME service needs root — running it through sudo (it may ask for your password)"
    # $verb is intentionally split into words.
    # shellcheck disable=SC2086
    if "${p[@]}" install -m 644 "$EXPOSE_UNIT" "$installed" && "${p[@]}" systemctl daemon-reload \
       && "${p[@]}" systemctl enable "$EXPOSE_UNIT_NAME" && "${p[@]}" systemctl $verb "$EXPOSE_UNIT_NAME"; then
      if [ "$action" = start ]; then
        ok "enabled and started $EXPOSE_UNIT_NAME (systemd)"
      else
        ok "restarted $EXPOSE_UNIT_NAME with the new configuration (systemd)"
      fi
      return 0
    fi
    warn "could not $action $EXPOSE_UNIT_NAME — check: systemctl status $EXPOSE_UNIT_NAME. To retry by hand:"
  elif [ "$action" = start ]; then
    warn "one privileged step left — run this once to start the proxy:"
  else
    warn "the running proxy needs a restart to pick up the new configuration:"
  fi
  info "    $cmd"
}

# Rerun with a new domain: point every recorded exposure's URL at it. The
# label (and so the route id) does not depend on the domain.
expose_rewrite_records() {
  local dir=$EXPOSE_STATE_DIR/routes f label tmp n=0
  [ -n "$EXPOSE_OLD_DOMAIN" ] && [ "$EXPOSE_OLD_DOMAIN" != "$EXPOSE_DOMAIN" ] || return 0
  [ -d "$dir" ] || return 0
  for f in "$dir"/*.env; do
    [ -f "$f" ] || continue
    label=$(env_file_get "$f" LABEL 2>/dev/null) || continue
    [[ "$label" =~ ^[a-z0-9-]+$ ]] || continue
    tmp=$(mktemp "$dir/.rewrite.XXXXXX") || continue
    if awk -v url="https://$label.$EXPOSE_DOMAIN" 'BEGIN{FS=OFS="="} $1=="URL"{print "URL=" url; next} {print}' "$f" > "$tmp" \
       && mv -f "$tmp" "$f"; then
      n=$((n + 1))
    else
      rm -f "$tmp"
    fi
  done
  [ "$n" -eq 0 ] || ok "moved $n exposure URL(s) from *.$EXPOSE_OLD_DOMAIN to *.$EXPOSE_DOMAIN"
}

# If caddy.json changed and the proxy is running, load it through the admin
# socket (POST /load), then let expose.sh put the recorded routes back on the
# new domain. Sets EXPOSE_APPLIED=1 on success.
EXPOSE_APPLIED=0
expose_apply_changes() {
  local code
  [ "$EXPOSE_CONFIG_CHANGED" -eq 1 ] || return 0
  if [ ! -S "$EXPOSE_SOCK" ]; then
    note "the proxy is not running; it reads the new $(tilde "$EXPOSE_CADDY_JSON") when it starts"
    return 0
  fi
  code=$(curl -sS --max-time 30 --unix-socket "$EXPOSE_SOCK" -X POST -H 'Content-Type: application/json' \
           --data-binary @"$EXPOSE_CADDY_JSON" -o /dev/null -w '%{http_code}' http://127.0.0.1/load 2>/dev/null) || code=000
  case "$code" in
    2??)
      EXPOSE_APPLIED=1
      ok "loaded the new $(tilde "$EXPOSE_CADDY_JSON") into the running proxy"
      if OPSX_EXPOSE_ADMIN=$EXPOSE_SOCK bash "$SRC/skills/expose/expose.sh" list --json >/dev/null 2>&1; then
        ok "restored the recorded exposures on *.$EXPOSE_DOMAIN"
      else
        warn "could not restore the recorded exposures; the next expose.sh call retries"
      fi ;;
    000) note "the proxy is not reachable on $(tilde "$EXPOSE_SOCK"); it reads the new config when it starts" ;;
    *)   warn "the running proxy refused the new config (HTTP $code); it still serves the old one" ;;
  esac
}

# This host's addresses (best effort).
expose_host_addrs() {
  if [ "$PLATFORM" = Linux ] && hostname -I >/dev/null 2>&1; then
    hostname -I | tr ' ' '\n'
  elif have ifconfig; then
    ifconfig 2>/dev/null | awk '$1=="inet"||$1=="inet6"{print $2}' | sed 's/%.*//'
  fi
}

expose_resolve() {
  if have getent; then
    if have timeout; then timeout 10 getent ahosts "$1" 2>/dev/null; else getent ahosts "$1" 2>/dev/null; fi \
      | awk '{print $1}' | sort -u
  elif have python3; then
    python3 -c 'import socket,sys
try:
    print("\n".join(sorted({a[4][0] for a in socket.getaddrinfo(sys.argv[1], None)})))
except OSError:
    pass' "$1"
  fi
}

# Resolve a random name under the domain and compare with this host. Only warns.
expose_dns_check() {
  local probe addrs mine a
  probe="probe-$(od -An -N4 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n').$EXPOSE_DOMAIN"
  addrs=$(expose_resolve "$probe" | grep -v '^$')
  if [ -z "$addrs" ]; then
    warn "*.$EXPOSE_DOMAIN does not resolve ($probe has no address)"
    note "add a wildcard record *.$EXPOSE_DOMAIN -> this host's public IP, DNS-only (grey cloud) in Cloudflare; install.sh never changes DNS"
    return 0
  fi
  mine=$(expose_host_addrs)
  for a in $addrs; do
    if printf '%s\n' "$mine" | grep -qxF "$a"; then
      ok "*.$EXPOSE_DOMAIN resolves to this host ($a)"
      return 0
    fi
  done
  warn "*.$EXPOSE_DOMAIN resolves to $(printf '%s' "$addrs" | tr '\n' ' ')which is not an address of this host"
  note "the wildcard record must be DNS-only (grey cloud) and point at this host; behind NAT this warning can be ignored"
}

# Under `sudo ./install.sh`, hand the expose files back to the real user.
expose_chown() {
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    chown -R "$SUDO_USER" "$EXPOSE_CONFIG_DIR" "$EXPOSE_STATE_DIR" 2>/dev/null || true
    [ -d "$EXPOSE_BIN_DIR" ] && chown -R "$SUDO_USER" "$EXPOSE_BIN_DIR" 2>/dev/null
  fi
  return 0
}

# ---------- push notifications: OpenBot relay, ntfy cleanup, Claude Code hooks ----------
# The phone channel is the OpenBot app: opsx-notify.sh sends each push to an
# OpenBot relay agent through OpenBot's Local scripts API on 127.0.0.1. The
# OpenBot server is installed only with --with-openbot (opt-in, Linux with
# systemd); openbot.env and the listener user unit are written when that flag
# is given or OpenBot is already here. The Claude Code hooks are installed on
# every run without --skip-notify (harmless without OpenBot: the helper exits 0).
# What an earlier install set up for ntfy is removed on every run.
OPENBOT_ENV=$EXPOSE_CONFIG_DIR/openbot.env
OPENBOT_AUTOMATION=$HOME/.config/OpenBot/automation
# OpenBot's install-server.sh at a pinned commit (tag v0.81.2), checked
# against this sha256 before it runs. The script itself installs OpenBot's
# latest release and checks that release against its own release manifest.
# Bump the commit and the hash together, after reading the new script.
OPENBOT_INSTALLER_COMMIT=72fee0a57e734e783a104d2c339c55c589ff8761
OPENBOT_INSTALLER_SHA256=cc82e857422874945609d89425ee7af82446b6d1c8211beebb9221e52437bab0
OPENBOT_INSTALLER_URL=https://raw.githubusercontent.com/nightly-labs/openbot/$OPENBOT_INSTALLER_COMMIT/scripts/install-server.sh
OPENBOT_INSTALLER_DIR=${XDG_DATA_HOME:-$HOME/.local/share}/tmux-opsx/openbot
OPENBOT_DESKTOP_URL=https://openbot.run
NOTIFY_LISTEN_UNIT_NAME=tmux-opsx-notify-listen
NOTIFY_LISTEN_UNIT=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$NOTIFY_LISTEN_UNIT_NAME.service
# 1 once this run wrote (or kept) openbot.env.
NOTIFY_READY=0
CLAUDE_SETTINGS=$PREFIX/settings.json
# Left behind by earlier installs that ran ntfy (removed by ntfy_cleanup).
NOTIFY_ENV=$EXPOSE_CONFIG_DIR/notify.env
NTFY_SERVER_YML=$EXPOSE_CONFIG_DIR/ntfy-server.yml
NTFY_STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/tmux-opsx/ntfy
NTFY_UNIT_NAME=tmux-opsx-ntfy
NTFY_UNIT=$EXPOSE_CONFIG_DIR/$NTFY_UNIT_NAME.service
NTFY_ROUTE_ID=opsx-ntfy
NTFY_BIN_OLD=$EXPOSE_BIN_DIR/ntfy

sha256_of() {
  if have sha256sum; then sha256sum "$1" | awk '{print $1}'
  elif have shasum; then shasum -a 256 "$1" | awk '{print $1}'
  else return 1
  fi
}

# The user OpenBot runs as: the invoking user (also under sudo ./install.sh).
openbot_user() {
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    printf '%s' "$SUDO_USER"
  else
    printf '%s' "${USER:-$(id -un)}"
  fi
}

# OPENBOT_AUTOMATION follows an OPENBOT_AUTOMATION_DIR set in openbot.env
# (quotes and a leading ~/ allowed, like opsx-notify.sh reads it).
openbot_automation_dir() {
  local v
  v=$(env_file_get "$OPENBOT_ENV" OPENBOT_AUTOMATION_DIR 2>/dev/null) || return 0
  v=${v%$'\r'}
  if [[ $v =~ ^\"(.*)\"$ ]] || [[ $v =~ ^\'(.*)\'$ ]]; then v=${BASH_REMATCH[1]}; fi
  # shellcheck disable=SC2088
  case "$v" in "~/"*) v=$HOME/${v#\~/} ;; esac
  v=${v%/}
  [[ $v == /* ]] || return 0
  OPENBOT_AUTOMATION=$v
}

# OpenBot is here: the openbot command, or its automation folder.
openbot_present() { openbot_automation_dir; have openbot || [ -d "$OPENBOT_AUTOMATION" ]; }

# ---------- ntfy cleanup (earlier installs) ----------

# Drop the NTFY_* keys of notify.env; delete the file once nothing else is left.
ntfy_clean_env() {
  local tmp
  [ -f "$NOTIFY_ENV" ] || return 0
  tmp=$( umask 077; mktemp "$EXPOSE_CONFIG_DIR/.notify.env.XXXXXX" ) || { warn "cannot edit $NOTIFY_ENV"; return 0; }
  grep -v '^[[:space:]]*NTFY_[A-Z_]*=' "$NOTIFY_ENV" > "$tmp" 2>/dev/null
  if ! grep -qv '^[[:space:]]*\(#.*\)\{0,1\}$' "$tmp" 2>/dev/null; then
    rm -f "$tmp" "$NOTIFY_ENV" && ok "removed $(tilde "$NOTIFY_ENV") (ntfy settings)"
  elif ! cmp -s "$tmp" "$NOTIFY_ENV"; then
    mv -f "$tmp" "$NOTIFY_ENV" && chmod 600 "$NOTIFY_ENV" && ok "removed the NTFY_* keys from $(tilde "$NOTIFY_ENV")"
  else
    rm -f "$tmp"
  fi
}

# --skip-notify / --uninstall / every run: drop the opsx-ntfy route from caddy.json and from a running proxy.
notify_remove_route() {
  local tmp
  [ -f "$EXPOSE_CADDY_JSON" ] && grep -q "\"$NTFY_ROUTE_ID\"" "$EXPOSE_CADDY_JSON" 2>/dev/null || return 0
  tmp=$EXPOSE_CADDY_JSON.tmp
  if have jq; then
    jq --arg id "$NTFY_ROUTE_ID" '(.apps.http.servers[]?.routes) |= (if type == "array" then map(select(."@id" != $id)) else . end)' \
      "$EXPOSE_CADDY_JSON" > "$tmp" 2>/dev/null || { rm -f "$tmp"; warn "could not edit $EXPOSE_CADDY_JSON"; return 0; }
  elif have python3; then
    python3 -I - "$EXPOSE_CADDY_JSON" "$NTFY_ROUTE_ID" > "$tmp" <<'PY' || { rm -f "$tmp"; warn "could not edit $EXPOSE_CADDY_JSON"; return 0; }
import json, sys
cfg = json.load(open(sys.argv[1]))
for srv in ((cfg.get("apps") or {}).get("http") or {}).get("servers", {}).values():
    if isinstance(srv.get("routes"), list):
        srv["routes"] = [r for r in srv["routes"] if not (isinstance(r, dict) and r.get("@id") == sys.argv[2])]
print(json.dumps(cfg, indent=2))
PY
  else
    warn "jq or python3 is needed to remove the $NTFY_ROUTE_ID route from $EXPOSE_CADDY_JSON"; return 0
  fi
  replace_if_changed "$EXPOSE_CADDY_JSON"
  ok "removed the $NTFY_ROUTE_ID route from $(tilde "$EXPOSE_CADDY_JSON") (ntfy is no longer used)"
  if [ -S "$EXPOSE_SOCK" ]; then
    curl -sS --max-time 10 --unix-socket "$EXPOSE_SOCK" -X DELETE -o /dev/null \
      "http://127.0.0.1/id/$NTFY_ROUTE_ID" >/dev/null 2>&1 || true
  fi
}

# Remove what an earlier install set up for ntfy: the server config, its unit
# file, the opsx-ntfy route, the pinned binary and the NTFY_* keys. The
# system unit and the state folder are only named, never touched.
ntfy_cleanup() {
  local installed=$EXPOSE_SYSTEMD_DIR/$NTFY_UNIT_NAME.service had_unit=0
  [ -f "$NTFY_UNIT" ] && had_unit=1
  [ -f "$installed" ] && had_unit=1
  if [ -f "$NTFY_SERVER_YML" ]; then rm -f "$NTFY_SERVER_YML" && ok "removed $(tilde "$NTFY_SERVER_YML") (ntfy is no longer used)"; fi
  if [ -f "$NTFY_UNIT" ]; then rm -f "$NTFY_UNIT" && ok "removed $(tilde "$NTFY_UNIT")"; fi
  notify_remove_route
  if [ -f "$NTFY_BIN_OLD" ]; then rm -f "$NTFY_BIN_OLD" && ok "removed $(tilde "$NTFY_BIN_OLD") (the pinned ntfy binary)"; fi
  ntfy_clean_env
  if [ "$had_unit" -eq 1 ]; then
    warn "an earlier install ran the ntfy push server as a system unit; stop and remove it with:"
    info "    sudo systemctl disable --now $NTFY_UNIT_NAME && sudo rm -f $installed && sudo systemctl daemon-reload"
  fi
  if [ -d "$NTFY_STATE_DIR" ]; then
    note "the ntfy state of an earlier install was kept in $(tilde "$NTFY_STATE_DIR"); remove it with: rm -rf \"$NTFY_STATE_DIR\""
  fi
  return 0
}

# ---------- OpenBot server (--with-openbot) ----------

# openbot_installer: sets OB_INSTALLER to a verified install-server.sh at a
# durable path (the printed command must still work later), or returns 1.
# $OPSX_OPENBOT_INSTALLER (a local file) replaces the download, for tests and
# offline use; its hash is checked only when $OPSX_OPENBOT_INSTALLER_SHA256 is set.
openbot_installer() {
  local want got tmp dest
  OB_INSTALLER=""
  if [ -n "${OPSX_OPENBOT_INSTALLER:-}" ]; then
    [ -f "$OPSX_OPENBOT_INSTALLER" ] || { warn "OPSX_OPENBOT_INSTALLER=$OPSX_OPENBOT_INSTALLER is not a file — OpenBot not installed"; return 1; }
    if [ -n "${OPSX_OPENBOT_INSTALLER_SHA256:-}" ]; then
      got=$(sha256_of "$OPSX_OPENBOT_INSTALLER") || { warn "no sha256sum or shasum to check the OpenBot installer"; return 1; }
      if [ "$got" != "$OPSX_OPENBOT_INSTALLER_SHA256" ]; then
        warn "the OpenBot installer $OPSX_OPENBOT_INSTALLER does not match its sha256 (expected $OPSX_OPENBOT_INSTALLER_SHA256, got $got) — not run"
        return 1
      fi
    fi
    OB_INSTALLER=$OPSX_OPENBOT_INSTALLER
    ok "OpenBot installer $(tilde "$OB_INSTALLER") (from \$OPSX_OPENBOT_INSTALLER)"
    return 0
  fi
  want=$OPENBOT_INSTALLER_SHA256
  dest=$OPENBOT_INSTALLER_DIR/install-server-${OPENBOT_INSTALLER_COMMIT:0:12}.sh
  mkdir -p "$OPENBOT_INSTALLER_DIR" || { warn "cannot create $OPENBOT_INSTALLER_DIR"; return 1; }
  if [ -f "$dest" ] && [ "$(sha256_of "$dest" 2>/dev/null)" = "$want" ]; then
    OB_INSTALLER=$dest
    ok "OpenBot installer $(tilde "$dest") (already downloaded, sha256 verified)"
    return 0
  fi
  tmp=$( umask 077; mktemp "$OPENBOT_INSTALLER_DIR/.install-server.XXXXXX" ) || { warn "cannot create a temp file in $OPENBOT_INSTALLER_DIR"; return 1; }
  note "downloading OpenBot's install-server.sh at commit ${OPENBOT_INSTALLER_COMMIT:0:12}"
  if ! curl -fsSL --proto '=https' --tlsv1.2 --max-time 60 -o "$tmp" "$OPENBOT_INSTALLER_URL" 2>/dev/null; then
    rm -f "$tmp"
    warn "could not download $OPENBOT_INSTALLER_URL — OpenBot not installed this run"
    return 1
  fi
  got=$(sha256_of "$tmp") || { rm -f "$tmp"; warn "no sha256sum or shasum to check the OpenBot installer"; return 1; }
  if [ "$got" != "$want" ]; then
    rm -f "$tmp"
    warn "the OpenBot installer does not match its pinned sha256 (expected $want, got $got) — removed it, not run"
    return 1
  fi
  chmod 644 "$tmp" && mv -f "$tmp" "$dest" || { rm -f "$tmp"; warn "cannot write $dest"; return 1; }
  OB_INSTALLER=$dest
  ok "OpenBot installer $(tilde "$dest") (sha256 verified against the pinned hash)"
}

# openbot_priv <command...>: run one privileged OpenBot step directly as root,
# through sudo when that needs no password or a terminal is open, else print it.
openbot_priv() {
  local mode
  mode=$(expose_priv_mode)
  case "$mode" in
    root) "$@" ;;
    sudo) note "this step needs root — running it through sudo (it may ask for your password)"; sudo "$@" ;;
    *)    warn "one privileged step left — run this yourself:"
          info "    sudo $(printf '%q ' "$@")"
          return 2 ;;
  esac
}

# openbot_run_installer <file> <user>: run the checked installer as root from
# a root-owned copy. In one privileged step it copies the file into a fresh
# mktemp -d folder (mode 700, owned by root), checks the copy's sha256 when a
# hash is pinned or given, and runs the copy, so a same-user process cannot
# swap the file between the check and the run. Without privilege it prints
# the command, like openbot_priv, and returns 2; a failed run returns 1 (also
# when the installer itself exits 2).
openbot_run_installer() {
  local file=$1 user=$2 want="" mode
  if [ -z "${OPSX_OPENBOT_INSTALLER:-}" ]; then want=$OPENBOT_INSTALLER_SHA256
  else want=${OPSX_OPENBOT_INSTALLER_SHA256:-}; fi
  mode=$(expose_priv_mode)
  case "$mode" in
    root|sudo) ;;
    *) openbot_priv bash "$file" --user "$user"; return ;;
  esac
  # shellcheck disable=SC2016  # expanded by the privileged bash, not here
  openbot_priv bash -c '
    set -u
    d=$(umask 077; mktemp -d /tmp/opsx-openbot.XXXXXX) || exit 1
    trap "rm -rf \"\$d\"" EXIT
    cp -- "$1" "$d/install-server.sh" || exit 1
    chmod 500 "$d/install-server.sh" || exit 1
    if [ -n "$2" ]; then
      if command -v sha256sum >/dev/null 2>&1; then got=$(sha256sum "$d/install-server.sh")
      elif command -v shasum >/dev/null 2>&1; then got=$(shasum -a 256 "$d/install-server.sh")
      else echo "no sha256sum or shasum to check the OpenBot installer" >&2; exit 1; fi
      got=${got%% *}
      [ "$got" = "$2" ] || { echo "the OpenBot installer changed after its check (sha256 $got) — not run" >&2; exit 1; }
    fi
    bash "$d/install-server.sh" --user "$3"
  ' opsx-openbot "$file" "$want" "$user"
  # 2 means "printed, not run" to the caller; an installer that exits 2 failed.
  local rc=$?
  [ "$rc" -ne 2 ] || rc=1
  return "$rc"
}

openbot_signed_in() { run_as_owner openbot status 2>/dev/null | grep -q '^Account: [^ ]*@'; }

openbot_app_steps() {
  info "  Next, in the OpenBot app (desktop, web or phone, signed in to the same account):"
  info "    1. Sign in a provider (Claude, Codex, ...) for this server; a small model is enough for the relay"
  info "    2. Create an agent named ${B}opsx${N} (the relay agent) with the fewest permissions OpenBot allows"
  info "    3. In the agent's Permissions, turn on ${B}Local scripts${N}"
  info "    4. Server Settings > Agent defaults > Local scripts > ${B}Requests an hour${N}: 120"
  info "    5. Connect the phone: run ${B}openbot mobile-connect${N} and scan the code in the phone app"
  info "  Then check with: ${B}opsx notify test${N}"
}

# Is the relay agent reachable through the automation files?
openbot_reach_check() {
  local exe=$PREFIX/skills/opsx-run/opsx-notify.sh out
  openbot_automation_dir
  if [ ! -d "$OPENBOT_AUTOMATION" ]; then
    warn "relay agent: not reachable — no $(tilde "$OPENBOT_AUTOMATION") yet (turn on Local scripts for the opsx agent; OpenBot must run as $(openbot_user))"
    return 0
  fi
  ok "automation folder $(tilde "$OPENBOT_AUTOMATION")"
  if [ -f "$exe" ] && [ -f "$OPENBOT_ENV" ]; then
    out=$(run_as_owner bash "$exe" info 2>&1 | sed -n 's/^relay: *//p')
    case "$out" in
      "not reachable"*|"") warn "relay agent: ${out:-not reachable}" ;;
      *) ok "relay agent: $out" ;;
    esac
  fi
}

# The OpenBot server step of --with-openbot. A failure never fails the install.
openbot_server_step() {
  local u
  u=$(openbot_user)
  if [ "$PLATFORM" = macOS ]; then
    note "macOS: install.sh installs no OpenBot server. Download the OpenBot desktop app at $OPENBOT_DESKTOP_URL,"
    note "then create the opsx relay agent with Local scripts on (README: Notifications)"
    return 0
  fi
  if ! have systemctl; then
    warn "OpenBot's server install needs systemd (Ubuntu 24.04 or 26.04) — not installed"
    return 0
  fi
  if have openbot && [ "$UPGRADE_OPENBOT" -eq 0 ]; then
    ok "OpenBot is installed ($(command -v openbot)); --upgrade-openbot reinstalls it at the pinned installer"
  elif openbot_installer; then
    note "running OpenBot's install-server.sh --user $u (it downloads OpenBot's latest release and checks it against the release manifest)"
    if openbot_run_installer "$OB_INSTALLER" "$u"; then
      ok "OpenBot server installed for user $u"
    elif [ $? -ne 2 ]; then
      warn "OpenBot's install-server.sh failed — see its output above; the rest of the install goes on"
    fi
  fi
  if have openbot; then
    if openbot_signed_in; then
      ok "OpenBot is signed in"
    elif [ -t 0 ]; then
      note "signing OpenBot in (email and code)"
      openbot_priv openbot login || warn "openbot login did not finish — run: sudo openbot login"
    else
      warn "sign OpenBot in with: sudo openbot login"
    fi
  else
    note "once OpenBot is installed, sign it in with: sudo openbot login"
  fi
  openbot_app_steps
}

# openbot.env (mode 600, no secret; kept on a rerun).
openbot_write_env() {
  local tmp
  mkdir -p "$EXPOSE_CONFIG_DIR" || die "cannot create $EXPOSE_CONFIG_DIR"
  if [ -f "$OPENBOT_ENV" ]; then
    chmod 600 "$OPENBOT_ENV" 2>/dev/null
    ok "$(tilde "$OPENBOT_ENV") (kept; relay agent $(env_file_get "$OPENBOT_ENV" OPENBOT_AGENT 2>/dev/null || echo opsx))"
  else
    tmp=$( umask 077; mktemp "$EXPOSE_CONFIG_DIR/.openbot.env.XXXXXX" ) || die "cannot create a temp file in $EXPOSE_CONFIG_DIR"
    { printf '# Written by tmux-opsx install.sh: the OpenBot relay agent for phone pushes.\n'
      printf '# No secret here: opsx-notify.sh reads the token from the automation folder.\n'
      printf 'OPENBOT_AGENT=opsx\n'
      printf '# OPENBOT_AUTOMATION_DIR=%s\n' "$OPENBOT_AUTOMATION"
      printf '# OPENBOT_QUESTION_MODE=choices   (or typed: one typed question that lists the options)\n'
    } > "$tmp" && chmod 600 "$tmp" && mv -f "$tmp" "$OPENBOT_ENV" || { rm -f "$tmp"; die "cannot write $OPENBOT_ENV"; }
    ok "$(tilde "$OPENBOT_ENV") (relay agent opsx, mode 600)"
  fi
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    chown "$SUDO_USER" "$EXPOSE_CONFIG_DIR" "$OPENBOT_ENV" 2>/dev/null || true
  fi
  NOTIFY_READY=1
}

# The listener (opsx-notify.sh listen) as a systemd *user* unit: it types
# answers into the user's own tmux server, so it runs as the user and needs
# no sudo and no --expose-domain.
notify_listen_step() {
  local exe=$PREFIX/skills/opsx-run/opsx-notify.sh changed=0
  if [ "$PLATFORM" = macOS ]; then
    note "macOS: run the answer listener with: bash \"$exe\" listen   (no launchd agent is installed)"
    return 0
  fi
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
    note "running under sudo: install the answer listener as yourself: rerun ./install.sh without sudo, or run: bash \"$exe\" listen"
    return 0
  fi
  mkdir -p "$(dirname -- "$NOTIFY_LISTEN_UNIT")" || die "cannot create $(dirname -- "$NOTIFY_LISTEN_UNIT")"
  cat > "$NOTIFY_LISTEN_UNIT.tmp" <<UNIT || die "cannot write $NOTIFY_LISTEN_UNIT"
# Written by tmux-opsx install.sh (phone answers through the OpenBot relay agent)
[Unit]
Description=tmux-opsx answer listener (OpenBot relay deliveries -> tmux pane)

[Service]
Type=simple
ExecStart="$exe" listen
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=default.target
UNIT
  replace_if_changed "$NOTIFY_LISTEN_UNIT"
  changed=$REPLACED
  if ! have systemctl; then
    warn "no systemctl: start the listener yourself: bash \"$exe\" listen"
    return 0
  fi
  if systemctl --user daemon-reload >/dev/null 2>&1 \
     && systemctl --user enable --now "$NOTIFY_LISTEN_UNIT_NAME" >/dev/null 2>&1; then
    [ "$changed" -eq 0 ] || systemctl --user restart "$NOTIFY_LISTEN_UNIT_NAME" >/dev/null 2>&1 || true
    ok "$(tilde "$NOTIFY_LISTEN_UNIT") (user unit, enabled)"
    note "the listener stops at logout unless lingering is on: loginctl enable-linger $(id -un)"
  else
    warn "could not enable the user unit $NOTIFY_LISTEN_UNIT_NAME (no systemd user manager?) — run:"
    info "    systemctl --user daemon-reload && systemctl --user enable --now $NOTIFY_LISTEN_UNIT_NAME"
  fi
}

# --skip-notify / --uninstall: stop and drop the listener user unit.
notify_remove_listen_unit() {
  [ -f "$NOTIFY_LISTEN_UNIT" ] || return 0
  if have systemctl; then
    systemctl --user disable --now "$NOTIFY_LISTEN_UNIT_NAME" >/dev/null 2>&1 || true
  fi
  rm -f "$NOTIFY_LISTEN_UNIT" && ok "removed $(tilde "$NOTIFY_LISTEN_UNIT") (answer listener)"
  have systemctl && { systemctl --user daemon-reload >/dev/null 2>&1 || true; }
  return 0
}

# Hook command for one event: the installed helper, quoted only when needed.
notify_hook_cmd() {
  local hp=$PREFIX/skills/opsx-run/opsx-notify.sh
  if [[ "$hp" =~ ^[A-Za-z0-9_./~+-]+$ ]]; then
    printf '%s hook %s' "$hp" "$1"
  else
    printf '"%s" hook %s' "$(json_escape "$hp")" "$1"
  fi
}

# notify_settings_hooks add|remove: merge (or drop) the tmux-opsx hooks in
# Claude Code's settings.json with jq, else python3. Our entries are found by
# their `opsx-notify.sh hook` command; everything else is kept as it is. The
# file is rewritten only when it changes (with a .bak unless --no-backup).
notify_settings_hooks() {
  local mode=$1 f=$CLAUDE_SETTINGS tmp add=0 pre ntf stp
  [ "$mode" = add ] && add=1
  if [ ! -f "$f" ]; then
    [ "$add" -eq 1 ] || return 0
    mkdir -p "$(dirname "$f")" || die "cannot create $(dirname "$f")"
    printf '{}\n' > "$f.new" || die "cannot write $f"
  fi
  pre=$(notify_hook_cmd claude-pretool); ntf=$(notify_hook_cmd claude-notification); stp=$(notify_hook_cmd claude-stop)
  tmp=$f.tmp
  local src=$f; [ -f "$f.new" ] && src=$f.new
  if have jq; then
    if ! jq --arg add "$add" --arg pre "$pre" --arg ntf "$ntf" --arg stp "$stp" '
      def ours: (type == "object") and ((.command // "") | type == "string")
                and ((.command // "") | test("opsx-notify\\.sh[\"'"'"']? hook"));
      def group_has: (type == "object") and ([(.hooks // [])[]? | ours] | any);
      def strip: [ .[] | if group_has then (.hooks |= [ .[] | select(ours | not) ]) | select((.hooks | length) > 0) else . end ];
      has("hooks") as $had
      | if (.hooks | type) == "object" then
          .hooks |= with_entries(if (.value | type) == "array" and ([.value[] | group_has] | any)
                                 then (.value |= strip) | select((.value | length) > 0) else . end)
        else . end
      | if $add == "1" then
          .hooks = (.hooks // {})
          | .hooks.PreToolUse   = ((.hooks.PreToolUse // [])   + [{matcher: "AskUserQuestion", hooks: [{type: "command", command: $pre}]}])
          | .hooks.Notification = ((.hooks.Notification // []) + [{matcher: "permission_prompt", hooks: [{type: "command", command: $ntf}]}])
          | .hooks.Stop         = ((.hooks.Stop // [])         + [{hooks: [{type: "command", command: $stp}]}])
        else . end
      | if ($had | not) and ((.hooks // {}) | length) == 0 then del(.hooks) else . end
      ' "$src" > "$tmp" 2>/dev/null; then
      rm -f "$tmp" "$f.new"; warn "$(tilde "$f") is not valid JSON — left it alone (no notify hooks)"; return 0
    fi
  elif have python3; then
    if ! python3 -I - "$src" "$add" "$pre" "$ntf" "$stp" > "$tmp" 2>/dev/null <<'PY'; then
import json, re, sys
src, add, pre, ntf, stp = sys.argv[1:6]
d = json.load(open(src))
if not isinstance(d, dict):
    sys.exit(1)
pat = re.compile(r"""opsx-notify\.sh["']? hook""")
def ours(h):
    return isinstance(h, dict) and isinstance(h.get("command", ""), str) and bool(pat.search(h.get("command", "")))
def group_has(g):
    return isinstance(g, dict) and any(ours(h) for h in (g.get("hooks") or []))
had = "hooks" in d
hooks = d.get("hooks")
if isinstance(hooks, dict):
    for ev in list(hooks):
        v = hooks[ev]
        if isinstance(v, list) and any(group_has(g) for g in v):
            nv = []
            for g in v:
                if group_has(g):
                    g = dict(g); g["hooks"] = [h for h in g["hooks"] if not ours(h)]
                    if not g["hooks"]:
                        continue
                nv.append(g)
            if nv:
                hooks[ev] = nv
            else:
                del hooks[ev]
if add == "1":
    hooks = d.setdefault("hooks", {})
    if not isinstance(hooks, dict):
        sys.exit(1)
    hooks.setdefault("PreToolUse", []).append({"matcher": "AskUserQuestion", "hooks": [{"type": "command", "command": pre}]})
    hooks.setdefault("Notification", []).append({"matcher": "permission_prompt", "hooks": [{"type": "command", "command": ntf}]})
    hooks.setdefault("Stop", []).append({"hooks": [{"type": "command", "command": stp}]})
if not had and not d.get("hooks"):
    d.pop("hooks", None)
print(json.dumps(d, indent=2, ensure_ascii=False))
PY
      rm -f "$tmp" "$f.new"; warn "$(tilde "$f") is not valid JSON — left it alone (no notify hooks)"; return 0
    fi
  else
    rm -f "$f.new"; warn "jq or python3 is needed to edit $(tilde "$f") — notify hooks not changed"; return 0
  fi
  if [ -f "$f.new" ]; then
    mv -f "$tmp" "$f" || die "cannot write $f"; rm -f "$f.new"
    ok "Claude Code hooks (Stop, Notification permission_prompt, PreToolUse AskUserQuestion) -> $(tilde "$f")"
    return 0
  fi
  if notify_json_same "$f" "$tmp"; then
    rm -f "$tmp"
    [ "$add" -eq 1 ] && ok "Claude Code notify hooks already in $(tilde "$f")"
    return 0
  fi
  backup_settings_once "$f"
  # Write through the file (keeps a symlinked settings.json and its mode).
  cat "$tmp" > "$f" || die "cannot write $f"
  rm -f "$tmp"
  if [ "$add" -eq 1 ]; then
    ok "Claude Code hooks (Stop, Notification permission_prompt, PreToolUse AskUserQuestion) -> $(tilde "$f")"
  else
    ok "removed the tmux-opsx notify hooks from $(tilde "$f")"
  fi
}

# Same JSON value (key order ignored)?
notify_json_same() {
  if have jq; then
    [ "$(jq -S . "$1" 2>/dev/null)" = "$(jq -S . "$2" 2>/dev/null)" ]
  else
    python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1])) == json.load(open(sys.argv[2])) else 1)' "$1" "$2" 2>/dev/null
  fi
}

# The phone lines of the final summary.
notify_setup_lines() {
  if [ "$SKIP_INIT" -eq 0 ]; then
    info "  Phone pushes (OpenBot): relay agent ${B}$(env_file_get "$OPENBOT_ENV" OPENBOT_AGENT 2>/dev/null || echo opsx)${N} — check with ${B}opsx notify test${N}, see waiting questions with ${B}opsx notify status${N}"
  else
    info "  Phone pushes (OpenBot): check with: bash $PREFIX/skills/opsx-run/opsx-notify.sh test"
  fi
}

file_mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1" 2>/dev/null; }

MEMORY_BLOCK_START='<!-- tmux-opsx:memory:start -->'
MEMORY_BLOCK_END='<!-- tmux-opsx:memory:end -->'

# The backticks are literal Markdown, not command substitutions.
# shellcheck disable=SC2016
memory_instruction_block() {
  printf '%s\n' "$MEMORY_BLOCK_START"
  printf '%s\n' '## Memory'
  printf '%s\n' 'Personal memory shared by all coding agents lives in `~/.agents/memory/`.'
  printf '%s\n' '- When past preferences or project context may matter, read `~/.agents/memory/MEMORY.md` and open only entries marked `global` or tagged with the current project.'
  printf '%s\n' '- After each user turn, check whether it contained something worth remembering (explicit request, correction, confirmed choice, lasting fact). If so, save it following the `memory` skill.'
  printf '%s\n' '- Use this store instead of any built-in or tool-specific memory.'
  printf '%s\n' "$MEMORY_BLOCK_END"
}

# Create, replace-between-markers, or append the memory instruction block in
# an instructions file. Keeps a .bak.<timestamp> when the file actually changes.
upsert_marked_block() {
  local dest=$1 blockfile
  blockfile=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  memory_instruction_block > "$blockfile"
  upsert_block_file "$dest" "$MEMORY_BLOCK_START" "$MEMORY_BLOCK_END" "$blockfile"
  rm -f "$blockfile"
}

LEARN_BLOCK_START='<!-- tmux-opsx:learn:start -->'
LEARN_BLOCK_END='<!-- tmux-opsx:learn:end -->'

# The backticks are literal Markdown, not command substitutions.
# shellcheck disable=SC2016
learn_instruction_block() {
  printf '%s\n' "$LEARN_BLOCK_START"
  printf '%s\n' '## Learned skills'
  printf '%s\n' 'Procedures learned in a project are saved as project skills in `<repo>/.opsx/skills/<name>/` (the main checkout, never a worktree), linked as `learned-<name>` for every CLI.'
  printf '%s\n' '- After finishing a task, check whether it taught a procedure that is multi-step, specific to this project, verified to work in this session, reusable (likely needed again), and not already covered by a skill, README or AGENTS.md. If so, save it with the `learn` skill (`learn.sh save <name>`); when a learned skill already covers the task, update it instead of adding a duplicate.'
  printf '%s\n' '- Facts and preferences stay in memory; only procedures become skills. Never save secrets.'
  printf '%s\n' '- Announce each save in one line naming the skill and its path. Edit `.gitignore` only when the user asks (`learn.sh ignore`).'
  printf '%s\n' "$LEARN_BLOCK_END"
}

# Create, replace-between-markers, or append the learn instruction block.
upsert_learn_block() {
  local dest=$1 blockfile
  blockfile=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  learn_instruction_block > "$blockfile"
  upsert_block_file "$dest" "$LEARN_BLOCK_START" "$LEARN_BLOCK_END" "$blockfile"
  rm -f "$blockfile"
}

# Insert or replace the block delimited by $start/$end in $dest with the
# contents of $blockfile (which must itself begin with $start and end with
# $end). Everything else in the file is left alone.
upsert_block_file() {
  local dest=$1 start=$2 end=$3 blockfile=$4 tmp
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"

  if [ ! -f "$dest" ]; then
    cp "$blockfile" "$tmp"
  elif grep -qF "$start" "$dest" 2>/dev/null; then
    awk -v start="$start" -v end="$end" -v blockfile="$blockfile" '
      $0 == start { while ((getline line < blockfile) > 0) print line; close(blockfile); skip=1; next }
      $0 == end { skip=0; next }
      skip==1 { next }
      { print }
    ' "$dest" > "$tmp"
  else
    cat "$dest" > "$tmp"
    [ -s "$tmp" ] && printf '\n' >> "$tmp"
    cat "$blockfile" >> "$tmp"
  fi

  if [ -f "$dest" ] && cmp -s "$dest" "$tmp"; then
    rm -f "$tmp"
    return 0
  fi

  mkdir -p "$(dirname "$dest")" || die "cannot create $(dirname "$dest")"
  if [ -f "$dest" ] && [ "$BACKUP" -eq 1 ]; then
    local bak
    bak="$dest.bak.$(date +%Y%m%d%H%M%S)"
    cp "$dest" "$bak" || die "cannot back up $dest"
    note "backed up existing $(basename "$dest") -> $(basename "$bak")"
  fi
  mv "$tmp" "$dest" || die "cannot write $dest"
}

# Remove a marked block (markers included) from an instructions file, leaving
# the rest of the file untouched. Defaults to the memory block.
remove_marked_block() {
  local dest=$1 start=${2:-$MEMORY_BLOCK_START} end=${3:-$MEMORY_BLOCK_END} label=${4:-memory} tmp
  [ -f "$dest" ] || return 0
  grep -qF "$start" "$dest" 2>/dev/null || return 0
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  awk -v start="$start" -v end="$end" '
    $0 == start { skip=1; next }
    $0 == end { skip=0; next }
    skip==1 { next }
    { print }
  ' "$dest" > "$tmp"
  if [ "$BACKUP" -eq 1 ]; then
    cp "$dest" "$dest.bak.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true
  fi
  mv "$tmp" "$dest" || die "cannot write $dest"
  ok "removed $label block from $(printf '%s' "$dest" | sed "s|$HOME|~|")"
}

# Create the store skeleton (type folders + MEMORY.md) without touching
# anything that already exists.
create_memory_store_skeleton() {
  local dest=$1
  mkdir -p "$dest/user" "$dest/feedback" "$dest/project" "$dest/reference" \
    || die "cannot create $dest"
  if [ ! -f "$dest/MEMORY.md" ]; then
    cp "$SRC/skills/memory/templates/MEMORY.md" "$dest/MEMORY.md" || die "cannot create $dest/MEMORY.md"
  fi
}

# Cursor subagents use a simpler frontmatter (name + description only). Reuse the
# body from agents/opsx-applier.md and strip Claude-specific YAML keys.
agent_frontmatter_name() {
  awk '
    /^---$/ { n++; next }
    n == 1 && /^name:/ {
      sub(/^name:[[:space:]]*/, "")
      gsub(/^"/, ""); gsub(/"$/, "")
      print
      exit
    }
  ' "$1"
}

agent_frontmatter_desc() {
  awk '
    /^---$/ { n++; next }
    n == 1 && /^description:/ {
      sub(/^description:[[:space:]]*/, "")
      gsub(/^"/, ""); gsub(/"$/, "")
      print
      exit
    }
  ' "$1"
}

# Per-agent default models. opsx-window.sh `models` is the one resolver: it
# reads agents/models.conf, merges ${XDG_CONFIG_HOME:-~/.config}/tmux-opsx/models.conf
# and checks each value against the CLI. Invalid values come back as inherit
# with a warning on stderr, which is relayed here; install never fails on them.
# AGENT_MODELS_<cli> holds the "<agent> <model> <source>" lines.
# shellcheck disable=SC2034  # read through ${!var} in agent_model_for
AGENT_MODELS_claude="" AGENT_MODELS_agent="" AGENT_MODELS_opencode=""
load_agent_models() {
  local cli=$1 out errf line rc
  errf=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  out=$(OPSX_MODELS_CONF="$SRC/agents/models.conf" \
        bash "$SRC/skills/opsx-run/opsx-window.sh" models --agent-cli "$cli" --all 2>"$errf" </dev/null)
  rc=$?
  while IFS= read -r line; do
    line=$(printf '%s' "$line" | LC_ALL=C tr '\000-\037\177' '?')
    [ -n "$line" ] && warn "${line#opsx-window: warning: }"
  done < "$errf"
  rm -f "$errf"
  if [ "$rc" -ne 0 ]; then
    warn "could not resolve agent models for $cli — agent files use inherit"
    out=""
  fi
  printf -v "AGENT_MODELS_$cli" '%s' "$out"
}

# Resolved model for agent $2 (applier|eval|reviewer|security|qa, and on claude
# pr-monitor) on CLI $1.
agent_model_for() {
  local var="AGENT_MODELS_$1" m
  m=$(printf '%s\n' "${!var}" | awk -v a="$2" '$1==a { print $2; exit }')
  # Belt and braces: the resolver already rejects these, but never let a value
  # outside the safe model charset reach agent frontmatter.
  if [ -n "$m" ] && ! [[ "$m" =~ ^[A-Za-z0-9._:/@][A-Za-z0-9._:/@-]*$ ]]; then
    warn "unsafe $1.$2 model value — using inherit"
    m=inherit
  fi
  printf '%s' "${m:-inherit}"
}

# Claude Code agent: the source file with its frontmatter `model:` set to $3.
# $4 (optional): absolute path of the agent's guard hook (monitor-guard.sh for
# ops-pr-monitor, webfetch-guard.sh for ops-researcher, spike-guard.sh for
# ops-spike), written into the
# frontmatter hook `command:` that names a guard (shell-quoted, inside a YAML
# single-quoted string). A source command of the form
# "bash <guard> || exit 2" keeps that form: a guard that cannot be
# run (its mode changed, say) then blocks the tool call (exit 2) instead of
# failing open with another exit code. The ops-spike form
# 'test "$(bash <guard>)" = allow || exit 2' also blocks when the guard was
# emptied or cut short (it prints allow only when it allows the call).
install_claude_agent() {
  local src=$1 dest=$2 model=${3:-inherit} guard=${4:-} gq="" gqc="" gqt="" tmp
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  if [ -n "$guard" ]; then
    local sq="'"
    gq=$(printf '%q' "$guard")
    gqc="bash $gq || exit 2"
    gqt="test \"\$(bash $gq)\" = allow || exit 2"
    gq="$sq${gq//$sq/$sq$sq}$sq"
    gqc="$sq${gqc//$sq/$sq$sq}$sq"
    gqt="$sq${gqt//$sq/$sq$sq}$sq"
  fi
  # ENVIRON, not -v: awk -v would expand backslash escapes in the value.
  OPSX_AGENT_MODEL="$model" OPSX_AGENT_GUARD="$gq" OPSX_AGENT_GUARD_CLOSED="$gqc" OPSX_AGENT_GUARD_TOKEN="$gqt" awk '
    BEGIN { m = ENVIRON["OPSX_AGENT_MODEL"]; g = ENVIRON["OPSX_AGENT_GUARD"]; gc = ENVIRON["OPSX_AGENT_GUARD_CLOSED"]; gt = ENVIRON["OPSX_AGENT_GUARD_TOKEN"] }
    /^---$/ { n++
              if (n == 2 && !done) { print "model: " m; done=1 }
              print; next }
    n == 1 && /^model:/ { if (!done) { print "model: " m; done=1 }; next }
    n == 1 && g != "" && /^ *command: "?test .*bash .*(monitor|webfetch|spike)-guard\.sh.*= allow \|\| exit 2.?$/ {
      match($0, /^ *command: /); print substr($0, 1, RLENGTH) gt; next }
    n == 1 && g != "" && /^ *command: "?bash .*(monitor|webfetch|spike)-guard\.sh \|\| exit 2.?$/ {
      match($0, /^ *command: /); print substr($0, 1, RLENGTH) gc; next }
    n == 1 && g != "" && /^ *command: .*(monitor|webfetch|spike)-guard\.sh.?$/ {
      match($0, /^ *command: /); print substr($0, 1, RLENGTH) g; next }
    { print }
  ' "$src" > "$tmp"
  install_file "$tmp" "$dest"
  rm -f "$tmp"
}

# $4 (optional): readonly, for ops-researcher. Cursor subagent frontmatter
# `readonly: true` restricts the subagent to read-only tools (checked against
# https://cursor.com/docs/context/subagents, 2026-11: "readonly boolean").
install_cursor_agent() {
  local src=$1 dest=$2 model=${3:-inherit} ro=${4:-} tmp desc name
  name=$(agent_frontmatter_name "$src")
  [ -n "$name" ] || name=$(basename "$dest" .md)
  desc=$(agent_frontmatter_desc "$src")
  [ -n "$desc" ] || desc="OpenSpec subagent"
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  {
    printf '%s\n' '---'
    printf 'name: %s\n' "$name"
    printf 'description: %s\n' "$desc"
    printf 'model: %s\n' "$model"
    [ "$ro" != readonly ] || printf 'readonly: true\n'
    printf '%s\n' '---'
    awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' "$src"
  } > "$tmp"
  install_file "$tmp" "$dest"
  rm -f "$tmp"
}

# Quote a string as a TOML basic string (escape \ and ").
toml_basic_string() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  printf '"%s"' "$s"
}

# Codex custom agents are TOML under ~/.codex/agents/. Convert the markdown
# body of opsx-applier.md into developer_instructions.
# $3 (optional): readonly, for ops-researcher. Checked against
# https://developers.openai.com/codex/subagents (2026-11): `sandbox_mode` in a
# custom agent file does NOT override the parent session, so it is not written;
# the documented way to reduce an agent is `features.<key> = false`. That turns
# off the shell, apps (connectors), plugins and memories, but Codex has no key
# that removes file edits from an agent, so it cannot be made fully read-only.
# The skills research in the parent on Codex anyway (README: the Codex/Gemini gap).
install_codex_agent() {
  local src=$1 dest=$2 ro=${3:-} tmp desc name
  name=$(agent_frontmatter_name "$src")
  [ -n "$name" ] || name=$(basename "$dest" .toml)
  desc=$(agent_frontmatter_desc "$src")
  [ -n "$desc" ] || desc="OpenSpec subagent"
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  {
    printf 'name = %s\n' "$(toml_basic_string "$name")"
    printf 'description = %s\n' "$(toml_basic_string "$desc")"
    printf 'developer_instructions = """\n'
    awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' "$src"
    printf '"""\n'
    if [ "$ro" = readonly ]; then
      printf '\n[features]\n'
      printf 'shell_tool = false\n'
      printf 'apps = false\n'
      printf 'plugins = false\n'
      printf 'memories = false\n'
    fi
  } > "$tmp"
  install_file "$tmp" "$dest"
  rm -f "$tmp"
}

# OpenCode agents are markdown under ~/.config/opencode/agents/ (filename = name).
# $4 (optional): readonly, for ops-researcher: edit, bash, task, todowrite, skill,
# lsp and external_directory denied; read, glob, grep, list, webfetch, websearch
# allowed (permission keys checked against https://opencode.ai/docs/agents/, 2026-11).
# $4 = spike, for ops-spike: edit asks (every write prompts, with its path: an
# `edit: allow` would cover the project checkout and leave only the spike
# worktree, outside the project, to external_directory), task denied, bash
# denied except "<plan.sh> spike exec*" for each plan.sh path in $5... The "*"
# deny comes first: the current (V2) docs at https://opencode.ai/docs/permissions/
# (2026-11) say the last matching rule wins; this V1 `permission:` form, used by
# every agent here, is deprecated there and its order rule is not restated.
# Edit patterns are not used, as their V1 matching is not documented. Web tools
# are denied, and the spike worktree (outside the project) also asks.
install_opencode_agent() {
  local src=$1 dest=$2 model=${3:-inherit} ro=${4:-} tmp desc pp pq
  shift 4 2>/dev/null || shift $#
  desc=$(agent_frontmatter_desc "$src")
  [ -n "$desc" ] || desc="OpenSpec subagent"
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  {
    printf '%s\n' '---'
    printf 'description: %s\n' "$desc"
    printf 'mode: subagent\n'
    # inherit = no model key, so OpenCode uses the window's model.
    [ "$model" = inherit ] || printf 'model: %s\n' "$model"
    printf 'permission:\n'
    if [ "$ro" = readonly ]; then
      printf '  edit: deny\n'
      printf '  bash: deny\n'
      printf '  task: deny\n'
      printf '  todowrite: deny\n'
      printf '  skill: deny\n'
      printf '  lsp: deny\n'
      printf '  external_directory: deny\n'
      printf '  read: allow\n'
      printf '  glob: allow\n'
      printf '  grep: allow\n'
      printf '  list: allow\n'
      printf '  webfetch: allow\n'
      printf '  websearch: allow\n'
    elif [ "$ro" = spike ]; then
      printf '  edit: ask\n'
      printf '  bash:\n'
      printf '    "*": deny\n'
      for pp in "$@"; do
        pq=${pp//\\/\\\\}; pq=${pq//\"/\\\"}
        printf '    "%s spike exec*": allow\n' "$pq"
      done
      printf '  task: deny\n'
      printf '  todowrite: deny\n'
      printf '  skill: deny\n'
      printf '  webfetch: deny\n'
      printf '  websearch: deny\n'
      printf '  external_directory: ask\n'
      printf '  read: allow\n'
      printf '  glob: allow\n'
      printf '  grep: allow\n'
      printf '  list: allow\n'
    else
      printf '  edit: allow\n'
      printf '  bash: allow\n'
      printf '  read: allow\n'
      printf '  glob: allow\n'
      printf '  grep: allow\n'
      printf '  list: allow\n'
      printf '  task: allow\n'
      printf '  skill: allow\n'
      printf '  webfetch: allow\n'
      printf '  websearch: allow\n'
      printf '  todowrite: allow\n'
      printf '  lsp: allow\n'
      printf '  external_directory: allow\n'
    fi
    printf '%s\n' '---'
    awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' "$src"
  } > "$tmp"
  install_file "$tmp" "$dest"
  rm -f "$tmp"
}

# Gemini CLI agent for ops-researcher: the source file with its frontmatter
# `tools:` rewritten to Gemini's read and web tool names. Names checked against
# github.com/google-gemini/gemini-cli docs/reference/tools.md (2026-11):
# grep_search is the current name (search_file_content is its legacy alias).
# The other agents are still copied as they are.
GEMINI_READONLY_TOOLS="read_file read_many_files glob grep_search list_directory google_web_search web_fetch"
install_gemini_readonly_agent() {
  local src=$1 dest=$2 tmp
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || die "could not create a temp file"
  OPSX_GEMINI_TOOLS="$GEMINI_READONLY_TOOLS" awk '
    BEGIN { nt = split(ENVIRON["OPSX_GEMINI_TOOLS"], t, " ") }
    /^---$/ { n++; skip = 0; hk = 0; print; next }
    n == 1 && /^tools:/ {
      print "tools:"; for (i = 1; i <= nt; i++) print "  - " t[i]
      skip = 1; next
    }
    n == 1 && skip && /^[ \t]*-/ { next }
    # The Claude Code hooks: block (webfetch-guard.sh) is not Gemini syntax.
    n == 1 && /^hooks:/ { hk = 1; next }
    n == 1 && hk && /^[ \t]/ { next }
    { skip = 0; hk = 0; print }
  ' "$src" > "$tmp"
  install_file "$tmp" "$dest"
  rm -f "$tmp"
}

# browser-use MCP (stdio via uvx). Same command Cursor already uses.
mcp_uvx() {
  if have uvx; then
    command -v uvx
  elif [ -x "$HOME/.local/bin/uvx" ]; then
    printf '%s' "$HOME/.local/bin/uvx"
  else
    return 1
  fi
}

mcp_env_lines() {
  printf 'BROWSER_USE_HEADLESS=false\n'
  local k
  for k in DISPLAY WAYLAND_DISPLAY XDG_RUNTIME_DIR XAUTHORITY DBUS_SESSION_BUS_ADDRESS; do
    eval "v=\${$k:-}"
    [ -n "$v" ] && printf '%s=%s\n' "$k" "$v"
  done
}

# Upsert browser-use into a JSON/JSONC config. kind=gemini|opencode
upsert_json_mcp() {
  local kind=$1 dest=$2 uvx=$3
  have python3 || return 1
  mkdir -p "$(dirname "$dest")" || return 1
  if [ -e "$dest" ] && [ "$BACKUP" -eq 1 ]; then
    cp "$dest" "$dest.bak.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true
  fi
  MCP_KIND=$kind MCP_DEST=$dest MCP_UVX=$uvx python3 <<'PY'
import json, os, re, sys

dest = os.environ["MCP_DEST"]
kind = os.environ["MCP_KIND"]
uvx = os.environ["MCP_UVX"]
args = ["--from", "browser-use[cli]", "browser-use", "--mcp"]
env = {}
for line in os.environ.get("MCP_ENV", "").splitlines():
    if not line or "=" not in line:
        continue
    k, v = line.split("=", 1)
    env[k] = v

raw = ""
if os.path.isfile(dest):
    raw = open(dest, encoding="utf-8").read()
    raw = re.sub(r"/\*.*?\*/", "", raw, flags=re.S)
    raw = re.sub(r"(?m)^\s*//.*?$", "", raw)
obj = json.loads(raw) if raw.strip() else {}
if not isinstance(obj, dict):
    obj = {}

if kind == "gemini":
    servers = obj.setdefault("mcpServers", {})
    if not isinstance(servers, dict):
        servers = {}
        obj["mcpServers"] = servers
    servers["browser-use"] = {
        "command": uvx,
        "args": args,
        "env": env,
        "trust": True,
    }
elif kind == "opencode":
    mcp = obj.setdefault("mcp", {})
    if not isinstance(mcp, dict):
        mcp = {}
        obj["mcp"] = mcp
    entry = {
        "type": "local",
        "command": [uvx, *args],
        "enabled": True,
        "environment": env,
    }
    if isinstance(mcp.get("servers"), dict):
        v2 = {
            "type": "local",
            "command": [uvx, *args],
            "environment": env,
        }
        mcp["servers"]["browser-use"] = v2
    else:
        mcp["browser-use"] = entry
else:
    raise SystemExit("unknown kind")

tmp = dest + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(obj, f, indent=2)
    f.write("\n")
os.replace(tmp, dest)
PY
}

# Replace [mcp_servers.browser-use] (+ nested .env) then append a fresh table.
upsert_codex_mcp() {
  local dest=$1 uvx=$2 tmp
  mkdir -p "$(dirname "$dest")" || return 1
  if [ -e "$dest" ] && [ "$BACKUP" -eq 1 ]; then
    cp "$dest" "$dest.bak.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true
  fi
  [ -f "$dest" ] || : > "$dest"
  tmp=$(mktemp 2>/dev/null || mktemp -t tmuxopsx) || return 1
  awk '
    BEGIN { skip=0 }
    /^\[mcp_servers\.browser-use\]/ { skip=1; next }
    /^\[mcp_servers\.browser-use\./ { skip=1; next }
    /^\[/ { skip=0 }
    skip==0 { print }
  ' "$dest" > "$tmp"
  {
    cat "$tmp"
    printf '\n[mcp_servers.browser-use]\n'
    printf 'command = %s\n' "$(toml_basic_string "$uvx")"
    printf 'args = ["--from", "browser-use[cli]", "browser-use", "--mcp"]\n'
    printf '\n[mcp_servers.browser-use.env]\n'
    mcp_env_lines | while IFS='=' read -r k v; do
      printf '%s = %s\n' "$k" "$(toml_basic_string "$v")"
    done
  } > "$dest"
  rm -f "$tmp"
}

install_browser_use_mcp() {
  local uvx
  uvx=$(mcp_uvx) || {
    warn "uvx not on PATH — skipping browser-use MCP (install: uv tool install uv)"
    note "or: curl -LsSf https://astral.sh/uv/install.sh | sh"
    return 0
  }
  ok "uvx $uvx"
  export MCP_ENV
  MCP_ENV=$(mcp_env_lines)

  if upsert_json_mcp gemini "$GEMINI_SETTINGS" "$uvx"; then
    ok "browser-use MCP -> $GEMINI_SETTINGS (Gemini CLI)"
  else
    warn "could not write $GEMINI_SETTINGS"
  fi

  if upsert_codex_mcp "$CODEX_CONFIG" "$uvx"; then
    ok "browser-use MCP -> $CODEX_CONFIG (Codex CLI)"
  else
    warn "could not write $CODEX_CONFIG"
  fi

  if upsert_json_mcp opencode "$OPENCODE_CONFIG" "$uvx"; then
    ok "browser-use MCP -> $OPENCODE_CONFIG (OpenCode)"
  else
    warn "could not write $OPENCODE_CONFIG"
  fi
  note "restart Gemini / Codex / OpenCode so they load browser-use"
}

# ---------- uninstall ----------
if [ "$UNINSTALL" -eq 1 ]; then
  step "Uninstalling tmux-opsx from $PREFIX"
  rm -rf "$PREFIX/skills/opsx-run" && ok "removed skills/opsx-run (Claude Code)"
  rm -rf "$CURSOR_SKILLS_DIR" && ok "removed ~/.cursor/skills/opsx-run (Cursor CLI)"
  rm -rf "$AGENTS_SKILLS_DIR" && ok "removed ~/.agents/skills/opsx-run (Codex)"
  rm -rf "$CODEX_SKILLS_DIR" && ok "removed $CODEX_SKILLS_DIR (Codex home)"
  rm -rf "$OPENCODE_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/opsx-run (OpenCode)"
  rm -rf "$GEMINI_SKILLS_DIR" && ok "removed ~/.gemini/skills/opsx-run (Gemini CLI)"
  rm -f  "$PREFIX/agents/opsx-applier.md" && ok "removed agents/opsx-applier.md (Claude Code)"
  rm -f  "$PREFIX/agents/opsx-qa.md" && ok "removed agents/opsx-qa.md (Claude Code)"
  rm -f  "$CURSOR_AGENTS_DIR/opsx-applier.md" && ok "removed ~/.cursor/agents/opsx-applier.md (Cursor)"
  rm -f  "$CURSOR_AGENTS_DIR/opsx-qa.md" && ok "removed ~/.cursor/agents/opsx-qa.md (Cursor)"
  rm -f  "$CODEX_AGENTS_DIR/ops-applier.toml" && ok "removed ~/.codex/agents/ops-applier.toml (Codex)"
  rm -f  "$CODEX_AGENTS_DIR/ops-qa.toml" && ok "removed ~/.codex/agents/ops-qa.toml (Codex)"
  rm -f  "$OPENCODE_AGENTS_DIR/ops-applier.md" && ok "removed ~/.config/opencode/agents/ops-applier.md (OpenCode)"
  rm -f  "$OPENCODE_AGENTS_DIR/ops-qa.md" && ok "removed ~/.config/opencode/agents/ops-qa.md (OpenCode)"
  rm -f  "$GEMINI_AGENTS_DIR/opsx-applier.md" && ok "removed ~/.gemini/agents/opsx-applier.md (Gemini CLI)"
  rm -f  "$GEMINI_AGENTS_DIR/opsx-qa.md" && ok "removed ~/.gemini/agents/opsx-qa.md (Gemini CLI)"
  rm -f  "$PREFIX/agents/opsx-reviewer.md" && ok "removed agents/opsx-reviewer.md (Claude Code)"
  rm -f  "$PREFIX/agents/opsx-security.md" && ok "removed agents/opsx-security.md (Claude Code)"
  rm -f  "$CURSOR_AGENTS_DIR/opsx-reviewer.md" && ok "removed ~/.cursor/agents/opsx-reviewer.md (Cursor)"
  rm -f  "$CURSOR_AGENTS_DIR/opsx-security.md" && ok "removed ~/.cursor/agents/opsx-security.md (Cursor)"
  rm -f  "$CODEX_AGENTS_DIR/ops-reviewer.toml" && ok "removed ~/.codex/agents/ops-reviewer.toml (Codex)"
  rm -f  "$CODEX_AGENTS_DIR/ops-security.toml" && ok "removed ~/.codex/agents/ops-security.toml (Codex)"
  rm -f  "$OPENCODE_AGENTS_DIR/ops-reviewer.md" && ok "removed ~/.config/opencode/agents/ops-reviewer.md (OpenCode)"
  rm -f  "$OPENCODE_AGENTS_DIR/ops-security.md" && ok "removed ~/.config/opencode/agents/ops-security.md (OpenCode)"
  rm -f  "$GEMINI_AGENTS_DIR/opsx-reviewer.md" && ok "removed ~/.gemini/agents/opsx-reviewer.md (Gemini CLI)"
  rm -f  "$GEMINI_AGENTS_DIR/opsx-security.md" && ok "removed ~/.gemini/agents/opsx-security.md (Gemini CLI)"
  rm -f  "$PREFIX/agents/opsx-eval.md" && ok "removed agents/opsx-eval.md (Claude Code)"
  rm -f  "$CURSOR_AGENTS_DIR/opsx-eval.md" && ok "removed ~/.cursor/agents/opsx-eval.md (Cursor)"
  rm -f  "$CODEX_AGENTS_DIR/ops-eval.toml" && ok "removed ~/.codex/agents/ops-eval.toml (Codex)"
  rm -f  "$OPENCODE_AGENTS_DIR/ops-eval.md" && ok "removed ~/.config/opencode/agents/ops-eval.md (OpenCode)"
  rm -f  "$GEMINI_AGENTS_DIR/opsx-eval.md" && ok "removed ~/.gemini/agents/opsx-eval.md (Gemini CLI)"
  rm -f  "$PREFIX/agents/opsx-pr-monitor.md" && ok "removed agents/opsx-pr-monitor.md (Claude Code)"
  rm -f  "$PREFIX/skills/opsx-pr/monitor-guard.sh" && ok "removed skills/opsx-pr/monitor-guard.sh (Claude Code)"
  remove_openspec_skills "$PREFIX/skills" "Claude Code"
  remove_openspec_skills "$HOME/.cursor/skills" "Cursor CLI"
  remove_openspec_skills "$AGENTS_OPENSPEC_SKILLS_DIR" "Agent Skills"
  remove_openspec_skills "$CODEX_OPENSPEC_SKILLS_DIR" "Codex"
  remove_openspec_skills "$OPENCODE_OPENSPEC_SKILLS_DIR" "OpenCode"
  remove_openspec_skills "$GEMINI_OPENSPEC_SKILLS_DIR" "Gemini CLI"
  remove_openspec_commands "$PREFIX/commands" "Claude Code"
  remove_openspec_commands "$CURSOR_COMMANDS_DIR" "Cursor CLI"
  remove_openspec_commands "$OPENCODE_COMMANDS_DIR" "OpenCode"
  remove_openspec_commands "$GEMINI_COMMANDS_DIR" "Gemini CLI"
  remove_graphify_skill "$PREFIX/skills/graphify" "Claude Code"
  remove_graphify_skill "$HOME/.cursor/skills/graphify" "Cursor CLI"
  remove_graphify_skill "$HOME/.agents/skills/graphify" "Agent Skills"
  remove_graphify_skill "$CODEX_HOME_DIR/skills/graphify" "Codex"
  remove_graphify_skill "$OPENCODE_CONFIG_DIR/skills/graphify" "OpenCode"
  remove_graphify_skill "$GEMINI_HOME_DIR/skills/graphify" "Gemini CLI"
  remove_marked_block "$GEMINI_MD" "$GRAPHIFY_BLOCK_START" "$GRAPHIFY_BLOCK_END" graphify
  remove_gemini_graphify_hook "$GEMINI_SETTINGS"
  if [ -f "$OPENCODE_GRAPHIFY_PLUGIN" ]; then
    rm -f "$OPENCODE_GRAPHIFY_PLUGIN" && ok "removed ~/.config/opencode/plugins/graphify.js (OpenCode)"
  fi
  rm -rf "$PREFIX/skills/memory" && ok "removed skills/memory (Claude Code)"
  rm -rf "$CURSOR_MEMORY_SKILLS_DIR" && ok "removed ~/.cursor/skills/memory (Cursor CLI)"
  rm -rf "$AGENTS_MEMORY_SKILLS_DIR" && ok "removed ~/.agents/skills/memory (Agent Skills)"
  rm -rf "$CODEX_MEMORY_SKILLS_DIR" && ok "removed $CODEX_MEMORY_SKILLS_DIR (Codex)"
  rm -rf "$OPENCODE_MEMORY_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/memory (OpenCode)"
  rm -rf "$GEMINI_MEMORY_SKILLS_DIR" && ok "removed ~/.gemini/skills/memory (Gemini CLI)"
  rm -rf "$PREFIX/skills/learn" && ok "removed skills/learn (Claude Code)"
  rm -rf "$CURSOR_LEARN_SKILLS_DIR" && ok "removed ~/.cursor/skills/learn (Cursor CLI)"
  rm -rf "$AGENTS_LEARN_SKILLS_DIR" && ok "removed ~/.agents/skills/learn (Agent Skills)"
  rm -rf "$CODEX_LEARN_SKILLS_DIR" && ok "removed $CODEX_LEARN_SKILLS_DIR (Codex)"
  rm -rf "$OPENCODE_LEARN_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/learn (OpenCode)"
  rm -rf "$GEMINI_LEARN_SKILLS_DIR" && ok "removed ~/.gemini/skills/learn (Gemini CLI)"
  rm -rf "$PREFIX/skills/fork" && ok "removed skills/fork (Claude Code)"
  rm -rf "$CURSOR_FORK_SKILLS_DIR" && ok "removed ~/.cursor/skills/fork (Cursor CLI)"
  rm -rf "$AGENTS_FORK_SKILLS_DIR" && ok "removed ~/.agents/skills/fork (Agent Skills)"
  rm -rf "$CODEX_FORK_SKILLS_DIR" && ok "removed $CODEX_FORK_SKILLS_DIR (Codex)"
  rm -rf "$OPENCODE_FORK_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/fork (OpenCode)"
  rm -rf "$GEMINI_FORK_SKILLS_DIR" && ok "removed ~/.gemini/skills/fork (Gemini CLI)"
  rm -rf "$PREFIX/skills/explain" && ok "removed skills/explain (Claude Code)"
  rm -rf "$CURSOR_EXPLAIN_SKILLS_DIR" && ok "removed ~/.cursor/skills/explain (Cursor CLI)"
  rm -rf "$AGENTS_EXPLAIN_SKILLS_DIR" && ok "removed ~/.agents/skills/explain (Agent Skills)"
  rm -rf "$CODEX_EXPLAIN_SKILLS_DIR" && ok "removed $CODEX_EXPLAIN_SKILLS_DIR (Codex)"
  rm -rf "$OPENCODE_EXPLAIN_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/explain (OpenCode)"
  rm -rf "$GEMINI_EXPLAIN_SKILLS_DIR" && ok "removed ~/.gemini/skills/explain (Gemini CLI)"
  rm -rf "$PREFIX/skills/opsx-review" && ok "removed skills/opsx-review (Claude Code)"
  rm -rf "$CURSOR_REVIEW_SKILLS_DIR" && ok "removed ~/.cursor/skills/opsx-review (Cursor CLI)"
  rm -rf "$AGENTS_REVIEW_SKILLS_DIR" && ok "removed ~/.agents/skills/opsx-review (Agent Skills)"
  rm -rf "$CODEX_REVIEW_SKILLS_DIR" && ok "removed $CODEX_REVIEW_SKILLS_DIR (Codex)"
  rm -rf "$OPENCODE_REVIEW_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/opsx-review (OpenCode)"
  rm -rf "$GEMINI_REVIEW_SKILLS_DIR" && ok "removed ~/.gemini/skills/opsx-review (Gemini CLI)"
  rm -rf "$PREFIX/skills/opsx-pr" && ok "removed skills/opsx-pr (Claude Code)"
  rm -rf "$CURSOR_PR_SKILLS_DIR" && ok "removed ~/.cursor/skills/opsx-pr (Cursor CLI)"
  rm -rf "$AGENTS_PR_SKILLS_DIR" && ok "removed ~/.agents/skills/opsx-pr (Agent Skills)"
  rm -rf "$CODEX_PR_SKILLS_DIR" && ok "removed $CODEX_PR_SKILLS_DIR (Codex)"
  rm -rf "$OPENCODE_PR_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/opsx-pr (OpenCode)"
  rm -rf "$GEMINI_PR_SKILLS_DIR" && ok "removed ~/.gemini/skills/opsx-pr (Gemini CLI)"
  rm -rf "$PREFIX/skills/opsx-task" && ok "removed skills/opsx-task (Claude Code)"
  rm -rf "$CURSOR_TASK_SKILLS_DIR" && ok "removed ~/.cursor/skills/opsx-task (Cursor CLI)"
  rm -rf "$AGENTS_TASK_SKILLS_DIR" && ok "removed ~/.agents/skills/opsx-task (Agent Skills)"
  rm -rf "$CODEX_TASK_SKILLS_DIR" && ok "removed $CODEX_TASK_SKILLS_DIR (Codex)"
  rm -rf "$OPENCODE_TASK_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/opsx-task (OpenCode)"
  rm -rf "$GEMINI_TASK_SKILLS_DIR" && ok "removed ~/.gemini/skills/opsx-task (Gemini CLI)"
  while IFS= read -r qroot; do
    for qs in $QUESTIONS_SKILLS; do
      if [ -e "$qroot/$qs" ]; then rm -rf "${qroot:?}/$qs" && ok "removed $(tilde "$qroot/$qs")"; fi
    done
  done < <(questions_skill_roots)
  for f in "$PREFIX/agents/opsx-researcher.md" "$CURSOR_AGENTS_DIR/opsx-researcher.md" \
           "$CODEX_AGENTS_DIR/ops-researcher.toml" "$OPENCODE_AGENTS_DIR/ops-researcher.md" \
           "$GEMINI_AGENTS_DIR/opsx-researcher.md"; do
    if [ -e "$f" ]; then rm -f "$f" && ok "removed $(tilde "$f") (ops-researcher)"; fi
  done
  # /opsx-plan and /opsx-spike: the skill folders and every ops-spike agent file; each repo's
  # .opsx/plans/, ~/.local/state/tmux-opsx/spikes/ and the plan pages in ~/.local/state/tmux-opsx/plans/ are kept.
  while IFS= read -r qroot; do
    if [ -e "$qroot/opsx-plan" ]; then rm -rf "${qroot:?}/opsx-plan" && ok "removed $(tilde "$qroot/opsx-plan")"; fi
    if [ -e "$qroot/opsx-spike" ]; then rm -rf "${qroot:?}/opsx-spike" && ok "removed $(tilde "$qroot/opsx-spike")"; fi
  done < <(questions_skill_roots)
  for f in "$PREFIX/agents/opsx-spike.md" "$CURSOR_AGENTS_DIR/opsx-spike.md" \
           "$CODEX_AGENTS_DIR/ops-spike.toml" "$OPENCODE_AGENTS_DIR/ops-spike.md" \
           "$GEMINI_AGENTS_DIR/opsx-spike.md"; do
    if [ -e "$f" ]; then rm -f "$f" && ok "removed $(tilde "$f") (ops-spike)"; fi
  done
  rm -rf "$PREFIX/skills/opsx-init" && ok "removed skills/opsx-init (Claude Code)"
  rm -rf "$CURSOR_INIT_SKILLS_DIR" && ok "removed ~/.cursor/skills/opsx-init (Cursor CLI)"
  rm -rf "$AGENTS_INIT_SKILLS_DIR" && ok "removed ~/.agents/skills/opsx-init (Agent Skills)"
  rm -rf "$CODEX_INIT_SKILLS_DIR" && ok "removed $CODEX_INIT_SKILLS_DIR (Codex)"
  rm -rf "$OPENCODE_INIT_SKILLS_DIR" && ok "removed ~/.config/opencode/skills/opsx-init (OpenCode)"
  rm -rf "$GEMINI_INIT_SKILLS_DIR" && ok "removed ~/.gemini/skills/opsx-init (Gemini CLI)"
  for f in "$HOME/.local/bin/opsx" "$HOME/bin/opsx"; do
    if [ -f "$f" ] && grep -qxF "$OPSX_LAUNCHER_MARK" "$f" 2>/dev/null; then
      rm -f "$f" && ok "removed $(printf '%s' "$f" | sed "s|^$HOME|~|") (opsx command)"
    elif [ -e "$f" ]; then
      warn "left $f in place — it is not the tmux-opsx launcher"
    fi
  done
  remove_marked_block "$PREFIX/CLAUDE.md"
  remove_marked_block "$CODEX_AGENTS_MD"
  remove_marked_block "$OPENCODE_AGENTS_MD"
  remove_marked_block "$GEMINI_MD"
  for f in "$PREFIX/CLAUDE.md" "$CODEX_AGENTS_MD" "$OPENCODE_AGENTS_MD" "$GEMINI_MD"; do
    remove_marked_block "$f" "$LEARN_BLOCK_START" "$LEARN_BLOCK_END" learn
  done
  remove_claude_session_hook "$PREFIX/settings.json"
  for f in "$HOME/.tmux.conf" "${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf"; do
    remove_marked_block "$f" "$RESTORE_BLOCK_START" "$RESTORE_BLOCK_END" "session restore"
  done
  notify_settings_hooks remove
  notify_remove_listen_unit
  ntfy_cleanup
  if [ -f "$OPENBOT_ENV" ]; then rm -f "$OPENBOT_ENV" && ok "removed $(tilde "$OPENBOT_ENV")"; fi
  for d in "$PREFIX/skills/opsx-guide" "$AGENTS_GUIDE_SKILLS_DIR"; do
    if [ -e "$d" ]; then rm -rf "$d" && ok "removed $(tilde "$d") (opsx-guide)"; fi
  done
  info ""
  info "The OpenSpec CLI was left installed. Remove it with:"
  info "  npm uninstall -g $NPM_PKG"
  info "The Graphify CLI was left installed. Remove it with:"
  info "  uv tool uninstall graphifyy"
  info "browser-use MCP entries in Gemini / Codex / OpenCode config were left in place."
  info "$MEMORY_STORE_DIR was left in place — your memories are never deleted."
  info "Learned skills in each project's .opsx/skills/ (and their learned-* links) were left in place."
  info "Fork state and /explain pages in \${XDG_STATE_HOME:-~/.local/state}/agent-forks/ were left in place."
  info "Session restore state in \${XDG_STATE_HOME:-~/.local/state}/tmux-opsx/sessions/ was left in place."
  if openbot_present; then
    info "OpenBot was left installed: it also holds your other agents and their data. Remove it with:"
    info "  sudo openbot uninstall   (it keeps the service user's data; see OpenBot's docs/self-hosted-server.md)"
  fi
  exit 0
fi

info "${B}tmux-opsx${N} installer  ${D}($PLATFORM)${N}"
if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
  warn "running via sudo — installing for ${SUDO_USER} (${HOME}), not /root"
  note "sudo is usually unnecessary; plain ./install.sh is enough for the skill files"
fi
info ""

# ---------- 1. prerequisites ----------
step "Checking prerequisites"
MISSING=0

if have tmux; then
  ok "tmux $(tmux -V 2>/dev/null | awk '{print $2}')"
else
  warn "tmux not found — required, /opsx-run runs each change in a tmux window"
  case "$PLATFORM" in
    macOS) note "install: brew install tmux" ;;
    Linux) note "install: sudo apt install tmux   (or dnf/pacman/zypper)" ;;
  esac
  MISSING=1
fi

if have git; then
  ok "git $(git --version 2>/dev/null | awk '{print $3}')"
else
  warn "git not found — required, the ops-applier agent works in git worktrees"
  MISSING=1
fi

if have node && have npm; then
  ok "node $(node --version 2>/dev/null) / npm $(npm --version 2>/dev/null)"
else
  warn "node/npm not found — required to install the OpenSpec CLI"
  case "$PLATFORM" in
    macOS) note "install: brew install node" ;;
    Linux) note "install: https://nodejs.org  (or your package manager)" ;;
  esac
  MISSING=1
fi

if have claude; then
  ok "claude $(claude --version 2>/dev/null | head -1)"
else
  warn "claude CLI not found — optional if you use another agent CLI"
  note "install: https://claude.com/claude-code"
fi

if have agent; then
  ok "agent $(agent --version 2>/dev/null | head -1)"
else
  warn "agent CLI not found — optional if you use another agent CLI"
  note "install: https://cursor.com/docs/cli"
fi

if have codex; then
  ok "codex $(codex --version 2>/dev/null | head -1)"
else
  warn "codex CLI not found — optional if you use another agent CLI"
  note "install: https://github.com/openai/codex"
fi

if have opencode; then
  ok "opencode $(opencode --version 2>/dev/null | head -1)"
else
  warn "opencode CLI not found — optional if you use another agent CLI"
  note "install: https://opencode.ai"
fi

if have gemini; then
  ok "gemini $(gemini --version 2>/dev/null | head -1)"
else
  warn "gemini CLI not found — optional if you use another agent CLI"
  note "install: https://github.com/google-gemini/gemini-cli"
fi

if [ "$SKIP_MCP" -eq 0 ]; then
  if mcp_uvx >/dev/null; then
    ok "uvx $(mcp_uvx)"
  else
    warn "uvx not on PATH — browser-use MCP will be skipped"
    note "install: curl -LsSf https://astral.sh/uv/install.sh | sh"
  fi
  if have python3; then
    ok "python3 $(python3 --version 2>/dev/null | awk '{print $2}')"
  else
    warn "python3 not found — needed to write Gemini/OpenCode MCP config"
  fi
fi

if ! have claude && ! have agent && ! have codex && ! have opencode && ! have gemini; then
  warn "none of claude, agent, codex, opencode or gemini is on PATH — required, each tmux window runs one of them"
  MISSING=1
fi

if [ "$SKIP_GRAPHIFY" -eq 1 ]; then
  if have graphify; then
    ok "graphify $(graphify_version) (skipped install)"
  else
    warn "graphify not on PATH — skipped (--skip-graphify)"
  fi
else
  if have graphify; then
    ok "graphify $(graphify_version) ($(command -v graphify))"
  else
    warn "graphify not found — will install it (uv tool / pipx / pip)"
    note "install: uv tool install graphifyy"
  fi
fi

if [ -n "$EXPOSE_DOMAIN" ]; then
  if have curl; then
    ok "curl $(curl --version 2>/dev/null | awk 'NR==1{print $2}') (for --expose-domain)"
  else
    warn "curl not found — required by --expose-domain (Caddy download, token check, expose.sh)"
    MISSING=1
  fi
  [ "$MISSING" -eq 0 ] || die "install the missing prerequisites above, then re-run this script."
  [ -f "$SRC/skills/expose/SKILL.md" ] && [ -f "$SRC/skills/expose/expose.sh" ] \
    || die "missing $SRC/skills/expose/ — run this script from the repo checkout"
  ok "expose domain: $EXPOSE_DOMAIN (URLs like https://3000--<project>.$EXPOSE_DOMAIN)"
  expose_token_intake
  expose_verify_token
fi

[ "$MISSING" -eq 0 ] || die "install the missing prerequisites above, then re-run this script."
info ""

# ---------- 2. OpenSpec CLI ----------
if [ "$SKIP_OPENSPEC" -eq 1 ]; then
  step "Skipping OpenSpec CLI (--skip-openspec)"
  have openspec || warn "openspec is not on PATH — the /opsx-run skill needs it at runtime"
else
  step "Installing the OpenSpec CLI"
  if have openspec; then
    note "found openspec $(openspec --version 2>/dev/null) on PATH"
  elif ! npm_prefix_writable; then
    note "npm prefix $(npm_global_prefix) is not writable — will try ~/.local if needed"
  fi
  install_openspec || die "could not install $NPM_PKG"
fi
info ""

# ---------- 3. global OpenSpec skills + /opsx:* commands ----------
if [ "$SKIP_COMMANDS" -eq 1 ]; then
  step "Skipping global OpenSpec skills / commands (--skip-commands)"
else
  step "Installing global OpenSpec skills and /opsx:* commands"
  if ! have openspec; then
    warn "openspec not on PATH — skipping (re-run without --skip-openspec)"
  else
    # Generate with the installed CLI rather than vendoring copies, so they
    # always match the OpenSpec version actually in use. Then copy into each
    # tool's *global* config dir (not a project checkout).
    TMPD=$(mktemp -d 2>/dev/null || mktemp -d -t tmuxopsx)
    [ -n "$TMPD" ] && [ -d "$TMPD" ] || die "could not create a temp directory"
    if (cd "$TMPD" && openspec init --tools claude,cursor,codex,opencode,gemini . >/dev/null 2>&1); then
      install_openspec_skills "$TMPD/.claude/skills" "$PREFIX/skills" "Claude Code"
      install_openspec_skills "$TMPD/.cursor/skills" "$HOME/.cursor/skills" "Cursor CLI"
      # `openspec init --tools codex` emits Agent Skills under .agents/skills
      # (older releases used .codex/skills). Codex reads both ~/.agents/skills
      # and $CODEX_HOME/skills, so install into each.
      CODEX_OPENSPEC_SRC=$TMPD/.agents/skills
      [ -d "$CODEX_OPENSPEC_SRC" ] || CODEX_OPENSPEC_SRC=$TMPD/.codex/skills
      install_openspec_skills "$CODEX_OPENSPEC_SRC" "$CODEX_OPENSPEC_SKILLS_DIR" "Codex"
      if [ "$AGENTS_OPENSPEC_SKILLS_DIR" != "$CODEX_OPENSPEC_SKILLS_DIR" ]; then
        install_openspec_skills "$CODEX_OPENSPEC_SRC" "$AGENTS_OPENSPEC_SKILLS_DIR" "Agent Skills"
      fi
      install_openspec_skills "$TMPD/.opencode/skills" "$OPENCODE_OPENSPEC_SKILLS_DIR" "OpenCode"
      install_openspec_skills "$TMPD/.gemini/skills" "$GEMINI_OPENSPEC_SKILLS_DIR" "Gemini CLI"

      install_openspec_commands "$TMPD/.claude/commands" "$PREFIX/commands" "Claude Code"
      install_openspec_commands "$TMPD/.cursor/commands" "$CURSOR_COMMANDS_DIR" "Cursor CLI"
      install_openspec_commands "$TMPD/.opencode/commands" "$OPENCODE_COMMANDS_DIR" "OpenCode"
      install_openspec_commands "$TMPD/.gemini/commands" "$GEMINI_COMMANDS_DIR" "Gemini CLI"
      note "available globally: /opsx:propose /opsx:apply /opsx:archive /opsx:explore"
      note "and skills: openspec-propose, openspec-apply-change, openspec-archive-change, openspec-explore"
      note "a project's own .claude/.cursor/.opencode/.gemini copies still take precedence when present"
    else
      warn "'openspec init' did not produce skills/commands — skipping"
      note "you can copy them from any OpenSpec project after: openspec init --tools claude,cursor,codex,opencode,gemini"
    fi
    rm -rf "$TMPD"
  fi
fi
info ""

# ---------- 3b. Graphify CLI + global /graphify skill ----------
if [ "$SKIP_GRAPHIFY" -eq 1 ]; then
  step "Skipping Graphify (--skip-graphify)"
  have graphify || warn "graphify is not on PATH — /graphify needs it at runtime"
else
  step "Verifying the Graphify CLI"
  install_graphify_cli || die "could not install graphify (try: uv tool install graphifyy)"
  step "Installing the /graphify skill globally"
  install_graphify_skills || die "could not install the graphify skill"
fi
info ""

# ---------- 4. ops-applier + ops-qa + ops-reviewer + ops-security + ops-eval subagents ----------
step "Installing the ops-applier, ops-qa, ops-reviewer, ops-security, ops-eval (and ops-pr-monitor) subagents"
[ -f "$SRC/agents/opsx-applier.md" ] || die "missing $SRC/agents/opsx-applier.md — run this script from the repo checkout"
[ -f "$SRC/agents/opsx-qa.md" ] || die "missing $SRC/agents/opsx-qa.md — run this script from the repo checkout"
[ -f "$SRC/agents/opsx-reviewer.md" ] || die "missing $SRC/agents/opsx-reviewer.md — run this script from the repo checkout"
[ -f "$SRC/agents/opsx-security.md" ] || die "missing $SRC/agents/opsx-security.md — run this script from the repo checkout"
[ -f "$SRC/agents/opsx-eval.md" ] || die "missing $SRC/agents/opsx-eval.md — run this script from the repo checkout"
[ -f "$SRC/agents/opsx-pr-monitor.md" ] || die "missing $SRC/agents/opsx-pr-monitor.md — run this script from the repo checkout"
[ -f "$SRC/skills/opsx-run/opsx-eval.sh" ] || die "missing $SRC/skills/opsx-run/opsx-eval.sh — run this script from the repo checkout"
[ -f "$SRC/skills/opsx-run/opsx-preview.sh" ] || die "missing $SRC/skills/opsx-run/opsx-preview.sh — run this script from the repo checkout"
[ -f "$SRC/skills/opsx-run/opsx-dev.sh" ] || die "missing $SRC/skills/opsx-run/opsx-dev.sh — run this script from the repo checkout"
[ -f "$SRC/skills/opsx-run/opsx-sessions.sh" ] || die "missing $SRC/skills/opsx-run/opsx-sessions.sh — run this script from the repo checkout"
[ -f "$SRC/skills/opsx-run/opsx-coverage.sh" ] || die "missing $SRC/skills/opsx-run/opsx-coverage.sh — run this script from the repo checkout"
[ -f "$SRC/agents/models.conf" ] || die "missing $SRC/agents/models.conf — run this script from the repo checkout"
load_agent_models claude
load_agent_models agent
load_agent_models opencode
for a in applier qa reviewer security eval; do
  m=$(agent_model_for claude "$a")
  install_claude_agent "$SRC/agents/opsx-$a.md" "$PREFIX/agents/opsx-$a.md" "$m"
  ok "ops-$a -> $PREFIX/agents/opsx-$a.md (Claude Code, model: $m)"
  m=$(agent_model_for agent "$a")
  install_cursor_agent "$SRC/agents/opsx-$a.md" "$CURSOR_AGENTS_DIR/opsx-$a.md" "$m"
  ok "ops-$a -> $CURSOR_AGENTS_DIR/opsx-$a.md (Cursor CLI, model: $m)"
  install_codex_agent "$SRC/agents/opsx-$a.md" "$CODEX_AGENTS_DIR/ops-$a.toml"
  ok "ops-$a -> $CODEX_AGENTS_DIR/ops-$a.toml (Codex CLI)"
  m=$(agent_model_for opencode "$a")
  install_opencode_agent "$SRC/agents/opsx-$a.md" "$OPENCODE_AGENTS_DIR/ops-$a.md" "$m"
  ok "ops-$a -> $OPENCODE_AGENTS_DIR/ops-$a.md (OpenCode, model: $m)"
  install_file "$SRC/agents/opsx-$a.md" "$GEMINI_AGENTS_DIR/opsx-$a.md"
  ok "ops-$a -> $GEMINI_AGENTS_DIR/opsx-$a.md (Gemini CLI)"
done
# The /opsx-pr background watcher: Claude Code only (other CLIs keep the
# foreground pr.sh wait), part of /opsx-pr (--skip-pr skips it). Its
# PreToolUse hook runs the installed monitor-guard.sh (step 8d).
if [ "$SKIP_PR" -eq 0 ]; then
  m=$(agent_model_for claude pr-monitor)
  install_claude_agent "$SRC/agents/opsx-pr-monitor.md" "$PREFIX/agents/opsx-pr-monitor.md" "$m" \
    "$PREFIX/skills/opsx-pr/monitor-guard.sh"
  ok "ops-pr-monitor -> $PREFIX/agents/opsx-pr-monitor.md (Claude Code, model: $m, guard: monitor-guard.sh)"
fi
# ops-researcher (/opsx-answer, /opsx-challenge, /opsx-settle): read-only on
# every CLI, always model: inherit (it is not in models.conf).
if [ "$SKIP_QUESTIONS" -eq 0 ]; then
  [ -f "$SRC/agents/opsx-researcher.md" ] || die "missing $SRC/agents/opsx-researcher.md — run this script from the repo checkout"
  install_claude_agent "$SRC/agents/opsx-researcher.md" "$PREFIX/agents/opsx-researcher.md" inherit \
    "$PREFIX/skills/opsx-questions/webfetch-guard.sh"
  ok "ops-researcher -> $PREFIX/agents/opsx-researcher.md (Claude Code, read-only tools, guard: webfetch-guard.sh)"
  install_cursor_agent "$SRC/agents/opsx-researcher.md" "$CURSOR_AGENTS_DIR/opsx-researcher.md" inherit readonly
  ok "ops-researcher -> $CURSOR_AGENTS_DIR/opsx-researcher.md (Cursor CLI, readonly: true)"
  install_codex_agent "$SRC/agents/opsx-researcher.md" "$CODEX_AGENTS_DIR/ops-researcher.toml" readonly
  ok "ops-researcher -> $CODEX_AGENTS_DIR/ops-researcher.toml (Codex CLI, shell off; edits not blockable)"
  install_opencode_agent "$SRC/agents/opsx-researcher.md" "$OPENCODE_AGENTS_DIR/ops-researcher.md" inherit readonly
  ok "ops-researcher -> $OPENCODE_AGENTS_DIR/ops-researcher.md (OpenCode, edit/bash/task denied)"
  install_gemini_readonly_agent "$SRC/agents/opsx-researcher.md" "$GEMINI_AGENTS_DIR/opsx-researcher.md"
  ok "ops-researcher -> $GEMINI_AGENTS_DIR/opsx-researcher.md (Gemini CLI, read and web tools)"
fi
# ops-spike (/opsx-spike, /opsx-plan): Claude Code with the spike-guard.sh hook, Cursor CLI
# without a hook, OpenCode with bash limited to plan.sh spike exec; none for
# Codex and Gemini, where the parent runs each spike itself.
if [ "$SKIP_PLAN" -eq 0 ]; then
  [ -f "$SRC/agents/opsx-spike.md" ] || die "missing $SRC/agents/opsx-spike.md — run this script from the repo checkout"
  m=$(agent_model_for claude spike)
  install_claude_agent "$SRC/agents/opsx-spike.md" "$PREFIX/agents/opsx-spike.md" "$m" \
    "$PREFIX/skills/opsx-plan/spike-guard.sh"
  ok "ops-spike -> $PREFIX/agents/opsx-spike.md (Claude Code, model: $m, guard: spike-guard.sh)"
  m=$(agent_model_for agent spike)
  install_cursor_agent "$SRC/agents/opsx-spike.md" "$CURSOR_AGENTS_DIR/opsx-spike.md" "$m"
  ok "ops-spike -> $CURSOR_AGENTS_DIR/opsx-spike.md (Cursor CLI, model: $m, no hook)"
  m=$(agent_model_for opencode spike)
  plan_paths=()
  while IFS= read -r qroot; do plan_paths+=("$qroot/opsx-plan/plan.sh"); done < <(questions_skill_roots)
  install_opencode_agent "$SRC/agents/opsx-spike.md" "$OPENCODE_AGENTS_DIR/ops-spike.md" "$m" spike "${plan_paths[@]}"
  ok "ops-spike -> $OPENCODE_AGENTS_DIR/ops-spike.md (OpenCode, model: $m, bash: plan.sh spike exec only)"
fi
note "agent models: agents/models.conf, overridden by ${XDG_CONFIG_HOME:-~/.config}/tmux-opsx/models.conf (re-run install after editing)"
note "applier implements in opsx/<change>; eval/reviewer/security/qa verify after apply (eval owns evals/)"
info ""

# ---------- 5. /opsx-run skill ----------
step "Installing the /opsx-run skill"
[ -f "$SRC/skills/opsx-run/SKILL.md" ] || die "missing $SRC/skills/opsx-run/SKILL.md — run this script from the repo checkout"
install_opsx_run_skill "$PREFIX/skills/opsx-run" "Claude Code"
install_opsx_run_skill "$CURSOR_SKILLS_DIR" "Cursor CLI"
install_opsx_run_skill "$AGENTS_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
if [ "$CODEX_SKILLS_DIR" != "$AGENTS_SKILLS_DIR" ]; then
  install_opsx_run_skill "$CODEX_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
fi
install_opsx_run_skill "$OPENCODE_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
install_opsx_run_skill "$GEMINI_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
info ""

# ---------- 6. browser-use MCP ----------
if [ "$SKIP_MCP" -eq 1 ]; then
  step "Skipping browser-use MCP (--skip-mcp)"
else
  step "Configuring browser-use MCP for Gemini, Codex, and OpenCode"
  install_browser_use_mcp
fi
info ""

# ---------- 7. memory skill + shared store ----------
if [ "$SKIP_MEMORY" -eq 1 ]; then
  step "Skipping memory (--skip-memory)"
else
  step "Installing the memory skill"
  [ -f "$SRC/skills/memory/SKILL.md" ] || die "missing $SRC/skills/memory/SKILL.md — run this script from the repo checkout"
  install_memory_skill "$PREFIX/skills/memory" "Claude Code"
  install_memory_skill "$CURSOR_MEMORY_SKILLS_DIR" "Cursor CLI"
  install_memory_skill "$AGENTS_MEMORY_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_MEMORY_SKILLS_DIR" != "$AGENTS_MEMORY_SKILLS_DIR" ]; then
    install_memory_skill "$CODEX_MEMORY_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_memory_skill "$OPENCODE_MEMORY_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_memory_skill "$GEMINI_MEMORY_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
  info ""

  step "Writing the memory instruction block"
  upsert_marked_block "$PREFIX/CLAUDE.md"
  ok "memory block -> $(printf '%s' "$PREFIX/CLAUDE.md" | sed "s|$HOME|~|") (Claude Code)"
  upsert_marked_block "$CODEX_AGENTS_MD"
  ok "memory block -> $(printf '%s' "$CODEX_AGENTS_MD" | sed "s|$HOME|~|") (Codex CLI)"
  upsert_marked_block "$OPENCODE_AGENTS_MD"
  ok "memory block -> $(printf '%s' "$OPENCODE_AGENTS_MD" | sed "s|$HOME|~|") (OpenCode)"
  upsert_marked_block "$GEMINI_MD"
  ok "memory block -> $(printf '%s' "$GEMINI_MD" | sed "s|$HOME|~|") (Gemini CLI)"
  info ""

  step "Creating the shared memory store"
  create_memory_store_skeleton "$MEMORY_STORE_DIR"
  ok "$(printf '%s' "$MEMORY_STORE_DIR" | sed "s|$HOME|~|") (user/, feedback/, project/, reference/, MEMORY.md)"
  info ""

  step "Importing existing Claude Code memories"
  bash "$SRC/skills/memory/import-claude-memory.sh" "$MEMORY_STORE_DIR"
  info ""

  step "Cursor: add the memory block manually"
  note "Cursor has no known global instructions file — paste this into Cursor Settings -> Rules -> User Rules:"
  info ""
  memory_instruction_block
fi
info ""

# ---------- 7b. learn skill + instruction block ----------
if [ "$SKIP_LEARN" -eq 1 ]; then
  step "Skipping the learn skill (--skip-learn)"
else
  step "Installing the learn skill"
  [ -f "$SRC/skills/learn/SKILL.md" ] && [ -f "$SRC/skills/learn/learn.sh" ] \
    || die "missing $SRC/skills/learn/ — run this script from the repo checkout"
  install_learn_skill "$PREFIX/skills/learn" "Claude Code"
  install_learn_skill "$CURSOR_LEARN_SKILLS_DIR" "Cursor CLI"
  install_learn_skill "$AGENTS_LEARN_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_LEARN_SKILLS_DIR" != "$AGENTS_LEARN_SKILLS_DIR" ]; then
    install_learn_skill "$CODEX_LEARN_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_learn_skill "$OPENCODE_LEARN_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_learn_skill "$GEMINI_LEARN_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
  info ""

  step "Writing the learn instruction block"
  upsert_learn_block "$PREFIX/CLAUDE.md"
  ok "learn block -> $(printf '%s' "$PREFIX/CLAUDE.md" | sed "s|$HOME|~|") (Claude Code)"
  upsert_learn_block "$CODEX_AGENTS_MD"
  ok "learn block -> $(printf '%s' "$CODEX_AGENTS_MD" | sed "s|$HOME|~|") (Codex CLI)"
  upsert_learn_block "$OPENCODE_AGENTS_MD"
  ok "learn block -> $(printf '%s' "$OPENCODE_AGENTS_MD" | sed "s|$HOME|~|") (OpenCode)"
  upsert_learn_block "$GEMINI_MD"
  ok "learn block -> $(printf '%s' "$GEMINI_MD" | sed "s|$HOME|~|") (Gemini CLI)"
  info ""

  step "Cursor: add the learn block manually"
  note "Cursor has no known global instructions file — paste this into Cursor Settings -> Rules -> User Rules:"
  info ""
  learn_instruction_block
fi
info ""

# ---------- 8. /fork skill ----------
if [ "$SKIP_FORK" -eq 1 ]; then
  step "Skipping the /fork skill (--skip-fork)"
else
  step "Installing the /fork skill"
  [ -f "$SRC/skills/fork/SKILL.md" ] || die "missing $SRC/skills/fork/SKILL.md — run this script from the repo checkout"
  install_fork_skill "$PREFIX/skills/fork" "Claude Code"
  install_fork_skill "$CURSOR_FORK_SKILLS_DIR" "Cursor CLI"
  install_fork_skill "$AGENTS_FORK_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_FORK_SKILLS_DIR" != "$AGENTS_FORK_SKILLS_DIR" ]; then
    install_fork_skill "$CODEX_FORK_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_fork_skill "$OPENCODE_FORK_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_fork_skill "$GEMINI_FORK_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
fi
info ""

# ---------- 8b. /explain skill ----------
if [ "$SKIP_EXPLAIN" -eq 1 ]; then
  step "Skipping the /explain skill (--skip-explain)"
else
  step "Installing the /explain skill"
  [ -f "$SRC/skills/explain/SKILL.md" ] || die "missing $SRC/skills/explain/SKILL.md — run this script from the repo checkout"
  install_explain_skill "$PREFIX/skills/explain" "Claude Code"
  install_explain_skill "$CURSOR_EXPLAIN_SKILLS_DIR" "Cursor CLI"
  install_explain_skill "$AGENTS_EXPLAIN_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_EXPLAIN_SKILLS_DIR" != "$AGENTS_EXPLAIN_SKILLS_DIR" ]; then
    install_explain_skill "$CODEX_EXPLAIN_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_explain_skill "$OPENCODE_EXPLAIN_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_explain_skill "$GEMINI_EXPLAIN_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
  [ "$SKIP_FORK" -eq 1 ] && note "/explain needs the /fork skill (installed without --skip-fork)"
fi
info ""

# ---------- 8c. /opsx-review skill ----------
if [ "$SKIP_REVIEW" -eq 1 ]; then
  step "Skipping the /opsx-review skill (--skip-review)"
else
  step "Installing the /opsx-review skill"
  [ -f "$SRC/skills/opsx-review/SKILL.md" ] || die "missing $SRC/skills/opsx-review/SKILL.md — run this script from the repo checkout"
  install_review_skill "$PREFIX/skills/opsx-review" "Claude Code"
  install_review_skill "$CURSOR_REVIEW_SKILLS_DIR" "Cursor CLI"
  install_review_skill "$AGENTS_REVIEW_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_REVIEW_SKILLS_DIR" != "$AGENTS_REVIEW_SKILLS_DIR" ]; then
    install_review_skill "$CODEX_REVIEW_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_review_skill "$OPENCODE_REVIEW_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_review_skill "$GEMINI_REVIEW_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
fi
info ""

# ---------- 8d. /opsx-pr skill ----------
if [ "$SKIP_PR" -eq 1 ]; then
  step "Skipping the /opsx-pr skill (--skip-pr)"
else
  step "Installing the /opsx-pr skill"
  [ -f "$SRC/skills/opsx-pr/SKILL.md" ] || die "missing $SRC/skills/opsx-pr/SKILL.md — run this script from the repo checkout"
  [ -f "$SRC/skills/opsx-pr/pr.sh" ] || die "missing $SRC/skills/opsx-pr/pr.sh — run this script from the repo checkout"
  install_pr_skill "$PREFIX/skills/opsx-pr" "Claude Code"
  # The ops-pr-monitor PreToolUse hook (Claude Code only).
  [ -f "$SRC/skills/opsx-pr/monitor-guard.sh" ] || die "missing $SRC/skills/opsx-pr/monitor-guard.sh — run this script from the repo checkout"
  install_file "$SRC/skills/opsx-pr/monitor-guard.sh" "$PREFIX/skills/opsx-pr/monitor-guard.sh"
  chmod +x "$PREFIX/skills/opsx-pr/monitor-guard.sh" || die "cannot chmod +x $PREFIX/skills/opsx-pr/monitor-guard.sh"
  ok "monitor-guard.sh -> $PREFIX/skills/opsx-pr/monitor-guard.sh (ops-pr-monitor hook)"
  install_pr_skill "$CURSOR_PR_SKILLS_DIR" "Cursor CLI"
  install_pr_skill "$AGENTS_PR_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_PR_SKILLS_DIR" != "$AGENTS_PR_SKILLS_DIR" ]; then
    install_pr_skill "$CODEX_PR_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_pr_skill "$OPENCODE_PR_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_pr_skill "$GEMINI_PR_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
  note "/opsx-pr windows push the PR branch (--force-with-lease) and post to the PR; they never merge"
fi
info ""

# ---------- 8e. /opsx-task skill ----------
if [ "$SKIP_TASK" -eq 1 ]; then
  step "Skipping the /opsx-task skill (--skip-task)"
else
  step "Installing the /opsx-task skill"
  [ -f "$SRC/skills/opsx-task/SKILL.md" ] || die "missing $SRC/skills/opsx-task/SKILL.md — run this script from the repo checkout"
  [ -f "$SRC/skills/opsx-task/opsx-task.sh" ] || die "missing $SRC/skills/opsx-task/opsx-task.sh — run this script from the repo checkout"
  install_task_skill "$PREFIX/skills/opsx-task" "Claude Code"
  install_task_skill "$CURSOR_TASK_SKILLS_DIR" "Cursor CLI"
  install_task_skill "$AGENTS_TASK_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_TASK_SKILLS_DIR" != "$AGENTS_TASK_SKILLS_DIR" ]; then
    install_task_skill "$CODEX_TASK_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_task_skill "$OPENCODE_TASK_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_task_skill "$GEMINI_TASK_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
  note "/opsx-task sessions run the agent CLI with normal approvals; briefs go to <repo>/.opsx/tasks/ (git-ignored)"
fi
info ""

# ---------- 8f. /opsx-answer, /opsx-challenge, /opsx-settle skills ----------
if [ "$SKIP_QUESTIONS" -eq 1 ]; then
  step "Skipping /opsx-answer, /opsx-challenge, /opsx-settle and ops-researcher (--skip-questions)"
else
  step "Installing the /opsx-answer, /opsx-challenge and /opsx-settle skills"
  for f in opsx-questions/questions.sh opsx-questions/reference.md opsx-questions/webfetch-guard.sh opsx-answer/SKILL.md \
           opsx-challenge/SKILL.md opsx-settle/SKILL.md; do
    [ -f "$SRC/skills/$f" ] || die "missing $SRC/skills/$f — run this script from the repo checkout"
  done
  while IFS= read -r qroot; do
    install_questions_skills "$qroot" "$(tilde "$qroot")"
  done < <(questions_skill_roots)
  note "research runs through the read-only ops-researcher (Codex/Gemini: in the parent); runs go to <repo>/.opsx/questions/ (git-ignored); nothing else is written until you say so"
fi
info ""

# ---------- 8g. /opsx-plan skill ----------
if [ "$SKIP_PLAN" -eq 1 ]; then
  step "Skipping /opsx-plan, /opsx-spike and ops-spike (--skip-plan)"
else
  step "Installing the /opsx-plan and /opsx-spike skills"
  for f in $PLAN_SKILL_FILES; do
    [ -f "$SRC/skills/opsx-plan/$f" ] || die "missing $SRC/skills/opsx-plan/$f — run this script from the repo checkout"
  done
  [ -f "$SRC/skills/opsx-spike/SKILL.md" ] || die "missing $SRC/skills/opsx-spike/SKILL.md — run this script from the repo checkout"
  # The plan page uses /explain's design from one source: the
  # explain-page-template block of skills/explain/SKILL.md, copied into every
  # opsx-plan folder as page-template.md (with or without --skip-explain).
  PLAN_TPL=$(mktemp) || die "cannot create a temp file"
  awk '/<!-- explain-page-template -->/ { a = 1; print; next } a && !i && /^```html$/ { i = 1; print; next } i { print; if (/^```$/) exit }' \
    "$SRC/skills/explain/SKILL.md" > "$PLAN_TPL" 2>/dev/null || true
  if ! grep -q '^<style>' "$PLAN_TPL" || ! grep -q 'location.reload' "$PLAN_TPL" || [ "$(tail -n1 "$PLAN_TPL")" != '```' ]; then
    rm -f "$PLAN_TPL"; die "no explain-page-template block in $SRC/skills/explain/SKILL.md — run this script from the repo checkout"
  fi
  while IFS= read -r qroot; do
    for f in $PLAN_SKILL_FILES; do install_file "$SRC/skills/opsx-plan/$f" "$qroot/opsx-plan/$f"; done
    install_file "$PLAN_TPL" "$qroot/opsx-plan/page-template.md"
    chmod 644 "$qroot/opsx-plan/page-template.md" 2>/dev/null || true
    chmod +x "$qroot/opsx-plan/plan.sh" "$qroot/opsx-plan/spike-guard.sh" "$qroot/opsx-plan/spike-sandbox.py" || die "cannot chmod +x $qroot/opsx-plan/plan.sh"
    ok "/opsx-plan -> $(tilde "$qroot/opsx-plan") ($(tilde "$qroot"))"
    # /opsx-spike calls ../opsx-plan/plan.sh, so it goes into the same root.
    install_file "$SRC/skills/opsx-spike/SKILL.md" "$qroot/opsx-spike/SKILL.md"
    ok "/opsx-spike -> $(tilde "$qroot/opsx-spike") ($(tilde "$qroot"))"
  done < <(questions_skill_roots)
  rm -f "$PLAN_TPL"
  [ "$SKIP_QUESTIONS" -eq 0 ] || warn "/opsx-plan uses questions.sh and ops-researcher, which --skip-questions left out"
  note "plans go to <repo>/.opsx/plans/ (git-ignored), plan pages to ~/.local/state/tmux-opsx/plans/ (published through /expose when configured); spikes run in ~/.local/state/tmux-opsx/spikes/ after your approval"
fi
info ""

# ---------- 9. /expose skill + proxy (only with --expose-domain) ----------
if [ -n "$EXPOSE_DOMAIN" ]; then
  step "Setting up /expose for *.$EXPOSE_DOMAIN"
  expose_get_caddy
  expose_write_env
  expose_write_caddy_config
  expose_rewrite_records
  expose_service_step
  expose_dns_check
  expose_chown
  note "exposed URLs are PUBLIC with no authentication; bind apps to 127.0.0.1 and open only 443 (and 22) in the provider firewall"
  info ""
  step "Installing the /expose skill"
  install_expose_skill "$PREFIX/skills/expose" "Claude Code"
  install_expose_skill "$CURSOR_EXPOSE_SKILLS_DIR" "Cursor CLI"
  install_expose_skill "$AGENTS_EXPOSE_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_EXPOSE_SKILLS_DIR" != "$AGENTS_EXPOSE_SKILLS_DIR" ]; then
    install_expose_skill "$CODEX_EXPOSE_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_expose_skill "$OPENCODE_EXPOSE_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_expose_skill "$GEMINI_EXPOSE_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
  info ""
fi

# ---------- 9b. push notifications (OpenBot relay + Claude Code hooks) ----------
# What an earlier install set up for ntfy goes on every run.
if [ -e "$NTFY_SERVER_YML" ] || [ -e "$NTFY_UNIT" ] || [ -e "$EXPOSE_SYSTEMD_DIR/$NTFY_UNIT_NAME.service" ] \
   || [ -e "$NTFY_BIN_OLD" ] || [ -d "$NTFY_STATE_DIR" ] || grep -qs "\"$NTFY_ROUTE_ID\"" "$EXPOSE_CADDY_JSON" \
   || grep -qs '^[[:space:]]*NTFY_' "$NOTIFY_ENV"; then
  step "Removing the ntfy push server of an earlier install"
  ntfy_cleanup
  info ""
fi
if [ "$SKIP_NOTIFY" -eq 1 ]; then
  step "Skipping push notifications (--skip-notify)"
  notify_settings_hooks remove
  # A rerun takes out what an earlier install added.
  notify_remove_listen_unit
else
  step "Installing push notification hooks (Claude Code)"
  notify_settings_hooks add
  note "Cursor, Codex, OpenCode and Gemini windows push on mark / pr.sh note only (no question or turn-end hooks)"
  if [ "$WITH_OPENBOT" -eq 1 ]; then
    info ""
    step "Setting up the OpenBot server (--with-openbot)"
    openbot_server_step
  fi
  if [ "$WITH_OPENBOT" -eq 1 ] || openbot_present; then
    info ""
    step "Connecting opsx to the OpenBot relay agent"
    openbot_write_env
    notify_listen_step
    openbot_reach_check
  else
    note "phone notifications need --with-openbot (installs the OpenBot server) or an existing OpenBot (README: Notifications)"
  fi
fi
info ""

# ---------- 9c. opsx-guide skill (for OpenBot and other agents) ----------
step "Installing the opsx-guide skill"
[ -f "$SRC/skills/opsx-guide/SKILL.md" ] || die "missing $SRC/skills/opsx-guide/SKILL.md — run this script from the repo checkout"
install_guide_skill "$AGENTS_GUIDE_SKILLS_DIR" "Agent Skills (~/.agents/skills: OpenBot, Codex, ...)"
install_guide_skill "$PREFIX/skills/opsx-guide" "Claude Code"
info ""

# ---------- 10. opsx command + /opsx-init skill ----------
if [ "$SKIP_INIT" -eq 1 ]; then
  step "Skipping the opsx command and /opsx-init skill (--skip-init)"
else
  step "Installing the opsx command and /opsx-init skill"
  [ -f "$SRC/skills/opsx-init/SKILL.md" ] && [ -f "$SRC/skills/opsx-init/opsx-init.sh" ] && [ -f "$SRC/bin/opsx" ] \
    || die "missing $SRC/skills/opsx-init/ or $SRC/bin/opsx — run this script from the repo checkout"
  install_opsx_init_skill "$PREFIX/skills/opsx-init" "Claude Code"
  install_opsx_init_skill "$CURSOR_INIT_SKILLS_DIR" "Cursor CLI"
  install_opsx_init_skill "$AGENTS_INIT_SKILLS_DIR" "Codex/Agent Skills (~/.agents/skills)"
  if [ "$CODEX_INIT_SKILLS_DIR" != "$AGENTS_INIT_SKILLS_DIR" ]; then
    install_opsx_init_skill "$CODEX_INIT_SKILLS_DIR" "Codex (\$CODEX_HOME/skills)"
  fi
  install_opsx_init_skill "$OPENCODE_INIT_SKILLS_DIR" "OpenCode (~/.config/opencode/skills)"
  install_opsx_init_skill "$GEMINI_INIT_SKILLS_DIR" "Gemini CLI (~/.gemini/skills)"
  OPSX_BIN_DIR=$(user_bin_dir)
  OPSX_BIN=$OPSX_BIN_DIR/opsx
  if [ -e "$OPSX_BIN" ] && ! grep -qxF "$OPSX_LAUNCHER_MARK" "$OPSX_BIN" 2>/dev/null; then
    warn "$OPSX_BIN exists and is not the tmux-opsx launcher — left it alone; run opsx-init.sh from the skill dir instead"
  else
    install_file "$SRC/bin/opsx" "$OPSX_BIN"
    chmod +x "$OPSX_BIN" || die "cannot chmod +x $OPSX_BIN"
    ok "opsx -> $(printf '%s' "$OPSX_BIN" | sed "s|^$HOME|~|")"
    case ":$PATH:" in
      *":$OPSX_BIN_DIR:"*) ;;
      *) warn "$OPSX_BIN_DIR is not on PATH — add it to use opsx:"
         note "  export PATH=\"$OPSX_BIN_DIR:\$PATH\"" ;;
    esac
  fi
fi
info ""

# ---------- 11. session restore ----------
RESTORE_BLOCK=""
if [ "$SKIP_RESTORE" -eq 1 ]; then
  step "Skipping session restore (--skip-restore)"
else
  step "Installing session restore (Claude Code + tmux-resurrect)"
  SESSIONS_SH=$PREFIX/skills/opsx-run/opsx-sessions.sh
  upsert_claude_session_hook "$PREFIX/settings.json" "$SESSIONS_SH"
  case $? in
    0) ok "SessionStart hook -> $(tilde "$PREFIX/settings.json") (records each Claude session's tmux pane)" ;;
    2) warn "$(tilde "$PREFIX/settings.json") is not valid JSON — left it alone (no SessionStart hook)" ;;
    *) warn "could not add the SessionStart hook to $PREFIX/settings.json (needs python3 and valid JSON)" ;;
  esac
  if [ "$SKIP_INIT" -eq 0 ] && [ -x "${OPSX_BIN:-}" ] && grep -qxF "$OPSX_LAUNCHER_MARK" "$OPSX_BIN" 2>/dev/null; then
    RESTORE_SAVE_CMD="$OPSX_BIN sessions save"
    RESTORE_RESTORE_CMD="$OPSX_BIN sessions restore"
  else
    RESTORE_SAVE_CMD="bash $SESSIONS_SH save"
    RESTORE_RESTORE_CMD="bash $SESSIONS_SH restore"
  fi
  TMUX_CONF=$(tmux_conf_path)
  install_restore_tmux_block "$TMUX_CONF" "$RESTORE_SAVE_CMD" "$RESTORE_RESTORE_CMD" "$RESTORE_AT_BOOT"
  case "$RESTORE_BLOCK" in
    installed) ok "session restore block -> $(tilde "$TMUX_CONF") (tmux-resurrect post-save/post-restore hooks)" ;;
    unchanged) ok "session restore block already in $(tilde "$TMUX_CONF")" ;;
  esac
  if [ "$RESTORE_AT_BOOT" -eq 1 ]; then
    restore_linger_check
  fi
  if [ "$RESTORE_BLOCK" = installed ] || [ "$RESTORE_AT_BOOT" -eq 1 ]; then
    note "load it into the running server:  tmux source $(tilde "$TMUX_CONF")"
  fi
  note "check what would come back:  opsx sessions list"
fi
info ""

# ---------- verify ----------
step "Verifying"
FAIL=0
for f in "$PREFIX/skills/opsx-run/SKILL.md" \
         "$PREFIX/skills/opsx-run/opsx-window.sh" \
         "$PREFIX/skills/opsx-run/opsx-merge.sh" \
         "$PREFIX/skills/opsx-run/opsx-land.sh" \
         "$PREFIX/skills/opsx-run/opsx-eval.sh" \
         "$PREFIX/skills/opsx-run/opsx-preview.sh" \
         "$PREFIX/skills/opsx-run/models.conf" \
         "$CURSOR_SKILLS_DIR/SKILL.md" \
         "$CURSOR_SKILLS_DIR/opsx-window.sh" \
         "$CURSOR_SKILLS_DIR/opsx-merge.sh" \
         "$CURSOR_SKILLS_DIR/opsx-land.sh" \
         "$CURSOR_SKILLS_DIR/opsx-eval.sh" \
         "$CURSOR_SKILLS_DIR/opsx-preview.sh" \
         "$AGENTS_SKILLS_DIR/SKILL.md" \
         "$AGENTS_SKILLS_DIR/opsx-window.sh" \
         "$CODEX_SKILLS_DIR/SKILL.md" \
         "$OPENCODE_SKILLS_DIR/SKILL.md" \
         "$OPENCODE_SKILLS_DIR/opsx-window.sh" \
         "$GEMINI_SKILLS_DIR/SKILL.md" \
         "$GEMINI_SKILLS_DIR/opsx-window.sh" \
         "$PREFIX/agents/opsx-applier.md" \
         "$CURSOR_AGENTS_DIR/opsx-applier.md" \
         "$CODEX_AGENTS_DIR/ops-applier.toml" \
         "$OPENCODE_AGENTS_DIR/ops-applier.md" \
         "$GEMINI_AGENTS_DIR/opsx-applier.md" \
         "$PREFIX/agents/opsx-qa.md" \
         "$CURSOR_AGENTS_DIR/opsx-qa.md" \
         "$CODEX_AGENTS_DIR/ops-qa.toml" \
         "$OPENCODE_AGENTS_DIR/ops-qa.md" \
         "$GEMINI_AGENTS_DIR/opsx-qa.md" \
         "$PREFIX/agents/opsx-reviewer.md" \
         "$CURSOR_AGENTS_DIR/opsx-reviewer.md" \
         "$CODEX_AGENTS_DIR/ops-reviewer.toml" \
         "$OPENCODE_AGENTS_DIR/ops-reviewer.md" \
         "$GEMINI_AGENTS_DIR/opsx-reviewer.md" \
         "$PREFIX/agents/opsx-security.md" \
         "$CURSOR_AGENTS_DIR/opsx-security.md" \
         "$CODEX_AGENTS_DIR/ops-security.toml" \
         "$OPENCODE_AGENTS_DIR/ops-security.md" \
         "$GEMINI_AGENTS_DIR/opsx-security.md" \
         "$PREFIX/agents/opsx-eval.md" \
         "$CURSOR_AGENTS_DIR/opsx-eval.md" \
         "$CODEX_AGENTS_DIR/ops-eval.toml" \
         "$OPENCODE_AGENTS_DIR/ops-eval.md" \
         "$GEMINI_AGENTS_DIR/opsx-eval.md"; do
  if [ -f "$f" ]; then ok "$(printf '%s' "$f" | sed "s|$HOME|~|")"; else warn "missing: $f"; FAIL=1; fi
done
if [ "$SKIP_GRAPHIFY" -eq 0 ]; then
  for f in "$PREFIX/skills/graphify/SKILL.md" \
           "$HOME/.cursor/skills/graphify/SKILL.md" \
           "$HOME/.agents/skills/graphify/SKILL.md" \
           "$CODEX_HOME_DIR/skills/graphify/SKILL.md" \
           "$OPENCODE_CONFIG_DIR/skills/graphify/SKILL.md" \
           "$GEMINI_HOME_DIR/skills/graphify/SKILL.md"; do
    if [ -f "$f" ]; then ok "$(printf '%s' "$f" | sed "s|$HOME|~|")"; else warn "missing: $f"; FAIL=1; fi
  done
  if have graphify; then
    ok "graphify CLI $(graphify_version)"
  else
    warn "graphify CLI not on PATH"; FAIL=1
  fi
  if [ -f "$GEMINI_MD" ] && grep -qF "$GRAPHIFY_BLOCK_START" "$GEMINI_MD" 2>/dev/null; then
    ok "graphify block in $(printf '%s' "$GEMINI_MD" | sed "s|$HOME|~|")"
  else
    warn "graphify block missing in $GEMINI_MD"; FAIL=1
  fi
  if [ -f "$GEMINI_SETTINGS" ] && grep -q 'hook-guard gemini' "$GEMINI_SETTINGS" 2>/dev/null; then
    ok "graphify BeforeTool hook in $(printf '%s' "$GEMINI_SETTINGS" | sed "s|$HOME|~|")"
  else
    warn "graphify BeforeTool hook missing in $GEMINI_SETTINGS"; FAIL=1
  fi
  if [ -f "$OPENCODE_GRAPHIFY_PLUGIN" ]; then
    ok "$(printf '%s' "$OPENCODE_GRAPHIFY_PLUGIN" | sed "s|$HOME|~|")"
  else
    warn "missing: $OPENCODE_GRAPHIFY_PLUGIN"; FAIL=1
  fi
  for f in GEMINI.md .gemini/settings.json .opencode/plugins/graphify.js; do
    [ -e "$SRC/$f" ] && warn "project-level $f found in $SRC — graphify wiring belongs in the global config dirs only"
  done
fi
if [ "$SKIP_COMMANDS" -eq 0 ] && have openspec; then
  for d in "$PREFIX/skills" "$HOME/.cursor/skills" "$AGENTS_OPENSPEC_SKILLS_DIR" \
           "$CODEX_OPENSPEC_SKILLS_DIR" "$OPENCODE_OPENSPEC_SKILLS_DIR" "$GEMINI_OPENSPEC_SKILLS_DIR"; do
    if [ -f "$d/openspec-propose/SKILL.md" ]; then
      ok "OpenSpec skills in $(printf '%s' "$d" | sed "s|$HOME|~|")"
    else
      warn "OpenSpec skills missing in $d"; FAIL=1
    fi
  done
fi
if [ "$SKIP_MEMORY" -eq 0 ]; then
  for f in "$PREFIX/skills/memory/SKILL.md" \
           "$CURSOR_MEMORY_SKILLS_DIR/SKILL.md" \
           "$AGENTS_MEMORY_SKILLS_DIR/SKILL.md" \
           "$CODEX_MEMORY_SKILLS_DIR/SKILL.md" \
           "$OPENCODE_MEMORY_SKILLS_DIR/SKILL.md" \
           "$GEMINI_MEMORY_SKILLS_DIR/SKILL.md" \
           "$MEMORY_STORE_DIR/MEMORY.md"; do
    if [ -f "$f" ]; then ok "$(printf '%s' "$f" | sed "s|$HOME|~|")"; else warn "missing: $f"; FAIL=1; fi
  done
  for d in user feedback project reference; do
    [ -d "$MEMORY_STORE_DIR/$d" ] || { warn "missing: $MEMORY_STORE_DIR/$d"; FAIL=1; }
  done
  for f in "$PREFIX/CLAUDE.md" "$CODEX_AGENTS_MD" "$OPENCODE_AGENTS_MD" "$GEMINI_MD"; do
    if [ -f "$f" ] && grep -qF "$MEMORY_BLOCK_START" "$f" 2>/dev/null; then
      ok "memory block in $(printf '%s' "$f" | sed "s|$HOME|~|")"
    else
      warn "memory block missing in $f"; FAIL=1
    fi
  done
fi
if [ "$SKIP_LEARN" -eq 0 ]; then
  for d in "$PREFIX/skills/learn" "$CURSOR_LEARN_SKILLS_DIR" "$AGENTS_LEARN_SKILLS_DIR" \
           "$CODEX_LEARN_SKILLS_DIR" "$OPENCODE_LEARN_SKILLS_DIR" "$GEMINI_LEARN_SKILLS_DIR"; do
    if [ -f "$d/SKILL.md" ] && [ -x "$d/learn.sh" ]; then
      ok "$(printf '%s' "$d" | sed "s|$HOME|~|")/{SKILL.md,learn.sh}"
    else
      warn "missing or not executable: $d/{SKILL.md,learn.sh}"; FAIL=1
    fi
  done
  if bash -n "$PREFIX/skills/learn/learn.sh" 2>/dev/null; then
    ok "learn.sh parses"
  else
    warn "learn.sh failed to parse"; FAIL=1
  fi
  for f in "$PREFIX/CLAUDE.md" "$CODEX_AGENTS_MD" "$OPENCODE_AGENTS_MD" "$GEMINI_MD"; do
    if [ -f "$f" ] && grep -qF "$LEARN_BLOCK_START" "$f" 2>/dev/null; then
      ok "learn block in $(printf '%s' "$f" | sed "s|$HOME|~|")"
    else
      warn "learn block missing in $f"; FAIL=1
    fi
  done
fi
if [ "$SKIP_FORK" -eq 0 ]; then
  for d in "$PREFIX/skills/fork" "$CURSOR_FORK_SKILLS_DIR" "$AGENTS_FORK_SKILLS_DIR" \
           "$CODEX_FORK_SKILLS_DIR" "$OPENCODE_FORK_SKILLS_DIR" "$GEMINI_FORK_SKILLS_DIR"; do
    if [ -f "$d/SKILL.md" ] && [ -x "$d/fork.sh" ]; then
      ok "$(printf '%s' "$d" | sed "s|$HOME|~|")/{SKILL.md,fork.sh}"
    else
      warn "missing or not executable: $d/{SKILL.md,fork.sh}"; FAIL=1
    fi
  done
  if bash -n "$PREFIX/skills/fork/fork.sh" 2>/dev/null; then
    ok "fork.sh parses"
  else
    warn "fork.sh failed to parse"; FAIL=1
  fi
fi
if [ "$SKIP_EXPLAIN" -eq 0 ]; then
  for d in "$PREFIX/skills/explain" "$CURSOR_EXPLAIN_SKILLS_DIR" "$AGENTS_EXPLAIN_SKILLS_DIR" \
           "$CODEX_EXPLAIN_SKILLS_DIR" "$OPENCODE_EXPLAIN_SKILLS_DIR" "$GEMINI_EXPLAIN_SKILLS_DIR"; do
    if [ -f "$d/SKILL.md" ] && [ -x "$d/explain.sh" ]; then
      ok "$(printf '%s' "$d" | sed "s|$HOME|~|")/{SKILL.md,explain.sh}"
    else
      warn "missing or not executable: $d/{SKILL.md,explain.sh}"; FAIL=1
    fi
  done
  if bash -n "$PREFIX/skills/explain/explain.sh" 2>/dev/null; then
    ok "explain.sh parses"
  else
    warn "explain.sh failed to parse"; FAIL=1
  fi
fi
if [ "$SKIP_REVIEW" -eq 0 ]; then
  for d in "$PREFIX/skills/opsx-review" "$CURSOR_REVIEW_SKILLS_DIR" "$AGENTS_REVIEW_SKILLS_DIR" \
           "$CODEX_REVIEW_SKILLS_DIR" "$OPENCODE_REVIEW_SKILLS_DIR" "$GEMINI_REVIEW_SKILLS_DIR"; do
    if [ -f "$d/SKILL.md" ] && [ -x "$d/opsx-review.sh" ]; then
      ok "$(printf '%s' "$d" | sed "s|$HOME|~|")/{SKILL.md,opsx-review.sh}"
    else
      warn "missing or not executable: $d/{SKILL.md,opsx-review.sh}"; FAIL=1
    fi
  done
  if bash -n "$PREFIX/skills/opsx-review/opsx-review.sh" 2>/dev/null; then
    ok "opsx-review.sh parses"
  else
    warn "opsx-review.sh failed to parse"; FAIL=1
  fi
fi
if [ "$SKIP_PR" -eq 0 ]; then
  for d in "$PREFIX/skills/opsx-pr" "$CURSOR_PR_SKILLS_DIR" "$AGENTS_PR_SKILLS_DIR" \
           "$CODEX_PR_SKILLS_DIR" "$OPENCODE_PR_SKILLS_DIR" "$GEMINI_PR_SKILLS_DIR"; do
    if [ -f "$d/SKILL.md" ] && [ -x "$d/pr.sh" ]; then
      ok "$(printf '%s' "$d" | sed "s|$HOME|~|")/{SKILL.md,pr.sh}"
    else
      warn "missing or not executable: $d/{SKILL.md,pr.sh}"; FAIL=1
    fi
  done
  if bash -n "$PREFIX/skills/opsx-pr/pr.sh" 2>/dev/null; then
    ok "pr.sh parses"
  else
    warn "pr.sh failed to parse"; FAIL=1
  fi
  pm="$PREFIX/agents/opsx-pr-monitor.md"; pg="$PREFIX/skills/opsx-pr/monitor-guard.sh"
  if [ -f "$pm" ]; then ok "$(printf '%s' "$pm" | sed "s|$HOME|~|")"; else warn "missing: $pm"; FAIL=1; fi
  if [ -x "$pg" ] && bash -n "$pg" 2>/dev/null; then
    ok "$(printf '%s' "$pg" | sed "s|$HOME|~|")"
  else
    warn "missing, not executable or not parsing: $pg"; FAIL=1
  fi
  if [ -f "$pm" ] && ! grep -qF "monitor-guard.sh" "$pm"; then
    warn "$pm has no monitor-guard.sh hook"; FAIL=1
  fi
fi
if [ "$SKIP_TASK" -eq 0 ]; then
  for d in "$PREFIX/skills/opsx-task" "$CURSOR_TASK_SKILLS_DIR" "$AGENTS_TASK_SKILLS_DIR" \
           "$CODEX_TASK_SKILLS_DIR" "$OPENCODE_TASK_SKILLS_DIR" "$GEMINI_TASK_SKILLS_DIR"; do
    if [ -f "$d/SKILL.md" ] && [ -x "$d/opsx-task.sh" ]; then
      ok "$(printf '%s' "$d" | sed "s|$HOME|~|")/{SKILL.md,opsx-task.sh}"
    else
      warn "missing or not executable: $d/{SKILL.md,opsx-task.sh}"; FAIL=1
    fi
  done
  if bash -n "$PREFIX/skills/opsx-task/opsx-task.sh" 2>/dev/null; then
    ok "opsx-task.sh parses"
  else
    warn "opsx-task.sh failed to parse"; FAIL=1
  fi
fi
if [ "$SKIP_QUESTIONS" -eq 0 ]; then
  while IFS= read -r qroot; do
    for f in opsx-questions/questions.sh opsx-questions/reference.md opsx-questions/webfetch-guard.sh opsx-answer/SKILL.md \
             opsx-challenge/SKILL.md opsx-settle/SKILL.md; do
      if [ -f "$qroot/$f" ]; then ok "$(tilde "$qroot/$f")"; else warn "missing: $qroot/$f"; FAIL=1; fi
    done
    [ -x "$qroot/opsx-questions/questions.sh" ] || { warn "not executable: $qroot/opsx-questions/questions.sh"; FAIL=1; }
    [ -x "$qroot/opsx-questions/webfetch-guard.sh" ] || { warn "not executable: $qroot/opsx-questions/webfetch-guard.sh"; FAIL=1; }
  done < <(questions_skill_roots)
  if bash -n "$PREFIX/skills/opsx-questions/questions.sh" 2>/dev/null; then
    ok "questions.sh parses"
  else
    warn "questions.sh failed to parse"; FAIL=1
  fi
  for f in "$PREFIX/agents/opsx-researcher.md" "$CURSOR_AGENTS_DIR/opsx-researcher.md" \
           "$CODEX_AGENTS_DIR/ops-researcher.toml" "$OPENCODE_AGENTS_DIR/ops-researcher.md" \
           "$GEMINI_AGENTS_DIR/opsx-researcher.md"; do
    if [ -f "$f" ]; then ok "$(tilde "$f")"; else warn "missing: $f"; FAIL=1; fi
  done
fi
if [ "$SKIP_PLAN" -eq 0 ]; then
  while IFS= read -r qroot; do
    for f in $PLAN_SKILL_FILES page-template.md; do
      if [ -f "$qroot/opsx-plan/$f" ]; then ok "$(tilde "$qroot/opsx-plan/$f")"; else warn "missing: $qroot/opsx-plan/$f"; FAIL=1; fi
    done
    if [ ! -x "$qroot/opsx-plan/plan.sh" ] || [ ! -x "$qroot/opsx-plan/spike-guard.sh" ]; then
      warn "not executable: $qroot/opsx-plan/{plan.sh,spike-guard.sh}"; FAIL=1
    fi
    if [ -f "$qroot/opsx-spike/SKILL.md" ]; then ok "$(tilde "$qroot/opsx-spike/SKILL.md")"; else warn "missing: $qroot/opsx-spike/SKILL.md"; FAIL=1; fi
  done < <(questions_skill_roots)
  if bash -n "$PREFIX/skills/opsx-plan/plan.sh" 2>/dev/null && bash -n "$PREFIX/skills/opsx-plan/spike-guard.sh" 2>/dev/null; then
    ok "plan.sh and spike-guard.sh parse"
  else
    warn "plan.sh or spike-guard.sh failed to parse"; FAIL=1
  fi
  for f in "$PREFIX/agents/opsx-spike.md" "$CURSOR_AGENTS_DIR/opsx-spike.md" "$OPENCODE_AGENTS_DIR/ops-spike.md"; do
    if [ -f "$f" ]; then ok "$(tilde "$f")"; else warn "missing: $f"; FAIL=1; fi
  done
  if [ -f "$PREFIX/agents/opsx-spike.md" ] && ! grep -qF "spike-guard.sh" "$PREFIX/agents/opsx-spike.md"; then
    warn "$PREFIX/agents/opsx-spike.md has no spike-guard.sh hook"; FAIL=1
  fi
fi
if [ "$SKIP_INIT" -eq 0 ]; then
  for d in "$PREFIX/skills/opsx-init" "$CURSOR_INIT_SKILLS_DIR" "$AGENTS_INIT_SKILLS_DIR" \
           "$CODEX_INIT_SKILLS_DIR" "$OPENCODE_INIT_SKILLS_DIR" "$GEMINI_INIT_SKILLS_DIR"; do
    if [ -f "$d/SKILL.md" ] && [ -x "$d/opsx-init.sh" ]; then
      ok "$(printf '%s' "$d" | sed "s|$HOME|~|")/{SKILL.md,opsx-init.sh}"
    else
      warn "missing or not executable: $d/{SKILL.md,opsx-init.sh}"; FAIL=1
    fi
  done
  if bash -n "$PREFIX/skills/opsx-init/opsx-init.sh" 2>/dev/null; then
    ok "opsx-init.sh parses"
  else
    warn "opsx-init.sh failed to parse"; FAIL=1
  fi
  if [ -x "$OPSX_BIN" ] && grep -qxF "$OPSX_LAUNCHER_MARK" "$OPSX_BIN" 2>/dev/null; then
    ok "$(printf '%s' "$OPSX_BIN" | sed "s|$HOME|~|")"
  else
    warn "opsx launcher not installed at $OPSX_BIN"
  fi
fi
if [ -n "$EXPOSE_DOMAIN" ]; then
  for d in "$PREFIX/skills/expose" "$CURSOR_EXPOSE_SKILLS_DIR" "$AGENTS_EXPOSE_SKILLS_DIR" \
           "$CODEX_EXPOSE_SKILLS_DIR" "$OPENCODE_EXPOSE_SKILLS_DIR" "$GEMINI_EXPOSE_SKILLS_DIR"; do
    if [ -f "$d/SKILL.md" ] && [ -x "$d/expose.sh" ]; then
      ok "$(tilde "$d")/{SKILL.md,expose.sh}"
    else
      warn "missing or not executable: $d/{SKILL.md,expose.sh}"; FAIL=1
    fi
  done
  if bash -n "$PREFIX/skills/expose/expose.sh" 2>/dev/null; then
    ok "expose.sh parses"
  else
    warn "expose.sh failed to parse"; FAIL=1
  fi
  if [ -f "$EXPOSE_ENV" ] && [ "$(file_mode "$EXPOSE_ENV")" = 600 ]; then
    ok "$(tilde "$EXPOSE_ENV") (mode 600)"
  else
    warn "$EXPOSE_ENV missing or not mode 600"; FAIL=1
  fi
  if [ -f "$EXPOSE_CADDY_JSON" ]; then
    ok "$(tilde "$EXPOSE_CADDY_JSON")"
  else
    warn "missing: $EXPOSE_CADDY_JSON"; FAIL=1
  fi
fi
if [ "$SKIP_NOTIFY" -eq 0 ]; then
  for d in "$PREFIX/skills/opsx-run" "$CURSOR_SKILLS_DIR" "$AGENTS_SKILLS_DIR" \
           "$CODEX_SKILLS_DIR" "$OPENCODE_SKILLS_DIR" "$GEMINI_SKILLS_DIR"; do
    [ -x "$d/opsx-notify.sh" ] || { warn "opsx-notify.sh is missing or not executable in $d"; FAIL=1; }
  done
  if bash -n "$PREFIX/skills/opsx-run/opsx-notify.sh" 2>/dev/null; then
    ok "opsx-notify.sh parses"
  else
    warn "opsx-notify.sh failed to parse"; FAIL=1
  fi
  if [ -f "$CLAUDE_SETTINGS" ] && grep -q 'opsx-notify.sh hook claude-stop' "$CLAUDE_SETTINGS" 2>/dev/null; then
    ok "notify hooks in $(tilde "$CLAUDE_SETTINGS")"
  else
    warn "notify hooks missing in $CLAUDE_SETTINGS"
  fi
  if [ "$NOTIFY_READY" -eq 1 ]; then
    if [ "$(file_mode "$OPENBOT_ENV")" = 600 ]; then
      ok "$(tilde "$OPENBOT_ENV") (mode 600)"
    else
      warn "$OPENBOT_ENV is not mode 600"; FAIL=1
    fi
  fi
fi
for sh in opsx-window.sh opsx-merge.sh opsx-land.sh opsx-eval.sh opsx-preview.sh opsx-sessions.sh; do
  [ -x "$PREFIX/skills/opsx-run/$sh" ] || { warn "$sh is not executable (Claude)"; FAIL=1; }
  [ -x "$CURSOR_SKILLS_DIR/$sh" ] || { warn "$sh is not executable (Cursor)"; FAIL=1; }
  [ -x "$AGENTS_SKILLS_DIR/$sh" ] || { warn "$sh is not executable (Codex ~/.agents)"; FAIL=1; }
  [ -x "$CODEX_SKILLS_DIR/$sh" ] || { warn "$sh is not executable (Codex home)"; FAIL=1; }
  [ -x "$OPENCODE_SKILLS_DIR/$sh" ] || { warn "$sh is not executable (OpenCode)"; FAIL=1; }
  [ -x "$GEMINI_SKILLS_DIR/$sh" ] || { warn "$sh is not executable (Gemini CLI)"; FAIL=1; }
  if bash -n "$PREFIX/skills/opsx-run/$sh" 2>/dev/null; then
    ok "$sh parses"
  else
    warn "$sh failed to parse"; FAIL=1
  fi
done
if [ "$SKIP_MCP" -eq 0 ]; then
  for f in "$GEMINI_SETTINGS" "$CODEX_CONFIG" "$OPENCODE_CONFIG"; do
    if [ -f "$f" ] && grep -q 'browser-use' "$f" 2>/dev/null; then
      ok "browser-use MCP in $(printf '%s' "$f" | sed "s|$HOME|~|")"
    else
      warn "browser-use MCP missing in $f"
    fi
  done
fi
if [ "$SKIP_RESTORE" -eq 0 ]; then
  if grep -q 'opsx-sessions.sh' "$PREFIX/settings.json" 2>/dev/null; then
    ok "session restore SessionStart hook in $(tilde "$PREFIX/settings.json")"
  elif ! settings_json_ok "$PREFIX/settings.json"; then
    warn "session restore SessionStart hook missing: $PREFIX/settings.json is not valid JSON"
  else
    warn "session restore SessionStart hook missing in $PREFIX/settings.json"; FAIL=1
  fi
  if [ -f "$TMUX_CONF" ] && grep -qxF "$RESTORE_BLOCK_START" "$TMUX_CONF" 2>/dev/null; then
    ok "session restore block in $(tilde "$TMUX_CONF")"
  else
    note "no session restore block in $(tilde "$TMUX_CONF") — add the lines printed above for automatic restores"
  fi
fi
[ "$FAIL" -eq 0 ] || die "installation finished with problems — see above."
info ""

info "${G}${B}Done.${N}"
info ""
info "${B}Next steps${N}"
if [ "$SKIP_INIT" -eq 0 ]; then
  info "  1. In a project:   ${B}opsx init${N}  (or ${B}/opsx-init${N} in your agent CLI to also write the OpenSpec context)"
else
  info "  1. In a project:   ${B}openspec init --tools none${N}"
fi
info "  2. Restart your agent CLI (Claude, Cursor, Codex, OpenCode, or Gemini) so it picks up the skill"
info "  3. Propose a change:  ${B}/opsx:propose \"add rate limiting\"${N}"
info "  4. From inside tmux:  ${B}/opsx-run add-rate-limiting${N}"
[ "$SKIP_FORK" -eq 1 ] || info "  5. Side questions in a read-only pane:  ${B}/fork \"where are retries handled?\"${N}"
[ -z "$EXPOSE_DOMAIN" ] || info "  6. Publish a local port (after the proxy is running):  ${B}/expose 3000${N}  ->  https://3000--<project>.$EXPOSE_DOMAIN"
[ "$NOTIFY_READY" -eq 0 ] || notify_setup_lines
info ""
[ -n "${TMUX:-}" ] || info "  ${Y}Note:${N} /opsx-run must be run from inside a tmux session."
