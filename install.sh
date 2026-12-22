#!/usr/bin/env bash
#
# Set these dotfiles up on a fresh machine (macOS or Linux).
#
# Neovim only, by default: installs the dependencies, links ~/.config/nvim into
# this repo, prepares the python3 provider and installs the plugins. Shell and
# git files are opt-in, see --help.
#
# Safe to re-run. Anything it would replace is moved to <path>.backup.<n>.
#
# Written for bash 3.2, which is what macOS ships. No associative arrays,
# no mapfile, no ${var,,}.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DRY_RUN=0
SKIP_DEPS=0
WITH_LSP=0
LINK_SHELL=0
LINK_GIT=0
LINK_KITTY=0
LINK_I3=0
LINK_OMP=0
LINK_TMUX=0
LINK_AGENTS=0
STATUS_ONLY=0
RELINK_ONLY=0
ASSUME_YES=0

# OS_NAME/PKG_MGR are normally detected. DOTFILES_FORCE_OS and
# DOTFILES_FORCE_PKG override them so the non-native paths can be exercised
# under --dry-run from any machine.
OS_NAME=""
PKG_MGR=""

RED=""; GREEN=""; YELLOW=""; BLUE=""; BOLD=""; RESET=""
if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ]; then
  RED="$(printf '\033[31m')"; GREEN="$(printf '\033[32m')"
  YELLOW="$(printf '\033[33m')"; BLUE="$(printf '\033[34m')"
  BOLD="$(printf '\033[1m')"; RESET="$(printf '\033[0m')"
fi

info()  { printf '%s==>%s %s\n' "$BLUE" "$RESET" "$*"; }
ok()    { printf '%s  ok%s %s\n' "$GREEN" "$RESET" "$*"; }
warn()  { printf '%s warn%s %s\n' "$YELLOW" "$RESET" "$*" >&2; }
err()   { printf '%serror%s %s\n' "$RED" "$RESET" "$*" >&2; }
die()   { err "$*"; exit 1; }

run() {
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '%s  dry%s %s\n' "$YELLOW" "$RESET" "$*"
  else
    "$@"
  fi
}

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Installs the Neovim setup and the Claude Code status line from this repo.
Re-runnable; replaced files are backed up rather than deleted.

Options:
  -s, --status       Show which managed paths are linked to this repo, then exit.
  -n, --dry-run      Print what would happen, change nothing.
      --relink       Only link new manifest entries of groups this machine
                     already uses. Never moves or replaces a file. sync.sh
                     runs this after each pull.
      --link-agents  Also link the shared task-routing guide as the global
                     AGENTS.md of Codex (~/.codex) and agy (~/.gemini), for
                     each of the two that is set up on this machine. Claude
                     Code already loads it from the shared rules. --relink
                     does the same when no AGENTS.md is there yet.
      --no-deps      Skip package installation, only link and bootstrap.
      --with-lsp     Also install the language servers the config looks for
                     (pylsp, typescript-language-server, gopls).
      --link-shell   Also link .zshrc and .aliases into $HOME.
                     Read the warning it prints first: this repo is public and
                     tracks .zshrc.
      --link-git     Also link .gitconfig into $HOME. Needs git-lfs, which is
                     added to the dependency list when this is passed.
      --link-kitty   Also link .config/kitty/kitty.conf into $HOME.
      --link-i3      Also link .config/i3 and .config/i3blocks (Linux only).
      --link-omp     Also link the omp agent config into ~/.omp/agent: model
                     roles, the codex provider, the plan/review agents and
                     commands. See .config/omp/ARCHITECTURE.md.
      --link-tmux    Also link .tmux.conf into $HOME, and reload it if a tmux
                     server is already running.
      --all          Every group above, plus --with-lsp.
  -y, --yes          Do not prompt; assume yes. Prompts are skipped anyway when
                     stdin is not a terminal.
  -h, --help         This text.

Everything is applied as a symlink, so a linked path *is* the file in this repo:
edit either side and there is no copy to keep in sync. Machine-specific shell
config belongs in ~/.zshrc.local and secrets in ~/.privatealiases; both are
sourced by the tracked .zshrc and neither is in git.

