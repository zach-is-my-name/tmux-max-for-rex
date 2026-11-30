-- A sessionx-style picker: every window of every session in one list,
-- as "session:N label". Pick one to jump straight to it.

local function window_items(current_session)
  local list, err = rex.call("session.list")
  if list == nil then error(err, 0) end
  local sessions = list.sessions or {}
  -- Current session first, the rest in server order.
  table.sort(sessions, function(a, b)
    local ac, bc = a.session_id == current_session, b.session_id == current_session
    if ac ~= bc then return ac end
    return false
  end)
  local items = {}
  for _, s in ipairs(sessions) do
    local v = rex.session.view { session_id = s.session_id }
    if v ~= nil then
      for i, w in ipairs(v.windows or {}) do
        local active = (w.window_id == v.active_window_id)
        local focused_label
        for _, layer in ipairs(w.layers or {}) do
          for _, b in ipairs(layer.blocks or {}) do
            if b.block_id == w.focused_block_id then focused_label = b.label end
          end
        end
        items[#items + 1] = {
          id = s.session_id .. "|" .. w.window_id,
          title = string.format("%s:%d %s", s.label, i, w.label or ""),
          subtitle = focused_label,
          icon = "terminal",
          detail = (s.session_id == current_session and active) and "current"
            or (active and "active" or nil),
        }
      end
    end
  end
  return items
end

rex.action {
  name = "tmux_window_list",
  title = "List Every Session Window",
  description = "The rows the picker shows, for scripts and checks.",
  category = "Session",
  run = function(ctx, args)
    return { items = window_items(ctx.session_id) }
  end,
}

rex.action {
  name = "tmux_pick_window",
  title = "Go to Session Window…",
  description = "Fuzzy-pick any window of any session, like tmux-sessionx.",
  category = "Session",
  keywords = "sessionx fzf tree choose-tree switch jump",
  run = function(ctx, args)
    -- rex.ui arrived with a newer server than the one this config was first
    -- loaded on. Until the server is restarted, fall back to Go to Anything.
    if rex.ui == nil then
      rex.log("warn", "tmux_pick_window: this server has no rex.ui; using pane.go_to")
      rex.client.queue("pane.go_to")
      return
    end
    local items = window_items(ctx.session_id)
    local choice, why = rex.ui.pick {
      title = "Session window",
      placeholder = "session:window",
      items = items,
    }
    if choice == nil then
      if why ~= "cancelled" then rex.log("warn", "tmux_pick_window: " .. tostring(why)) end
      return
    end
    local session_id, window_id = choice:match("^(.-)|(.+)$")
    if session_id ~= ctx.session_id then
      rex.tmux.remember_session(ctx.session_id)
      rex.client.queue("session.select", { session_id = session_id, window_id = window_id })
      return { session_id = session_id, window_id = window_id }
    end
    return { session_id = session_id, window_id = rex.tmux.goto_window(session_id, window_id) }
  end,
}

-- The same rows in a floating fzf pane, like tmux-sessionx's popup. The pane
-- runs modules/window_picker.sh, and Enter there calls back into
-- tmux_goto_picked through the rex CLI with -C <app>. That callback queues a
-- client action, so the app's Remote Control (Settings > General) must be
-- on. The layer is created with `rex api call session.new_layer`, the launch
-- path rex-project-picker proved on Beta.

local module_dir = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)/")
local popup_tools = {
  rex  = "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex",
  bash = "/opt/homebrew/bin/bash",
  fzf  = "/opt/homebrew/bin/fzf",
}
local popup_bounds = { 0.13, 0.10, 0.74, 0.72 } -- x, y, w, h as fractions of the window
local popup_label = "Session window picker"
local popup_layers = {} -- session_id -> the layer this module opened there

