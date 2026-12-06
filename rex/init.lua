-- Rex configuration (Lua 5.1): managed in ~/projects/dotfiles/rex/init.lua
-- Validate: rex config check
-- Apply:    rex config reload
-- Inspect:  rex keymap

-- Tmux-style prefix chords (no nested tmux needed)
rex.bind("ctrl+b>c", "client.tab.new")
rex.bind("ctrl+b>n", "client.tab.next")
rex.bind("ctrl+b>p", "client.tab.previous")
rex.bind("ctrl+b>,", "client.tab.rename")
rex.bind("ctrl+b>z", "pane.zoom")
-- Note: rex 1.0.1 requires shift+5 / shift+' instead of % / "
rex.bind("ctrl+b>shift+5", "pane.split", { direction = "right" })
rex.bind("ctrl+b>shift+'", "pane.split", { direction = "down" })
rex.bind("ctrl+b>\\", "pane.split", { direction = "right" })
rex.bind("ctrl+b>-", "pane.split", { direction = "down" })
rex.bind("ctrl+b>x", "pane.close")
rex.bind("ctrl+b>[", "pane.copy_mode.enter")
rex.bind("ctrl+b>h", "pane.focus.left")
rex.bind("ctrl+b>j", "pane.focus.down")
rex.bind("ctrl+b>k", "pane.focus.up")
rex.bind("ctrl+b>l", "pane.focus.right")
rex.bind("ctrl+b>s", "session.switch")
rex.bind("ctrl+b>shift+h", "client.host.switch")
rex.bind("ctrl+b>f", "pane.new_floating")
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })

for i = 1, 9 do
    rex.bind("ctrl+b>" .. i, "client.tab.goto", { index = i })
end

-- Direct non-prefix pane navigation
rex.bind("alt+h", "pane.focus.left")
rex.bind("alt+j", "pane.focus.down")
rex.bind("alt+k", "pane.focus.up")
rex.bind("alt+l", "pane.focus.right")

-- Scope automatic agent session resume to code trees
rex.set("resume.trust.claude.dir", { "~/go/src", "~/projects" })
rex.set("resume.trust.gemini.dir", { "~/go/src", "~/projects" })
rex.set("resume.trust.pi.dir", { "~/go/src", "~/projects" })

-- Custom actions (keybinding, command palette, or `rex do <name>`)
rex.action({
    name = "k9s_window",
    title = "Open k9s Window",
    run = function(ctx, args)
        rex.session.new_window({
            label = "k9s",
            layout = rex.layout.block({
                flavor = "com.superlogical.terminal.shell",
                options = { command = { "k9s" } },
            }),
        })
    end,
})

rex.action({
    name = "scratch",
    title = "Open Scratch Window",
    run = function(ctx, args)
        rex.session.new_window({
            label = "scratch",
            layout = rex.layout.block({
                flavor = "com.superlogical.terminal.shell",
            }),
        })
    end,
})
rex.bind("shift+cmd+n", "scratch")