Supported: macOS (Homebrew), Arch (pacman), Debian/Ubuntu (apt), Fedora (dnf).
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    -n|--dry-run)  DRY_RUN=1 ;;
    --no-deps)     SKIP_DEPS=1 ;;
    --with-lsp)    WITH_LSP=1 ;;
    --link-shell)  LINK_SHELL=1 ;;
    --link-git)    LINK_GIT=1 ;;
    --link-kitty)  LINK_KITTY=1 ;;
    --link-i3)     LINK_I3=1 ;;
    --link-omp)    LINK_OMP=1 ;;
    --link-tmux)   LINK_TMUX=1 ;;
    --link-agents) LINK_AGENTS=1 ;;
    -s|--status)   STATUS_ONLY=1 ;;
    --relink)      RELINK_ONLY=1 ;;
    --all)         WITH_LSP=1; LINK_SHELL=1; LINK_GIT=1; LINK_KITTY=1; LINK_I3=1; LINK_OMP=1; LINK_TMUX=1; LINK_AGENTS=1 ;;
    -y|--yes)      ASSUME_YES=1 ;;
    -h|--help)     usage; exit 0 ;;
    *)             err "unknown option: $1"; echo; usage; exit 2 ;;
  esac
  shift
done

confirm() {
  # Default no. Non-interactive runs never block.
  if [ "$ASSUME_YES" -eq 1 ]; then
    return 0
  fi
  if [ ! -t 0 ]; then
    warn "not a terminal, assuming no: $1"
    return 1
  fi
  printf '%s%s%s [y/N] ' "$BOLD" "$1" "$RESET"
  local reply=""
  read -r reply || true
  case "$reply" in
    y|Y|yes|YES) return 0 ;;
    *)           return 1 ;;
  esac
}

# ---------------------------------------------------------------- detect ----

detect_platform() {
  OS_NAME="${DOTFILES_FORCE_OS:-}"
  if [ -z "$OS_NAME" ]; then
    case "$(uname -s)" in
      Darwin) OS_NAME="macos" ;;
      Linux)  OS_NAME="linux" ;;
      *)      die "unsupported OS: $(uname -s)" ;;
    esac
  fi

  PKG_MGR="${DOTFILES_FORCE_PKG:-}"
  if [ -z "$PKG_MGR" ]; then
    if [ "$OS_NAME" = "macos" ]; then
      PKG_MGR="brew"
    elif command -v pacman >/dev/null 2>&1; then
      PKG_MGR="pacman"
    elif command -v apt-get >/dev/null 2>&1; then
      PKG_MGR="apt"
    elif command -v dnf >/dev/null 2>&1; then
      PKG_MGR="dnf"
    else
      die "no supported package manager found (pacman, apt-get, dnf). Use --no-deps and install neovim, fd, fzf, ripgrep, bat and git-delta yourself."
    fi
  fi

  info "platform: $OS_NAME, packages via $PKG_MGR"
}

# Package names differ per distro. Echo the name for the current manager, or
# nothing when that manager has no such package.
pkg_name() {
  local generic="$1"
  case "$generic" in
    neovim)   echo "neovim" ;;
    git)      echo "git" ;;
    curl)     echo "curl" ;;
    fzf)      echo "fzf" ;;
    ripgrep)  echo "ripgrep" ;;
    fd)
      case "$PKG_MGR" in
        apt|dnf) echo "fd-find" ;;   # binary is fdfind on Debian
        *)       echo "fd" ;;
      esac ;;
    bat)      echo "bat" ;;
    delta)
      case "$PKG_MGR" in
        brew|pacman) echo "git-delta" ;;
        apt)         echo "git-delta" ;;
        dnf)         echo "git-delta" ;;
      esac ;;
    git-lfs)  echo "git-lfs" ;;
    node)
      case "$PKG_MGR" in
        brew)   echo "node" ;;
        pacman) echo "nodejs npm" ;;
        apt)    echo "nodejs npm" ;;
        dnf)    echo "nodejs npm" ;;
      esac ;;
    python)
      case "$PKG_MGR" in
        brew)   echo "python@3" ;;
        pacman) echo "python" ;;
        apt)    echo "python3 python3-venv python3-pip" ;;
        dnf)    echo "python3 python3-pip" ;;
      esac ;;
    pylsp)
      case "$PKG_MGR" in
        brew)   echo "python-lsp-server" ;;
        pacman) echo "python-lsp-server" ;;
        *)      echo "" ;;   # pip fallback
      esac ;;
    gopls)
      case "$PKG_MGR" in
        brew)   echo "gopls" ;;
        pacman) echo "gopls" ;;
        *)      echo "" ;;
      esac ;;
    *)        echo "" ;;
  esac
}

APT_UPDATED=0

pkg_run_install() {
  case "$PKG_MGR" in
    brew)   run brew install "$@" ;;
    pacman) run sudo pacman -S --needed --noconfirm "$@" ;;
    apt)    run sudo apt-get install -y "$@" ;;
    dnf)    run sudo dnf install -y "$@" ;;
    *)      die "cannot install packages with '$PKG_MGR'" ;;
  esac
}

