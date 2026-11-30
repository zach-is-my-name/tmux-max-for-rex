-- Last window, last session, and the pane pop-out/return round trip.
-- State lives in this file for as long as the config stays loaded; a
-- `rex config reload` forgets it. Switches made with the mouse or the
-- sidebar are not recorded, only the ones made through these actions.

local last_window = {}   -- session_id -> the window that was active before
local last_session = nil -- the session that was current before a switch
local popped = {}        -- session_id -> { block, anchor, window }

-- last_window and last_session survive `rex config reload` through a state
-- file; popped stays in memory.
local state_dir = os.getenv("HOME") .. "/.local/state/rex"
local state_file = state_dir .. "/navigation.json"
local function save_state()
  -- One entry per live session; keys of destroyed sessions are dropped.
  local list = rex.call("session.list")
  if list and list.sessions then
    local alive = {}
    for _, sess in ipairs(list.sessions) do alive[sess.session_id] = true end
    for id in pairs(last_window) do
      if not alive[id] then last_window[id] = nil end
    end
    if last_session and not alive[last_session] then last_session = nil end
  end
  local body = rex.json.encode({ last_window = last_window, last_session = last_session })
  local f = io.open(state_file, "w")
  if f == nil then
    rex.exec({ "/bin/mkdir", "-p", state_dir }, { timeout = 2 })
    f = io.open(state_file, "w")
  end
  if f == nil then rex.log("warn", "navigation: cannot write " .. state_file) return end
  f:write(tostring(body))
  f:close()
end
local function load_state()
  local f = io.open(state_file, "r")
  if f == nil then return end
  local text = f:read("*a")
  f:close()
  local data = text and rex.json.decode(text)
  if type(data) ~= "table" then return end
  if type(data.last_window) == "table" then last_window = data.last_window end
  if type(data.last_session) == "string" then last_session = data.last_session end
end
load_state()

local function view(session_id)
  local v, err = rex.session.view { session_id = session_id }
  if v == nil then error(err, 0) end
  return v
end

local function find_window(v, window_id)
  for _, w in ipairs(v.windows or {}) do
    if w.window_id == window_id then return w end
  end
end

local function show(session_id, window_id)
  local ok, err = pcall(rex.client.queue, "session.select", {
    session_id = session_id,
    window_id = window_id,
  })
  if not ok then rex.log("debug", "navigation: no client to show window: " .. tostring(err)) end
end

-- Record the active window of a session, then focus another one.
local function goto_window(session_id, window_id)
  local v = view(session_id)
  if v.active_window_id == window_id then return v.active_window_id end
  last_window[session_id] = v.active_window_id
  save_state()
  local r, err = rex.session.focus_window { session_id = session_id, window_id = window_id }
  if r == nil then error(err, 0) end
  show(session_id, window_id)
  return window_id
end

rex.action {
  name = "tmux_goto_window",
  title = "Go to Window by ID",
  category = "Tab",
  args = { session_id = "string?", window_id = "string" },
  run = function(ctx, args)
    local session_id = args.session_id or ctx.session_id
    assert(session_id, "No current session")
    if session_id ~= ctx.session_id then
      last_session = ctx.session_id
      save_state()
    end
    return { window_id = goto_window(session_id, args.window_id) }
  end,
}

rex.action {
  name = "tmux_last_window",
  title = "Last Window",
  description = "tmux last-window: the tab that was active before this one.",
  category = "Tab",
  run = function(ctx, args)
    assert(ctx.session_id, "No current session")
    if rex.tmux.close_popup then rex.tmux.close_popup(ctx.session_id) end
    local target = last_window[ctx.session_id]
    local v = view(ctx.session_id)
    if target == nil or find_window(v, target) == nil or target == v.active_window_id then
      -- Nothing remembered (or it is gone): fall back to the app's own focus
      -- history, which records every switch however it was made.
      last_window[ctx.session_id] = nil
      save_state()
      rex.client.queue("client.navigate.back")
      return { fallback = "client.navigate.back" }
    end
    return { window_id = goto_window(ctx.session_id, target) }
  end,
}

