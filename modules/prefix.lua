-- The tmux prefix table. "ctrl+a>x" means Ctrl-A, release, then x.

local prefix = "ctrl+a>"
local function pref(key, action, args)
  rex.bind(prefix .. key, action, args)
end

-- Double Ctrl-A (or Ctrl-A then Alt-A) sends a real Ctrl-A to the shell.
pref("ctrl+a", "pane.send_key", { key = "ctrl+a" })
pref("alt+a", "pane.send_key", { key = "ctrl+a" })
pref("r", "client.config.reload")

-- client.tab.new from a prefix binding opened a new app window in the
-- October beta, so the window is created explicitly in the current session.
-- Every window is named at birth, as in tmux: the name prompt comes first,
-- and an empty or cancelled answer creates nothing.
rex.action {
  name = "tmux_new_window",
  title = "New Window in Current Session",
  category = "Tab",
  run = function(ctx, args)
    assert(ctx.session_id, "No current session")
    if rex.tmux and rex.tmux.close_popup then rex.tmux.close_popup(ctx.session_id) end
    local label
    if rex.ui == nil then
      rex.log("warn", "tmux_new_window: this server has no rex.ui; creating an unnamed window")
    else
      local text, why = rex.ui.input {
        title = "New window",
        placeholder = "window name",
        confirm = "Create",
      }
      if text == nil then
        if why ~= "cancelled" then rex.log("warn", "tmux_new_window: " .. tostring(why)) end
        return
      end
      label = text:gsub("^%s+", ""):gsub("%s+$", "")
      if label == "" then return end
    end
    -- tmux's new-window -c "#{pane_current_path}": start where the focused pane is.
    local cwd
    if ctx.block_id then
      local proc = rex.block.call("com.superlogical.terminal", "process", { session_id = ctx.session_id, block_id = ctx.block_id })
      cwd = proc and proc.foreground and proc.foreground.cwd
      if type(cwd) ~= "string" or cwd:sub(1, 1) ~= "/" then
        local pwd = rex.block.call("com.superlogical.terminal", "pwd", { session_id = ctx.session_id, block_id = ctx.block_id })
        local path = pwd and pwd.pwd
        if type(path) == "string" then
          local encoded = path:match("^file://[^/]*(/.*)$")
          cwd = encoded and encoded:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end) or nil
        end
      end
    end
    local options = (type(cwd) == "string" and cwd:sub(1, 1) == "/") and { cwd = cwd } or nil
    local result, err = rex.session.new_window {
      session_id = ctx.session_id,
      window_label = label,
      layout = rex.layout.block { flavor = "com.superlogical.terminal.shell", options = options },
    }
    assert(result, err)
    rex.client.queue("session.select", {
      session_id = ctx.session_id,
      window_id = result.window_id,
    })
    return result
  end,
}
pref("c", "tmux_new_window")

-- tmux's close keys: x closes the pane, & (shift+7) closes the window.
pref("x", "tmux_kill_pane") -- a lone pane closes its tab, like tmux (modules/zoom.lua)
pref("shift+7", "client.tab.close")

-- tmux's command prompt, prefix :, opens Rex's command palette.
pref("shift+;", "client.palette.toggle")
-- Tab switches record the window they leave, so Last Window knows it.
local function tab_switch(name, title, client_action, args)
  rex.action {
    name = name,
    title = title,
    category = "Tab",
    repeats = true,
    run = function(ctx)
      if ctx.session_id and rex.tmux and rex.tmux.remember_window then
        rex.tmux.remember_window(ctx.session_id)
      end
      if ctx.session_id and rex.tmux and rex.tmux.close_popup then
        rex.tmux.close_popup(ctx.session_id)
      end
      rex.client.queue(client_action, args)
    end,
  }
end
tab_switch("tmux_tab_next", "Next Tab (remembered)", "client.tab.next")
tab_switch("tmux_tab_previous", "Previous Tab (remembered)", "client.tab.previous")
for index = 1, 7 do
  tab_switch("tmux_tab_goto_" .. index, "Tab " .. index .. " (remembered)", "client.tab.goto", { index = index })
end
pref("n", "tmux_tab_next")
pref("b", "tmux_tab_previous")

-- | and _ : Rex spells shifted keys as the unshifted key plus shift.
pref("shift+\\", "tmux_split", { direction = "right" }) -- unzooms first, like tmux (modules/zoom.lua)
pref("shift+-", "tmux_split", { direction = "down" })

local directions = { h = "left", j = "down", k = "up", l = "right" }
for key, direction in pairs(directions) do
  pref(key, "pane.focus", { direction = direction })
  -- Percent of the split, not tmux's five cells.
  pref("shift+" .. key, "pane.resize", { direction = direction, amount = 5 })
end

pref("shift+left", "client.tab.move", { direction = "backward" })
pref("shift+right", "client.tab.move", { direction = "forward" })

-- Ctrl-A then Ctrl-X toggled tmux's status bar; the sidebar is Rex's.
pref("ctrl+x", "client.sidebar.toggle")

-- Tabs without the prefix (tmux's -n bindings).
rex.bind("alt+i", "tmux_tab_previous")
rex.bind("alt+o", "tmux_tab_next")
rex.bind("alt+[", "tmux_tab_previous")
rex.bind("alt+]", "tmux_tab_next")
for index = 1, 7 do
  rex.bind("alt+" .. index, "tmux_tab_goto_" .. index)
end

-- Zoom (Alt-Z, Alt-Q, prefix z, prefix o) lives in modules/zoom.lua.
