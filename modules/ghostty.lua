-- What Ghostty did that tmux did not.

-- Shift+Enter sends ESC CR, so programs such as Claude Code insert a newline.
rex.action {
  name = "send_escape_newline",
  title = "Send Escape + Return",
  category = "Pane",
  run = function(ctx, args)
    assert(ctx.block_id, "No focused pane")
    local r, err = rex.block.call("com.superlogical.terminal", "write", {
      block_id = ctx.block_id,
      data = "\27\r",
    })
    if r == nil then error(err, 0) end
  end,
}
rex.bind("shift+enter", "send_escape_newline")

-- Shift+Arrow: focus the neighbouring split and carry the zoom with it
-- (Ghostty's goto_split + toggle_split_zoom chains).
rex.action {
  name = "focus_split_keep_zoom",
  title = "Focus Split, Keeping Zoom",
  category = "Pane",
  args = { direction = "string" },
  repeats = true,
  run = function(ctx, args)
    assert(ctx.session_id and ctx.block_id, "No focused pane")
    local v, err = rex.session.view { session_id = ctx.session_id }
    if v == nil then error(err, 0) end
    local window
    for _, w in ipairs(v.windows or {}) do
      if w.window_id == v.active_window_id then window = w end
    end
    local was_zoomed = window and window.zoomed_block_id ~= nil
    if was_zoomed then
      rex.session.zoom_block { session_id = ctx.session_id, window_id = window.window_id, zoom = false }
    end
    local r, ferr = rex.session.focus_direction {
      session_id = ctx.session_id, direction = args.direction, wrap = false,
    }
    if r == nil then error(ferr, 0) end
    if was_zoomed then
      rex.session.zoom_block { session_id = ctx.session_id, window_id = window.window_id, zoom = true }
    end
  end,
}
for _, d in ipairs({ "left", "right", "up", "down" }) do
  rex.bind("shift+" .. d, "focus_split_keep_zoom", { direction = d })
end

-- Ghostty's look, as Rex settings. Run once from the command palette
-- ("Apply Ghostty Look"); settings persist in the app afterwards.
-- Font is left alone on purpose: Menlo stays.
rex.action {
  name = "apply_ghostty_look",
  title = "Apply Ghostty Look",
  description = "Block cursor without blink, padding filled by program colors, Option sends Alt, no ligatures.",
  category = "Settings",
  run = function(ctx, args)
    rex.client.queue("client.setting.terminal.cursor.style", { value = "block" })
    rex.client.queue("client.setting.terminal.cursor.blink", { value = "off" })
    -- Never force the style: zsh-vim-mode changes cursor shape and color per keymap.
    rex.client.queue("client.setting.terminal.cursor.force", { value = false })
    rex.client.queue("client.setting.interface.pane_padding.color", { value = "automatic" })
    rex.client.queue("client.setting.interface.pane_padding.program_background", { value = true })
    rex.client.queue("client.setting.terminal.keyboard.option", { value = "sends_alt" })
    rex.client.queue("client.setting.terminal.advanced_fonts.bold_italic", { value = "both" })
    rex.client.queue("client.setting.terminal.selection.foreground", { value = "theme" })
    rex.client.queue("client.setting.terminal.selection.background", { value = "theme" })
  end,
}

-- Paste. Rex has no keymap default for pane.paste; Cmd-V normally goes through
-- the Edit menu. Karabiner turns physical Ctrl into Cmd for Rex, so the Linux
-- habit Ctrl+Shift+V arrives as shift+cmd+v, which Ghostty accepted as
-- paste_from_selection and Rex ignored. Bind both spellings explicitly.
rex.bind("cmd+v", "pane.paste")
rex.bind("shift+cmd+v", "pane.paste")

-- Copy, same story as paste: physical Ctrl+Shift+C arrives as shift+cmd+c,
-- which Rex uses by default to enter copy mode. Copying wins; copy mode
-- stays on prefix Esc and Alt-Esc.
rex.bind("shift+cmd+c", "pane.copy")

-- The tab bar. Tabs are reached through Alt-M, Alt-1..7, Alt-I/O instead.
rex.action {
  name = "hide_tab_bar",
  title = "Hide Tab Bar",
  category = "Settings",
  run = function(ctx, args)
    rex.client.queue("client.setting.interface.toolbar.auto_hide_toolbar", { value = "hidden" })
  end,
}
rex.action {
  name = "show_tab_bar",
  title = "Show Tab Bar",
  category = "Settings",
  run = function(ctx, args)
    rex.client.queue("client.setting.interface.toolbar.auto_hide_toolbar", { value = "always_show" })
  end,
}

-- The pane header: the row with the pane title and split/zoom/close buttons.
-- With the toolbar hidden it is the last chrome above the terminal. Hiding it
-- puts the first terminal line under the traffic-light pill (Rex draws that
-- pill regardless; reported upstream, deferred).
rex.action {
  name = "hide_pane_headers",
  title = "Hide Pane Headers",
  category = "Settings",
  run = function(ctx, args)
    rex.client.queue("client.setting.interface.panes.headers", { value = "hidden" })
  end,
}
rex.action {
  name = "show_pane_headers",
  title = "Show Pane Headers",
  category = "Settings",
  run = function(ctx, args)
    rex.client.queue("client.setting.interface.panes.headers", { value = "always_show" })
  end,
}

-- Everything above in one go, for the first run on a fresh app.
rex.action {
  name = "rex_groove",
  title = "Rex Groove: Ghostty Look + Hidden Tab Bar",
  description = "Runs Apply Ghostty Look and Hide Tab Bar.",
  category = "Settings",
  run = function(ctx, args)
    rex.invoke("apply_ghostty_look")
    rex.invoke("hide_tab_bar")
    rex.invoke("hide_pane_headers")
  end,
}

-- Full screen. Ghostty started full screen; Rex has no launch setting for it,
-- but macOS restores a window that was full screen when the app quit.
-- ctrl+cmd+f is Ghostty's and macOS's own toggle (physical Option+Control+F here).
rex.bind("ctrl+cmd+f", "client.window.fullscreen.toggle")
rex.bind("ctrl+a>f", "client.window.fullscreen.toggle")