rex.action {
  name = "tmux_last_session",
  title = "Last Session",
  description = "tmux switch-client -l: the session that was current before this one.",
  category = "Session",
  run = function(ctx, args)
    assert(ctx.session_id, "No current session")
    if rex.tmux.close_popup then rex.tmux.close_popup(ctx.session_id) end
    if last_session == nil or last_session == ctx.session_id then
      error("No last session yet", 0)
    end
    local target = last_session
    local v, err = rex.session.view { session_id = target }
    if v == nil then
      last_session = nil
      error("The last session is gone: " .. tostring(err), 0)
    end
    last_session = ctx.session_id
    save_state()
    rex.client.queue("session.select", { session_id = target })
    return { session_id = target }
  end,
}

-- Next / previous session, recording where we came from.
for _, name in ipairs({ "next", "previous" }) do
  rex.action {
    name = "tmux_session_" .. name,
    title = (name == "next") and "Next Session (remembered)" or "Previous Session (remembered)",
    category = "Session",
    run = function(ctx, args)
      if rex.tmux.close_popup then rex.tmux.close_popup(ctx.session_id) end
      last_session = ctx.session_id
      save_state()
      rex.client.queue("session." .. name)
    end,
  }
end

-- Prefix Up: move this pane to its own tab, remembering where it sat.
rex.action {
  name = "tmux_pane_pop",
  title = "Pop Pane Out to New Tab",
  description = "Moves the focused pane to a new tab; Return Pane puts it back.",
  category = "Pane",
  run = function(ctx, args)
    assert(ctx.session_id and ctx.block_id, "No focused pane")
    local v = view(ctx.session_id)
    local origin, anchor
    for _, w in ipairs(v.windows or {}) do
      for _, layer in ipairs(w.layers or {}) do
        local here = false
        for _, b in ipairs(layer.blocks or {}) do
          if b.block_id == ctx.block_id then here = true end
        end
        if here then
          origin = w.window_id
          for _, b in ipairs(layer.blocks or {}) do
            if b.block_id ~= ctx.block_id and anchor == nil then anchor = b.block_id end
          end
        end
      end
    end
    if anchor == nil then error("This pane is alone in its tab already", 0) end
    popped[ctx.session_id] = { block = ctx.block_id, anchor = anchor, window = origin }
    rex.client.queue("pane.move_to_new_tab")
  end,
}

-- Prefix Down: put the popped pane back beside the pane it was next to.
rex.action {
  name = "tmux_pane_return",
  title = "Return Popped Pane",
  category = "Pane",
  run = function(ctx, args)
    assert(ctx.session_id, "No current session")
    local p = popped[ctx.session_id]
    if p == nil then error("No popped pane to return", 0) end
    local r, err = rex.session.move_block {
      session_id = ctx.session_id,
      block_id = p.block,
      anchor_block_id = p.anchor,
      direction = "horizontal",
      side = "after",
      ratio = 0.5,
    }
    if r == nil then error(err, 0) end
    popped[ctx.session_id] = nil
    local v = view(ctx.session_id)
    if find_window(v, p.window) then
      last_window[ctx.session_id] = v.active_window_id
      rex.session.focus_window { session_id = ctx.session_id, window_id = p.window }
      show(ctx.session_id, p.window)
    end
    return { block_id = p.block, window_id = p.window }
  end,
}

-- Expose the recorder for the picker module.
rex.tmux = rex.tmux or {}
rex.tmux.remember_session = function(from) last_session = from save_state() end
rex.tmux.goto_window = goto_window
-- Record the active window before a tab switch the app performs itself.
rex.tmux.remember_window = function(session_id)
  local v = rex.session.view { session_id = session_id }
  if v and v.active_window_id then
    last_window[session_id] = v.active_window_id
    save_state()
  end
end

rex.bind("alt+shift+l", "tmux_last_window")
rex.bind("ctrl+a>tab", "tmux_last_window")
rex.bind("alt+l", "tmux_last_session")
rex.bind("alt+9", "tmux_session_previous")
rex.bind("alt+shift+9", "tmux_session_next")      -- Alt+(
rex.bind("alt+shift+0", "tmux_session_previous")  -- Alt+)
rex.bind("ctrl+a>up", "tmux_pane_pop")
rex.bind("ctrl+a>down", "tmux_pane_return")
