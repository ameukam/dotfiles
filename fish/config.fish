# --- Cross-platform Homebrew (check macOS first; probing /home on macOS wakes autofs ~18ms) ---
if test -d /opt/homebrew
    set -gx HOMEBREW_PREFIX /opt/homebrew
else if test (uname) = Linux; and test -d /home/linuxbrew/.linuxbrew
    set -gx HOMEBREW_PREFIX /home/linuxbrew/.linuxbrew
end
if set -q HOMEBREW_PREFIX
    set -gx HOMEBREW_CELLAR "$HOMEBREW_PREFIX/Cellar"
    set -gx HOMEBREW_REPOSITORY "$HOMEBREW_PREFIX/homebrew"
    fish_add_path -gP "$HOMEBREW_PREFIX/bin" "$HOMEBREW_PREFIX/sbin"
    if not contains "$HOMEBREW_PREFIX/share/man" $MANPATH
        set -gx MANPATH "$HOMEBREW_PREFIX/share/man" $MANPATH
    end
    if not contains "$HOMEBREW_PREFIX/share/info" $INFOPATH
        set -gx INFOPATH "$HOMEBREW_PREFIX/share/info" $INFOPATH
    end
end

# --- Environment (safe for non-interactive shells & scripts) ---
set -gx EDITOR nvim
set -gx VISUAL nvim
set -gx COLORTERM truecolor
set -gx PYTHONDONTWRITEBYTECODE 1

test -d "$HOME/.local/bin"; and fish_add_path -gP "$HOME/.local/bin"
test -d "$HOME/bin";        and fish_add_path -gP "$HOME/bin"
if test -d "$HOME/go"
    set -gx GOPATH "$HOME/go"
    set -gx GOBIN "$GOPATH/bin"
    fish_add_path -gP "$GOBIN"
end
test -d "$HOME/.cargo/bin"; and fish_add_path -gP "$HOME/.cargo/bin"
test -d "$HOME/.bun/bin";   and fish_add_path -gP "$HOME/.bun/bin"
test -d "$HOME/.deno/bin";  and fish_add_path -gP "$HOME/.deno/bin"
if test -d "$HOME/Library/pnpm"
    set -gx PNPM_HOME "$HOME/Library/pnpm"
    fish_add_path -gP "$PNPM_HOME/bin"
end

# Linux SSH fallback only: never overwrite Rex's own SSH_AUTH_SOCK (breaks `rex forward ssh-agent`).
if test (uname) = Linux; and set -q SSH_CONNECTION; and not set -q REX_BLOCK; and not set -q SSH_AUTH_SOCK; and test -S /run/user/(id -u)/gcr/ssh
    set -gx SSH_AUTH_SOCK /run/user/(id -u)/gcr/ssh
end

# --- Interactive-only setup ---
status is-interactive; or return

set -g fish_greeting ""
set -g theme_nerd_fonts yes
if command -sq rg
    set -gx FZF_DEFAULT_COMMAND 'rg --files --hidden --glob "!.git/*"'
    test -f "$HOME/.config/ripgrep/config"; and set -gx RIPGREP_CONFIG_PATH "$HOME/.config/ripgrep/config"
end
set -gx FZF_DEFAULT_OPTS '--ansi --color=bg+:#3B4252,bg:#2E3440,spinner:#81A1C1,hl:#616E88,fg:#D8DEE9,header:#616E88,info:#81A1C1,pointer:#81A1C1,marker:#81A1C1,fg+:#D8DEE9,prompt:#81A1C1,hl+:#81A1C1'
if command -sq bat
    set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
end

# Cache static shell init scripts; auto-refresh when binary mtime advances.
function __source_cached --argument-names name bin
    command -sq $bin; or return
    set -l cache_dir "$__fish_cache_dir"
    test -n "$cache_dir"; or set cache_dir "$HOME/.cache/fish"
    mkdir -p "$cache_dir"
    set -l bin_path (command -s $bin)
    set -l file "$cache_dir/$name.fish"
    if not test -s "$file"; or test "$bin_path" -nt "$file"
        $argv[3..] >"$file"
    end
    source "$file"
end

__source_cached starship-init starship starship init fish --print-full-init
__source_cached zoxide-init   zoxide   zoxide init fish
__source_cached wt-init       wt       wt config shell init fish
# Let fzf.fish keep Ctrl-Alt-F/L/S/P & Ctrl-V while Atuin owns Ctrl-R
functions -q fzf_configure_bindings; and fzf_configure_bindings --history=
__source_cached atuin-init    atuin    atuin init fish --disable-up-arrow
functions -e __source_cached

# Only generate dynamic jj completion if Homebrew vendor_completions.d does not already ship it.
if command -sq jj; and not test -e /opt/homebrew/share/fish/vendor_completions.d/jj.fish
    COMPLETE=fish jj | source
end
