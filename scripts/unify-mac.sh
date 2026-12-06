#!/usr/bin/env bash
# Idempotent macOS terminal tuning + dotfiles unification. No sudo.
# Usage: ./scripts/unify-mac.sh [--dry-run] [--install-gaps] [--gke-host <host>]
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP="$HOME/.local/share/dotfiles-backup/unify-$(date +%Y%m%d-%H%M%S)"
DRY_RUN=0
INSTALL_GAPS=0
GKE_HOST=""

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --install-gaps) INSTALL_GAPS=1 ;;
    --gke-host) GKE_HOST="${2:?missing host}"; shift ;;
    *) echo "Unknown arg: $1" >&2; exit 2 ;;
  esac
  shift
done

run() {
  if [ "$DRY_RUN" -eq 1 ]; then
    printf '[dry-run]'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

backup_rm() {
  local p="$1"
  [ -e "$p" ] || [ -L "$p" ] || return 0
  local rel="${p#$HOME/}"
  run mkdir -p "$BACKUP/$(dirname "$rel")"
  run mv "$p" "$BACKUP/$rel"
  echo "backed up & removed $p -> $BACKUP/$rel"
}

echo "==> 1. Cleaning script-unsafe cat.fish, fish 4.3 relic, and stale PATH shadows"
backup_rm "$HOME/.config/fish/functions/cat.fish"
backup_rm "$HOME/.config/fish/conf.d/fish_frozen_key_bindings.fish"
for stale in "$HOME/go/bin/gopls" \
             "$HOME/Library/pnpm/bin/yaml-language-server" \
             "$HOME/Library/pnpm/bin/pn" \
             "$HOME/Library/pnpm/bin/pnpx" \
             "$HOME/Library/pnpm/bin/pnx"; do
  backup_rm "$stale"
done

echo "==> 2. Cleaning fish universal vars and removing dead plugins"
run fish -c '
  set -Ue SSH_AUTH_SOCK SSH_AGENT_PID
  if set -qU fish_user_paths
      set -U fish_user_paths (string match -v '/opt/homebrew/bin/' $fish_user_paths)
  end
  for p in jethrokuan/z budimanjojo/tmux.fish gazorby/fifc
      if functions -q fisher; and fisher list | string match -q -- $p
          fisher remove $p
      end
  end
  for f in $__fish_cache_dir/*-init.fish
      rm -f $f
  end
'

echo "==> 3. Running $REPO/install.sh"
run "$REPO/install.sh"

# Stop stale fsmonitor daemon in small dotfiles repo (now scoped only to k8s.io/sigs.k8s.io)
git -C "$REPO" fsmonitor--daemon stop 2>/dev/null || true

echo "==> 4. Tuning ~/.ssh/config (preserving Rex and Colima includes)"
if [ "$DRY_RUN" -eq 0 ]; then
  mkdir -p "$HOME/.ssh"
  touch "$HOME/.ssh/config"
  chmod 600 "$HOME/.ssh/config"
  if ! grep -q '# --- terminal-tuning ---' "$HOME/.ssh/config"; then
    mkdir -p "$BACKUP/.ssh"
    cp "$HOME/.ssh/config" "$BACKUP/.ssh/config"
    cat >> "$HOME/.ssh/config" <<'EOF'

# --- terminal-tuning ---
Host *
    ControlMaster auto
    ControlPath ~/.ssh/cm-%C
    ControlPersist 10m
    ServerAliveInterval 30
    ServerAliveCountMax 3
    AddKeysToAgent yes
    IgnoreUnknown UseKeychain
    UseKeychain yes
    HashKnownHosts yes
EOF
    echo "updated $HOME/.ssh/config (backup in $BACKUP/.ssh/config)"
  else
    echo "$HOME/.ssh/config already tuned"
  fi
fi

echo "==> 5. Validating & reloading Rex config + setting up agent skills"
run rex config check
run rex config reload
run rex skill setup --session-naming
if [ -d "$HOME/.claude/skills/rex" ] && [ ! -e "$HOME/.agents/skills/rex" ]; then
  run mkdir -p "$HOME/.agents/skills"
  run ln -s "$HOME/.claude/skills/rex" "$HOME/.agents/skills/rex"
  echo "linked $HOME/.agents/skills/rex -> $HOME/.claude/skills/rex"
fi
if [ -n "$GKE_HOST" ]; then
  run rex hosts add gke "$GKE_HOST" || true
  run rex hosts check
fi

echo "==> 6. Importing fish history into Atuin and setting gh aliases"
run atuin import fish
run gh alias set pv  'pr view --web'                           --clobber
run gh alias set pm  'pr list --author @me'                    --clobber
run gh alias set prq 'pr list --search "review-requested:@me"' --clobber

if [ "$INSTALL_GAPS" -eq 1 ]; then
  echo "==> 7. Installing Phase 3 gap tools"
  run brew install worktrunk jnv viddy kubie difftastic
  run gh extension install dlvhdr/gh-dash || true
fi

echo "==> Done."