pkg_install() {
  # Takes generic names, maps them, installs the ones that map to something.
  local generic mapped list="" pkg
  for generic in "$@"; do
    mapped="$(pkg_name "$generic")"
    if [ -n "$mapped" ]; then
      list="$list $mapped"
    else
      warn "no $PKG_MGR package known for '$generic', skipping"
    fi
  done

  # shellcheck disable=SC2086  # deliberate word splitting of the package list
  set -- $list
  if [ $# -eq 0 ]; then
    return 0
  fi

  if [ "$PKG_MGR" = "apt" ] && [ "$APT_UPDATED" -eq 0 ]; then
    run sudo apt-get update -qq || warn "apt-get update failed, continuing anyway"
    APT_UPDATED=1
  fi

  if pkg_run_install "$@"; then
    return 0
  fi

  # One package missing from this distro's repos should not take the whole run
  # down with it, so retry individually and report what actually failed.
  warn "installing the group failed; retrying one package at a time"
  for pkg in "$@"; do
    pkg_run_install "$pkg" || warn "could not install '$pkg', install it manually"
  done
  return 0
}

check_prereqs() {
  if [ "$OS_NAME" = "macos" ] && [ "$PKG_MGR" = "brew" ] && ! command -v brew >/dev/null 2>&1; then
    err "Homebrew is not installed, and it is how everything else gets installed."
    err "Install it first, then re-run this script:"
    # shellcheck disable=SC2016  # printing the command verbatim, not running it
    err '  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
    exit 1
  fi

  if ! command -v git >/dev/null 2>&1; then
    die "git is required to bootstrap the plugin manager."
  fi

  # nvim-treesitter compiles parsers, so a C compiler has to exist.
  if ! command -v cc >/dev/null 2>&1 && ! command -v gcc >/dev/null 2>&1 && ! command -v clang >/dev/null 2>&1; then
    warn "no C compiler found; nvim-treesitter cannot build parsers."
    if [ "$OS_NAME" = "macos" ]; then
      warn "install the command line tools with: xcode-select --install"
    else
      warn "install your distro's base build packages (base-devel, build-essential, ...)"
    fi
  fi
}

# ------------------------------------------------------------------ link ----

# Move an existing path out of the way, never delete it.
backup_path() {
  local target="$1" n=1 candidate
  candidate="$target.backup"
  while [ -e "$candidate" ] || [ -L "$candidate" ]; do
    candidate="$target.backup.$n"
    n=$((n + 1))
  done
  warn "$(basename "$target") exists, moving it to $(basename "$candidate")"
  run mv "$target" "$candidate"
}

link_path() {
  local src="$1" dest="$2"

  [ -e "$src" ] || die "missing in repo: $src"

  # Already pointing where we want it.
  if [ -L "$dest" ]; then
    local current
    current="$(readlink "$dest")"
    if [ "$current" = "$src" ]; then
      ok "$dest -> $src (already linked)"
      return 0
    fi
  fi

  if [ -e "$dest" ] || [ -L "$dest" ]; then
    backup_path "$dest"
  fi

  run mkdir -p "$(dirname "$dest")"
  run ln -sfn "$src" "$dest"
  ok "$dest -> $src"
}

# Everything this repo can own, as "group|path-in-repo|path-in-HOME". This is the
# list that makes the repo the single source of truth: adding a dotfile means
# adding one line here, and --status reports against it.
#
# Only the nvim group is applied by default. The rest is opt-in because it either
# replaces machine-specific files or is platform-specific.
manifest() {
  cat <<EOF
nvim|.config/nvim|$HOME/.config/nvim
claude|.config/claude/statusline.py|$HOME/.claude/statusline.py
claude|.config/claude/hooks/precompact.sh|$HOME/.claude/hooks/precompact.sh
claude|.config/claude/hooks/english-tip.py|$HOME/.claude/hooks/english-tip.py
claude|.config/claude/rules|$HOME/.claude/rules/shared
shell|.zshrc|$HOME/.zshrc
shell|.aliases|$HOME/.aliases
git|.gitconfig|$HOME/.gitconfig
kitty|.config/kitty/kitty.conf|$HOME/.config/kitty/kitty.conf
i3|.config/i3|$HOME/.config/i3
i3|.config/i3blocks|$HOME/.config/i3blocks
omp|.config/omp/config.yml|$HOME/.omp/agent/config.yml
omp|.config/omp/models.yml|$HOME/.omp/agent/models.yml
omp|.config/omp/max.yml|$HOME/.omp/agent/max.yml
omp|.config/omp/agents|$HOME/.omp/agent/agents
omp|.config/omp/commands|$HOME/.omp/agent/commands
tmux|.tmux.conf|$HOME/.tmux.conf
agents|.config/claude/rules/task-routing.md|$HOME/.codex/AGENTS.md
agents|.config/claude/rules/task-routing.md|$HOME/.gemini/AGENTS.md
EOF
  # One entry per shared Claude Code skill: every folder in
  # .config/claude/skills that has a SKILL.md is linked on its own to
  # ~/.claude/skills/<name>, so a new skill needs no line here and skills that
  # exist only on one machine stay where they are.
  local skill
  for skill in "$REPO_DIR"/.config/claude/skills/*/SKILL.md; do
    [ -f "$skill" ] || continue
    skill="$(basename "$(dirname "$skill")")"
    echo "claude|.config/claude/skills/$skill|$HOME/.claude/skills/$skill"
  done
}

# Link every entry of one group. Returns 1 if the group has nothing in it.
link_group() {
  local want="$1" group src dest found=1
  while IFS='|' read -r group src dest; do
    [ "$group" = "$want" ] || continue
    found=0
    link_path "$REPO_DIR/$src" "$dest"
  done <<EOF
$(manifest)
EOF
  return $found
}

# A group is in use on this machine when one of its entries is linked to this
# repo. claude always is: it carries the shared Claude Code rules, which every
# machine should load.
group_in_use() {
  local want="$1" group src dest
  [ "$want" != "claude" ] || return 0
  while IFS='|' read -r group src dest; do
    [ "$group" = "$want" ] || continue
    if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$REPO_DIR/$src" ]; then
      return 0
    fi
  done <<EOF
$(manifest)
EOF
  return 1
}

# The agents group is decided per entry, not per group. Each entry is the
# global AGENTS.md of one coding agent, and a machine uses it when the home
# folder of that agent (~/.codex, ~/.gemini) exists. So the shared task-routing
# guide reaches every agent that is set up on a machine, and no home folder is
# created for an agent that is not.
entry_in_use() {
  local group="$1" dest="$2"
  case "$group" in
    agents) [ -d "$(dirname "$dest")" ] ;;
    *)      group_in_use "$group" ;;
  esac
}

# The unattended half of the installer, run by sync.sh after a pull. It links
# only entries that are new and only in groups this machine already uses, and it
# never moves or replaces an existing path: it reports it instead. So a sync can
# add a file a machine has opted into, but it cannot break one.
relink() {
  local group src dest current
  while IFS='|' read -r group src dest; do
    entry_in_use "$group" "$dest" || continue
    if [ ! -e "$REPO_DIR/$src" ]; then
      warn "missing in repo, skipped: $src"
      continue
    fi
    if [ -L "$dest" ]; then
      current="$(readlink "$dest")"
      [ "$current" = "$REPO_DIR/$src" ] && continue
      warn "$dest links to $current, left as is"
      continue
    fi
    if [ -e "$dest" ]; then
      warn "$dest exists and is not a link, left as is (run ./install.sh to adopt it)"
      continue
    fi
    run mkdir -p "$(dirname "$dest")"
    run ln -s "$REPO_DIR/$src" "$dest"
    ok "$dest -> $REPO_DIR/$src (new)"
  done <<EOF
$(manifest)
EOF
}

# What the repo owns versus what is actually on this machine.
HOME_ABBREV='~'

show_status() {
  local group src dest state link_target shown
  printf '\n%s%-7s %-28s %s%s\n' "$BOLD" "GROUP" "PATH IN HOME" "STATE" "$RESET"

  while IFS='|' read -r group src dest; do
    if [ ! -e "$REPO_DIR/$src" ]; then
      state="${YELLOW}not in repo${RESET}"
    elif [ -L "$dest" ]; then
      link_target="$(readlink "$dest")"
      if [ "$link_target" = "$REPO_DIR/$src" ]; then
        state="${GREEN}linked${RESET}"
      else
        state="${YELLOW}linked elsewhere -> $link_target${RESET}"
      fi
    elif [ -e "$dest" ]; then
      state="${YELLOW}own copy, not linked${RESET}"
    else
      state="absent"
    fi
    # Show ~/… rather than the absolute path, so the column stays narrow. The
    # tilde comes from a variable so it is never a quoted literal to expand.
    case "$dest" in
      "$HOME"/*) shown="$HOME_ABBREV/${dest#"$HOME"/}" ;;
      *)         shown="$dest" ;;
    esac
    printf '%-7s %-28s %s\n' "$group" "$shown" "$state"
  done <<EOF
$(manifest)
EOF

  printf '\nlinked = that path is this repo. Edit either side, same file.\n'
  printf 'Apply a group with --link-shell / --link-git / --link-kitty / --link-i3 / --link-omp / --link-tmux / --link-agents, or --all.\n'

  show_local_overrides
}

# The untracked half of the setup. These are what let the tracked .zshrc be
# shared: anything machine-specific or secret lives here instead of in git.
show_local_overrides() {
  local mode count

  printf '\n%suntracked local config%s\n' "$BOLD" "$RESET"

  if [ -f "$HOME/.privatealiases" ]; then
    mode="$(file_mode "$HOME/.privatealiases")"
    if [ "$mode" = "600" ]; then
      printf '  ~/.privatealiases   secrets, mode %s %sok%s\n' "$mode" "$GREEN" "$RESET"
    else
      printf '  ~/.privatealiases   secrets, mode %s %s<- should be 600, run: chmod 600 ~/.privatealiases%s\n' \
        "$mode" "$YELLOW" "$RESET"
    fi
  else
    printf '  ~/.privatealiases   absent (put tokens here, chmod 600)\n'
  fi

  if [ -d "$HOME/.zshrc.d" ]; then
    count=$(find "$HOME/.zshrc.d" -maxdepth 1 -name '*.zsh' 2>/dev/null | wc -l | tr -d ' ')
    printf '  ~/.zshrc.d/         %s drop-in(s), sourced in name order\n' "$count"
    # A world-readable secret drop-in is the easy mistake to make here.
    find "$HOME/.zshrc.d" -maxdepth 1 -name '*.zsh' -perm +077 2>/dev/null | while read -r f; do
      warn "$(basename "$f") is readable by other users: chmod 600 '$f'"
    done
  else
    printf '  ~/.zshrc.d/         absent (mkdir -m 700 ~/.zshrc.d for machine-local config)\n'
  fi
}

# Portable-ish octal mode: BSD stat and GNU stat disagree on flags.
file_mode() {
  stat -f '%Lp' "$1" 2>/dev/null || stat -c '%a' "$1" 2>/dev/null || echo "?"
}

# The repo is public and tracks .zshrc. Refuse to link a shell rc that has
# secrets in it, because the next `git add` in this repo would publish them.
shell_secret_check() {
  local target="$HOME/.zshrc"
  [ -f "$target" ] || return 0
  if grep -Eq '(ghp_|github_pat_|ddpat_|cfut_|AKIA|xox[baprs]-|sk-[A-Za-z0-9]{16,})' "$target" 2>/dev/null; then
    err "$target contains what look like API tokens."
    err "This repo is public and tracks .zshrc, so linking it would stage those"
    err "tokens for commit. Move them into ~/.privatealiases first (.zshrc already"
    err "sources it when present), then re-run with --link-shell."
    return 1
  fi
  return 0
}

link_shell() {
  info "linking the shell config"

  cat <<EOF
${BOLD}Before this replaces your ~/.zshrc:${RESET}
  - your current one is backed up, not deleted
  - anything machine specific in it (PATH entries, tokens, work aliases) is
    not in this repo and will stop being loaded
  - this repo is public and tracks .zshrc; keep secrets in ~/.privatealiases
EOF

  if ! shell_secret_check; then
    warn "skipping the shell config"
    return 0
  fi

  if ! confirm "Replace ~/.zshrc and ~/.aliases with links into this repo?"; then
    warn "skipping the shell config"
    return 0
  fi

  link_group shell

  # The tracked .zshrc sources these; create the directory so there is an
  # obvious place to put machine-local config instead of editing the repo file.
  if [ ! -d "$HOME/.zshrc.d" ]; then
    run mkdir -m 700 -p "$HOME/.zshrc.d"
    ok "created ~/.zshrc.d for machine-local drop-ins"
  fi

  command -v zsh >/dev/null 2>&1 || warn "zsh is not installed"
  for tool in starship zoxide pet; do
    command -v "$tool" >/dev/null 2>&1 || warn ".zshrc uses $tool, which is not installed (it is guarded, so this is not fatal)"
  done
}

link_git() {
  info "linking the git config"
  if ! command -v git-lfs >/dev/null 2>&1; then
    warn "git-lfs is missing and .gitconfig sets filter.lfs.required, so LFS repos would fail to check out"
  fi
  if ! command -v delta >/dev/null 2>&1; then
    warn "delta is missing and .gitconfig sets it as the pager, so git diff would fail"
  fi
  if confirm "Replace ~/.gitconfig (user.name becomes 'Chau Giang') with a link into this repo?"; then
    link_group git
  else
    warn "skipping the git config"
  fi
}

# The status line is two halves: the script (a symlink, like everything else)
# and keys inside ~/.claude/settings.json (the status line, a cwd hook and the
# PreCompact hook, whose script is linked to ~/.claude/hooks/). That file also holds machine-local
# preferences and anything Claude Code writes itself, so it is merged rather than
# linked. The merge is idempotent and backs up whatever was there.
setup_claude() {
  info "setting up the Claude Code status line"
  link_group claude

  local script="$HOME/.claude/statusline.py"
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '%s  dry%s python3 %s --install-settings\n' "$YELLOW" "$RESET" "$script"
    return 0
  fi

  if ! command -v python3 >/dev/null 2>&1; then
    warn "python3 not found; the status line script cannot run"
    return 0
  fi
  python3 "$script" --install-settings 2>&1 | sed 's/^/     /' || \
    warn "could not write the Claude Code settings"

  ok "status line and compact hook ready — restart Claude Code, or open /hooks, to load them"
}

link_kitty() {
  info "linking the kitty config"
  # The repo's kitty.conf includes a theme.conf that is not tracked, and binds
  # alt+N for tabs, which is a poor fit on macOS where alt is a compose key.
  if [ "$OS_NAME" = "macos" ]; then
    warn "this replaces macOS-friendly bindings (cmd+N tabs) with alt+N ones"
  fi
  if [ ! -f "$REPO_DIR/.config/kitty/theme.conf" ]; then
    warn "kitty.conf includes ./theme.conf, which is not in the repo; kitty will warn at startup"
  fi
  if confirm "Replace ~/.config/kitty/kitty.conf with a link into this repo?"; then
    link_group kitty
  else
    warn "skipping the kitty config"
  fi
}

link_i3() {
  if [ "$OS_NAME" = "macos" ]; then
    warn "i3 is an X11 window manager; skipping on macOS"
    return 0
  fi
  info "linking the i3 config"
  link_group i3
}

# omp writes config.yml itself whenever a setting changes (/settings, /model,
# `omp config set`). It rewrites in place rather than replacing the file, so the
# symlink survives and the edit lands in this repo -- verified, not assumed.
# The upshot is that `git diff` here is the audit trail for anything omp or an
# upgrade changes. It also means comments in config.yml are deleted on the next
# write; rationale belongs in .config/omp/ARCHITECTURE.md.
link_omp() {
  info "linking the omp agent config"
  if ! command -v omp >/dev/null 2>&1; then
    warn "omp is not installed; linking anyway, it will pick these up when it is"
  fi
  link_group omp

  # The codex provider reads its key from ~/.codex/auth.json at request time, so
  # no secret is stored in this repo. Without that file the provider cannot auth.
  if [ ! -f "$HOME/.codex/auth.json" ]; then
    warn "~/.codex/auth.json is missing; the codex provider has no API key to read"
  fi
}

# tmux only reads .tmux.conf when a server starts, so an existing session keeps
# the old settings until it is told otherwise. Reload it here rather than making
# the user find out later that scrolling still does not work.
link_tmux() {
  info "linking the tmux config"
  if ! command -v tmux >/dev/null 2>&1; then
    warn "tmux is not installed; linking anyway, it will be read when tmux is"
  fi
  link_group tmux

  if [ "$DRY_RUN" -eq 1 ]; then
    printf '%s  dry%s tmux source-file %s (if a server is running)\n' \
      "$YELLOW" "$RESET" "$HOME/.tmux.conf"
    return 0
  fi
  if command -v tmux >/dev/null 2>&1 && tmux list-sessions >/dev/null 2>&1; then
    if tmux source-file "$HOME/.tmux.conf" 2>/dev/null; then
      ok "reloaded the running tmux server"
    else
      warn "could not reload tmux; run: tmux source-file ~/.tmux.conf"
    fi
  fi
}

# Codex and agy each read one global instruction file: ~/.codex/AGENTS.md and
# ~/.gemini/AGENTS.md. Both become links to the shared task-routing guide, the
# same file Claude Code loads from ~/.claude/rules/shared, so the three agents
# follow one flow. An agent that is not set up on this machine is skipped. An
# AGENTS.md that is already there is backed up, not deleted.
link_agents() {
  info "linking the shared task-routing guide for Codex and agy"
  local group src dest
  while IFS='|' read -r group src dest; do
    [ "$group" = "agents" ] || continue
    if ! entry_in_use "$group" "$dest"; then
      warn "$(dirname "$dest") is absent, so that agent is not set up here; skipped"
      continue
    fi
    link_path "$REPO_DIR/$src" "$dest"
  done <<EOF
$(manifest)
EOF
}

# --------------------------------------------------------------- neovim ----

nvim_data_dir() {
  # Ask nvim so this keeps working if XDG_DATA_HOME is set, but with -u NONE:
  # loading the real config on a fresh machine prints plugin-install output,
  # which would otherwise end up concatenated into the path.
  if command -v nvim >/dev/null 2>&1; then
    local dir
    dir="$(nvim --headless -u NONE --cmd 'lua io.stdout:write(vim.fn.stdpath("data"))' -c 'quit' 2>/dev/null | tr -d '\r\n')"
    case "$dir" in
      /*) echo "$dir"; return 0 ;;   # only trust an absolute path
    esac
  fi
  echo "${XDG_DATA_HOME:-$HOME/.local/share}/nvim"
}

# UltiSnips needs pynvim. Pinning the provider to its own venv means activating
# a conda env or virtualenv later cannot break it (core/globals.lua looks here).
setup_python_provider() {
  info "setting up the Neovim python3 provider"

  local data_dir venv venv_py
  data_dir="$(nvim_data_dir)"
  venv="$data_dir/venv"
  venv_py="$venv/bin/python3"

  if [ -x "$venv_py" ] && "$venv_py" -c 'import pynvim' >/dev/null 2>&1; then
    ok "provider venv already has pynvim"
    return 0
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    printf '%s  dry%s create venv at %s and pip install pynvim\n' "$YELLOW" "$RESET" "$venv"
    return 0
  fi

  # Homebrew's python 3.14 currently fails ensurepip, so try the candidates in
  # turn rather than assuming `python3` can build a venv.
  local candidate created=""
  for candidate in python3 /usr/bin/python3 "$HOME/miniconda3/bin/python3" /opt/homebrew/bin/python3 /usr/local/bin/python3; do
    command -v "$candidate" >/dev/null 2>&1 || continue
    rm -rf "$venv"
    if "$candidate" -m venv "$venv" >/dev/null 2>&1 && [ -x "$venv_py" ]; then
      created="$candidate"
      break
    fi
  done

  if [ -z "$created" ]; then
    rm -rf "$venv"
    warn "could not create a python venv; UltiSnips will not work."
    warn "install a python3 with working venv support, then re-run."
    return 0
  fi

  if "$venv_py" -m pip install --quiet --upgrade pynvim >/dev/null 2>&1; then
    ok "provider venv ready ($created), pynvim installed"
  else
    warn "venv created but pynvim failed to install; UltiSnips will not work"
  fi
}

# The config used packer until it went unmaintained. Leaving its tree behind
# means those plugins stay on the runtimepath and shadow the lazy.nvim copies.
cleanup_packer() {
  local data_dir packer_dir compiled
  data_dir="$(nvim_data_dir)"
  packer_dir="$data_dir/site/pack/packer"
  compiled="$HOME/.config/nvim/plugin/packer_compiled.lua"

  if [ -d "$packer_dir" ]; then
    info "removing the old packer plugin tree"
    run rm -rf "$packer_dir"
    ok "removed $packer_dir"
  fi

  # Generated file; it lived inside the config directory, so inside the repo.
  if [ -f "$compiled" ]; then
    run rm -f "$compiled"
    ok "removed packer_compiled.lua"
  fi
}

install_plugins() {
  info "installing Neovim plugins with lazy.nvim"

  if [ "$DRY_RUN" -eq 1 ]; then
    printf '%s  dry%s nvim --headless "+Lazy! sync" +qa\n' "$YELLOW" "$RESET"
    return 0
  fi

  command -v nvim >/dev/null 2>&1 || { warn "nvim is not installed, skipping plugin install"; return 0; }

  # `Lazy! sync` is the documented headless form: the bang makes it run to
  # completion instead of returning while the UI is still working.
  nvim --headless "+Lazy! sync" +qa 2>&1 | grep -vE 'is deprecated|^$' || true
  ok "plugins synced"
}

install_lsp_servers() {
  info "installing language servers"

  local pkgs=""
  command -v pylsp >/dev/null 2>&1 || pkgs="$pkgs pylsp"
  command -v gopls >/dev/null 2>&1 || pkgs="$pkgs gopls"

  if [ -n "$pkgs" ]; then
    # shellcheck disable=SC2086  # deliberate word splitting
    pkg_install $pkgs
  fi

  # apt and dnf have no gopls package; the Go toolchain can install it.
  if ! command -v gopls >/dev/null 2>&1 && [ "$DRY_RUN" -eq 0 ]; then
    if command -v go >/dev/null 2>&1; then
      warn "no gopls package for $PKG_MGR, installing it with go install"
      run go install golang.org/x/tools/gopls@latest || warn "gopls install failed"
    else
      warn "gopls not installed and no Go toolchain to build it; nvim will warn about this at startup"
    fi
  fi

  # pylsp has no distro package on apt/dnf; fall back to the provider venv.
  if ! command -v pylsp >/dev/null 2>&1 && [ "$DRY_RUN" -eq 0 ]; then
    local venv_py
    venv_py="$(nvim_data_dir)/venv/bin/python3"
    if [ -x "$venv_py" ]; then
      warn "no pylsp package for $PKG_MGR, installing it into the provider venv"
      run "$venv_py" -m pip install --quiet python-lsp-server || warn "pylsp install failed"
    fi
  fi

  if command -v npm >/dev/null 2>&1; then
    if ! command -v typescript-language-server >/dev/null 2>&1; then
      run npm i -g typescript typescript-language-server
    else
      ok "typescript-language-server already installed"
    fi
  else
    warn "npm not found, skipping typescript-language-server"
  fi
}

verify() {
  info "verifying"

  if [ "$DRY_RUN" -eq 1 ]; then
    printf '%s  dry%s start nvim and report loaded plugins\n' "$YELLOW" "$RESET"
    return 0
  fi

  command -v nvim >/dev/null 2>&1 || { warn "nvim is not installed"; return 0; }

  local missing=""
  for tool in nvim rg fd fzf bat; do
    command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
  done
  [ -z "$missing" ] || warn "not on PATH:$missing"

  # Only modules that are loaded eagerly. Lazily loaded ones (cmp, lspconfig)
  # are not on the runtimepath at startup, so requiring them proves nothing.
  # has("python3") only reports that a provider is configured, not that it
  # works, so import pynvim for real: that is what UltiSnips needs.
  nvim --headless \
    -c 'lua local mods = { "telescope.builtin", "lualine", "ibl", "nvim-tree" }
        local bad = {}
        for _, m in ipairs(mods) do if not pcall(require, m) then table.insert(bad, m) end end
        if #bad == 0 then
          print("plugins load: ok")
        else
          print("plugins FAILED to load: " .. table.concat(bad, ", "))
        end
        if pcall(vim.cmd, "py3 import pynvim") then
          print("python3 provider: ok")
        else
          print("python3 provider: BROKEN (UltiSnips will not work)")
        end' \
    -c 'quit' 2>&1 | grep -vE 'is deprecated|checkhealth' || true
}

# ------------------------------------------------------------------ main ----

main() {
  printf '%sdotfiles installer%s  (%s)\n' "$BOLD" "$RESET" "$REPO_DIR"

  if [ "$STATUS_ONLY" -eq 1 ]; then
    detect_platform
    show_status
    exit 0
  fi

  if [ "$RELINK_ONLY" -eq 1 ]; then
    relink
    exit 0
  fi

  printf '\n'
  [ "$DRY_RUN" -eq 0 ] || warn "dry run, nothing will be changed"

  detect_platform
  check_prereqs

  if [ "$SKIP_DEPS" -eq 0 ]; then
    info "installing dependencies"
    local deps="neovim git curl fd fzf ripgrep bat delta node python"
    [ "$LINK_GIT" -eq 0 ] || deps="$deps git-lfs"
    # shellcheck disable=SC2086  # deliberate word splitting
    pkg_install $deps
  else
    warn "skipping dependency installation"
  fi

  info "linking the Neovim config"
  link_group nvim
  cleanup_packer
  setup_python_provider
  install_plugins
  setup_claude

  [ "$WITH_LSP" -eq 0 ]   || install_lsp_servers
  [ "$LINK_SHELL" -eq 0 ] || link_shell
  [ "$LINK_GIT" -eq 0 ]   || link_git
  [ "$LINK_KITTY" -eq 0 ] || link_kitty
  [ "$LINK_I3" -eq 0 ]    || link_i3
  [ "$LINK_OMP" -eq 0 ]   || link_omp
  [ "$LINK_TMUX" -eq 0 ]  || link_tmux
  [ "$LINK_AGENTS" -eq 0 ] || link_agents

  verify
  show_status

  printf '\n%sdone%s\n' "$GREEN$BOLD" "$RESET"
  if [ "$WITH_LSP" -eq 0 ]; then
    echo "Language servers were not installed; re-run with --with-lsp for pylsp, ts and gopls."
  fi
  echo "Shell and git files are opt-in: --link-shell, --link-git (see MAC.md first)."
}

main "$@"