-- One popup per session. A held key auto-repeats the binding, and every
-- repeat would stack another identical popup behind the first. Returns the
-- open popup's layer id and the window it is in, or nil.
local function find_popup(session_id)
  local v = rex.session.view { session_id = session_id }
  if v == nil then return nil end
  local mine = popup_layers[session_id]
  for _, w in ipairs(v.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      if layer.kind ~= "tiled" then
        if mine and layer.layer_id == mine then return layer.layer_id, w.window_id, v.active_window_id end
        for _, b in ipairs(layer.blocks or {}) do
          if b.label == popup_label then return layer.layer_id, w.window_id, v.active_window_id end
        end
      end
    end
  end
  popup_layers[session_id] = nil
  return nil
end

local function app_client(ctx)
  local list, err = rex.call("client.list")
  if list == nil then error(err, 0) end
  local apps = {}
  for _, c in ipairs(list.clients or {}) do
    if c.info and c.info.kind == "app" and c.connection_state == "connected" then
      if c.client_id == ctx.client_id then return c.client_id end
      apps[#apps + 1] = c.client_id
    end
  end
  if #apps ~= 1 then error("Expected exactly one connected Rex app", 0) end
  return apps[1]
end

local function session_label(session_id)
  local list, err = rex.call("session.list")
  if list == nil then error(err, 0) end
  for _, s in ipairs(list.sessions or {}) do
    if s.session_id == session_id then return s.label or "" end
  end
  return ""
end

-- "id<TAB>display": fzf shows and matches only the display part (--with-nth,
-- --nth 2..). The current window is bold with a tmux-style "*".
local function popup_rows(current_session)
  local rows = {}
  for _, it in ipairs(window_items(current_session)) do
    local text = it.title
    if it.detail == "current" then text = "\27[1m" .. text .. "*\27[0m" end
    if it.subtitle and it.subtitle ~= "" then
      text = text .. "  \27[2m" .. it.subtitle .. "\27[0m"
    end
    rows[#rows + 1] = it.id .. "\t" .. text
  end
  return rows
end

-- Close an open picker popup, wherever it is. Navigation actions call this
-- on their way out of a tab, so a popup never gets stranded behind them.
rex.tmux = rex.tmux or {}
rex.tmux.close_popup = function(session_id)
  local layer = find_popup(session_id)
  if layer then
    rex.session.close_layer { session_id = session_id, layer_id = layer }
    popup_layers[session_id] = nil
  end
end

rex.action {
  name = "tmux_pick_window_popup",
  title = "Go to Session Window (fzf popup)…",
  description = "The session:window list in a floating fzf pane, like tmux-sessionx.",
  category = "Session",
  keywords = "sessionx fzf popup choose-tree switch jump",
  run = function(ctx, args)
    assert(ctx.session_id, "Run this in a Rex session")
    local open_layer, open_window, active_window = find_popup(ctx.session_id)
    if open_layer then
      if open_window == active_window then
        -- Already up in this tab (a held key repeating): raise and focus it.
        rex.session.set_layer_state { session_id = ctx.session_id, layer_id = open_layer, state = "normal", focus = true }
        return { already_open = true, raised = true }
      end
      -- Stranded in another tab: close it and open a fresh one here.
      rex.session.close_layer { session_id = ctx.session_id, layer_id = open_layer }
      popup_layers[ctx.session_id] = nil
    end
    local client = app_client(ctx)
    -- Rex starts the command through login with argv0 "-bash", which makes
    -- bash a login shell; --noprofile --norc skips the profile files.
    local command = {
      popup_tools.bash, "--noprofile", "--norc", module_dir .. "/window_picker.sh", "pick",
      popup_tools.rex, popup_tools.fzf, client, ctx.server or "",
      session_label(ctx.session_id),
    }
    local rows = popup_rows(ctx.session_id)
    for _, row in ipairs(rows) do command[#command + 1] = row end
    local request = {
      session_id = ctx.session_id,
      bounds = popup_bounds,
      focus = true,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          label = popup_label,
          -- login = false: without it macOS runs the command under /usr/bin/login,
          -- which costs ~0.5 s with Rex's inherited open-file limit.
          options = { command = command, shell = "none", login = false, cwd = os.getenv("HOME") },
        },
      },
    }
    local argv = { popup_tools.rex, "--autostart=false", "--color=never" }
    if ctx.server and ctx.server ~= "" then
      argv[#argv + 1] = "-S"
      argv[#argv + 1] = ctx.server
    end
    local body, jerr = rex.json.encode(request)
    if body == nil then error(jerr, 0) end
    for _, v in ipairs({ "api", "call", "session.new_layer", body }) do argv[#argv + 1] = v end
    local p, err = rex.exec(argv, { timeout = 10 })
    if p == nil then error(err, 0) end
    if not p.ok then error("Open popup: " .. tostring(p.stderr), 0) end
    local result = rex.json.decode(p.stdout)
    if result and result.layer_id then popup_layers[ctx.session_id] = result.layer_id end
    return { layer_id = result and result.layer_id, rows = #rows }
  end,
}

rex.action {
  name = "tmux_goto_picked",
  title = "Go to Picked Session Window",
  description = "The popup picker's callback. id is session_id|window_id.",
  category = "Session",
  args = { id = "string" },
  run = function(ctx, args)
    local session_id, window_id = args.id:match("^(.-)|(.+)$")
    assert(session_id and window_id, "Expected id=session_id|window_id")
    -- ctx.session_id is the popup's session: the one the picker was opened in.
    if session_id ~= ctx.session_id then
      rex.tmux.remember_session(ctx.session_id)
      rex.client.queue("session.select", { session_id = session_id, window_id = window_id })
      return { session_id = session_id, window_id = window_id }
    end
    return { session_id = session_id, window_id = rex.tmux.goto_window(session_id, window_id) }
  end,
}

rex.bind("alt+m", "tmux_pick_window_popup") -- @sessionx-bind: the fzf popup
rex.bind("alt+w", "tmux_pick_window")       -- choose-tree, in the command palette
-- Alt-P is the unwrapped paste, in modules/clipboard.lua.
