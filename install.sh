#!/usr/bin/env bash
# Symlink tracked config into $HOME (idempotent). Existing files are moved to a
# timestamped backup directory, never overwritten. Secrets stay untracked.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
backup="$HOME/.local/share/dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

link() { # link <repo-relative source> <absolute target>
  local src="$repo/$1" dst="$2"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then return; fi
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    mkdir -p "$backup/$(dirname "${dst#$HOME/}")"
    mv "$dst" "$backup/${dst#$HOME/}"
    echo "backed up $dst"
  fi
  mkdir -p "$(dirname "$dst")"
  ln -s "$src" "$dst"
  echo "linked $dst"
}

for f in config.fish fish_plugins conf.d/abbr.fish conf.d/rex.fish \
         conf.d/fish_frozen_theme.fish functions/y.fish; do
  [ -e "$repo/fish/$f" ] && link "fish/$f" "$HOME/.config/fish/$f"
done
if command -v pi >/dev/null 2>&1; then
  link fish/conf.d/pi.fish "$HOME/.config/fish/conf.d/pi.fish"
fi
if command -v copilot >/dev/null 2>&1; then
  link fish/functions/copilot.fish "$HOME/.config/fish/functions/copilot.fish"
fi
link nvim                  "$HOME/.config/nvim"
link starship.toml         "$HOME/.config/starship.toml"
link atuin/config.toml     "$HOME/.config/atuin/config.toml"
[ -f "$repo/rex/init.lua" ]   && link rex/init.lua   "$HOME/.config/rex/init.lua"
[ -f "$repo/bat/config" ]     && link bat/config     "$HOME/.config/bat/config"
[ -f "$repo/ripgrep/config" ] && link ripgrep/config "$HOME/.config/ripgrep/config"
if command -v zellij >/dev/null 2>&1; then
  link fish/functions/zj.fish "$HOME/.config/fish/functions/zj.fish"
  link zellij/config.kdl      "$HOME/.config/zellij/config.kdl"
  link zellij/layouts/dev.kdl "$HOME/.config/zellij/layouts/dev.kdl"
fi
link tmux/tmux.conf.local  "$HOME/.tmux.conf.local"
link git/gitconfig         "$HOME/.gitconfig"
link git/ignore            "$HOME/.config/git/ignore"
link git/allowed_signers   "$HOME/.config/git/allowed_signers"
link git/large-repos       "$HOME/.config/git/large-repos"
link jj/config.toml        "$HOME/.config/jj/config.toml"
link bin/git-sync          "$HOME/bin/git-sync"
link bin/terraform         "$HOME/bin/terraform"
if [ "$(uname)" = "Linux" ] && [ -d "$HOME/.config/Code/User" ]; then
  link vscode/settings.json "$HOME/.config/Code/User/settings.json"
fi

# Seed machine-local git & jj signing keys once (untracked)
if [ ! -f "$HOME/.gitconfig.local" ]; then
  for k in "$HOME/.ssh/id_ed25519_github_2024-07-30.pub" "$HOME/.ssh/id_ed25519.pub"; do
    if [ -f "$k" ]; then
      printf '[user]\n\tsigningkey = %s\n' "$k" > "$HOME/.gitconfig.local"
      echo "created $HOME/.gitconfig.local ($k)"
      break
    fi
  done
fi
if [ ! -f "$HOME/.config/jj/conf.d/99-local.toml" ] && [ -f "$HOME/.ssh/id_ed25519_github_2024-07-30.pub" ]; then
  mkdir -p "$HOME/.config/jj/conf.d"
  printf '[signing]\nkey = "%s"\n' "$HOME/.ssh/id_ed25519_github_2024-07-30.pub" > "$HOME/.config/jj/conf.d/99-local.toml"
  echo "created $HOME/.config/jj/conf.d/99-local.toml"
fi

command -v pi >/dev/null 2>&1 && "$repo/pi/install.sh" || true
