status is-interactive; or return
command -sq rex; or return

function rx --description 'Create or focus a Rex session for the current git repo'
    set -l name $argv[1]
    if test -z "$name"
        set -l root (git rev-parse --show-toplevel 2>/dev/null; or pwd)
        set name (string replace -ra '[^A-Za-z0-9_-]' '_' (path basename $root))
    end
    set -l sid (rex ls --json | jq -r --arg n "$name" '.sessions[] | select(.label == $n) | .session_id' | head -n1)
    if test -z "$sid"
        set sid (rex new "$name" -c "$PWD" --json | jq -er '.session_id')
    end
    rex do session.select session_id="$sid"
end

function rxdiff --description 'Open git/jj diff in a right split beside current Rex pane'
    set -l target
    if set -q REX_BLOCK
        set target -b "$REX_BLOCK"
    end
    if test -d .jj
        rex split $target --split=right --ratio 45 --keep-open -- jj --no-pager diff $argv
    else
        rex split $target --split=right --ratio 45 --keep-open -- git --no-pager diff $argv
    end
end

function rxcap --description 'Pick a Rex block via fzf and print its unwrapped scrollback'
    set -l id $argv[1]
    if test -z "$id"
        set id (rex block ls --json | jq -r '.blocks[] | "\(.block_id)\t\(.label // "-")\t\(.flavor)"' \
            | fzf --with-nth=2,3 --delimiter='\t' | cut -f1)
    end
    test -n "$id"; and rex capture -b "$id" --trim --unwrap
end

function rxgke-agent --description 'Forward local SSH agent into GKE Rex session in a background tab'
    rex hosts check; and rex run --label gke-ssh --focus=false -- rex -S gke forward ssh-agent
end
