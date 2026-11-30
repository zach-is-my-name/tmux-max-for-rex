-- Zoom without Rex's zoom state. pane.zoom always draws a restore capsule on
-- the zoomed pane (preview.16), even with pane headers hidden and every pane
-- button hidden. A pane floated over its whole tab looks the same and draws
-- nothing. The pane stays in its window, so the picker, the sidebar and
-- navigation see no change.
--
-- Focus belongs to the app. A server-side focus change made inside a key-bound
-- action is pulled back by the app a moment later (traced 2026-11-29), so this
-- module never moves focus itself: Alt-Z works on the pane the keys come from,
-- and Alt-Q rearranges the panes with swaps, then asks the app to focus its
-- next pane with its own action. Swaps keep the floating layer and only change
-- its occupant; opening or closing a layer during a switch is what made the
-- app pull focus back.

local zoom_bounds = { 0, 0, 1, 1 }
-- window_id -> { origin, block, layer, anchor, direction, side, ratio }
--   origin: the pane zoomed first; its split is recorded in anchor/direction/
--           side/ratio, and while zoomed it has no slot of its own.
--   block:  the pane in the zoom now. When it isn't the origin, the origin sits
--           in its slot, swapped there by Alt-Q.
local zoomed = {}

-- The memory survives `rex config reload` through a state file, so an unzoom
-- after a reload still restores the exact split.
local state_dir = os.getenv("HOME") .. "/.local/state/rex"
local state_file = state_dir .. "/zoom.json"
local function save_state()
  local f = io.open(state_file, "w")
  if f == nil then
    rex.exec({ "/bin/mkdir", "-p", state_dir }, { timeout = 2 })
    f = io.open(state_file, "w")
  end
  if f == nil then rex.log("warn", "zoom: cannot write " .. state_file) return end
  f:write(tostring(rex.json.encode(zoomed)))
  f:close()
end
local function load_state()
  local f = io.open(state_file, "r")
  if f == nil then return end
  local text = f:read("*a")
  f:close()
  local data = text and rex.json.decode(text)
  if type(data) == "table" then zoomed = data end
end
load_state()

local function view(session_id)
  local v, err = rex.session.view { session_id = session_id }
  if v == nil then error(err, 0) end
  return v
end

local function get_window(v, window_id)
  for _, w in ipairs(v.windows or {}) do
    if w.window_id == window_id then return w end
  end
end

-- The window and layer holding a block.
local function find_block(v, block_id)
  for _, w in ipairs(v.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then return w, layer end
      end
    end
  end
end

local function tiled_layer(w)
  for _, layer in ipairs(w.layers or {}) do
    if layer.kind == "tiled" then return layer end
  end
end

local function first_block(node)
  if node == nil then return nil end
  if node.block_id then return node.block_id end
  if node.split then return first_block(node.split.before) or first_block(node.split.after) end
end

-- Every block of a layout, in before/after order.
local function tiled_order(node, out)
  out = out or {}
  if node == nil then return out end
  if node.block_id then out[#out + 1] = node.block_id return out end
  if node.split then
    tiled_order(node.split.before, out)
    tiled_order(node.split.after, out)
  end
  return out
end

local function index_of(list, id)
  for i, v in ipairs(list) do
    if v == id then return i end
  end
end

-- Where a block sits in the layout tree: the split it is a direct child of,
-- its side, and a block on the other side to put it back beside.
local function placement(node, block_id)
  if node == nil or node.split == nil then return nil end
  local s = node.split
  if s.before and s.before.block_id == block_id then
    return { side = "before", anchor = first_block(s.after), direction = s.direction, ratio = s.ratio }
  end
  if s.after and s.after.block_id == block_id then
    return { side = "after", anchor = first_block(s.before), direction = s.direction, ratio = s.ratio }
  end
  return placement(s.before, block_id) or placement(s.after, block_id)
end

local function covers_window(bounds)
  if type(bounds) ~= "table" then return false end
  local x, y, w, h = bounds[1] or bounds.x, bounds[2] or bounds.y, bounds[3] or bounds.w, bounds[4] or bounds.h
  return x == 0 and y == 0 and w == 1 and h == 1
end

-- A full-window floating layer: a zoom, remembered or not. It holds one pane,
-- or more when a split was made inside it (pane.split on the zoomed pane).
local function zoom_layer(w)
  for _, layer in ipairs(w.layers or {}) do
    if layer.kind ~= "tiled" and layer.state ~= "minimized" and #(layer.blocks or {}) >= 1 and covers_window(layer.bounds) then
      return layer
    end
  end
end

local function has_block(layer, block_id)
  for _, b in ipairs(layer and layer.blocks or {}) do
    if b.block_id == block_id then return true end
  end
  return false
end

local function pane_count(w)
  local n = 0
  for _, layer in ipairs(w.layers or {}) do n = n + #(layer.blocks or {}) end
  return n
end

local function swap(session_id, a, b)
  local r, err = rex.session.swap_blocks { session_id = session_id, block_id = a, other_block_id = b }
  if r == nil then error(err, 0) end
  return r
end

-- Float a tiled pane over its whole tab and remember the split it came from.
local function zoom(session_id, block_id)
  local v = view(session_id)
  local w, layer = find_block(v, block_id)
  if w == nil then error("No such pane", 0) end
  if layer.kind ~= "tiled" then
    return { window_id = w.window_id, zoomed = false, reason = "the focused pane floats outside the zoom" }
  end
  local tiled = tiled_layer(w)
  if #(tiled.blocks or {}) < 2 then
    return { window_id = w.window_id, zoomed = false, reason = "alone in its tab" }
  end
  local where = placement(tiled.layout, block_id)
  if where == nil or where.anchor == nil then error("Cannot find this pane's split", 0) end
  local r, err = rex.session.float_block { session_id = session_id, block_id = block_id, bounds = zoom_bounds }
  if r == nil then error(err, 0) end
  where.origin, where.block, where.layer = block_id, block_id, r.layer_id
  where.cycle = tiled_order(tiled.layout) -- the pane order Alt-Q walks, like tmux's pane indexes
  zoomed[w.window_id] = where
  save_state()
  return { window_id = w.window_id, zoomed = true, block_id = block_id }
end

-- The zoom record for a window, or nil when nothing is zoomed, with the window
-- refreshed. A split made inside the zoom is undone first: the extra panes
-- become tiled panes beside the zoom's anchor, which is where tmux leaves them
-- after splitting a zoomed window (it unzooms before it splits). A zoom this
-- module doesn't remember (the memory predates it, or was lost) gets a record
-- that puts the pane back beside the first tiled pane, 50/50.
local function zoom_record(session_id, w)
  local z = zoomed[w.window_id]
  local layer = zoom_layer(w)
  if layer == nil then
    if z then zoomed[w.window_id] = nil save_state() end
    return nil, w
  end
  if #layer.blocks > 1 then
    local keep = (z and has_block(layer, z.block)) and z.block or layer.blocks[1].block_id
    local tiled = tiled_layer(w)
    local anchor = (z and has_block(tiled, z.anchor)) and z.anchor or first_block(tiled and tiled.layout)
    if anchor == nil then error("No tiled pane to put the split panes beside", 0) end
    for _, b in ipairs(layer.blocks) do
      if b.block_id ~= keep then
        local where = placement(layer.layout, b.block_id) or {}
        local r, err = rex.session.move_block {
          session_id = session_id, block_id = b.block_id, anchor_block_id = anchor,
          direction = where.direction or "vertical", side = where.side or "after", ratio = 0.5,
        }
        if r == nil then error(err, 0) end
      end
    end
    w = get_window(view(session_id), w.window_id)
    layer = zoom_layer(w)
    if layer == nil then return nil, w end
  end
  if z == nil or not has_block(layer, z.block) then
    local tiled = tiled_layer(w)
    z = {
      origin = layer.blocks[1].block_id, block = layer.blocks[1].block_id, layer = layer.layer_id,
      anchor = first_block(tiled and tiled.layout), direction = "vertical", side = "before", ratio = 0.5,
    }
    zoomed[w.window_id] = z
    save_state()
  end
  z.origin = z.origin or z.block
  return z, w
end

-- Put the zoom away and restore the split exactly. Returns false when the
-- window has no zoom.
local function unzoom(session_id, window_id)
  local w = get_window(view(session_id), window_id)
  if w == nil then return false end
  local z
  z, w = zoom_record(session_id, w)
  if z == nil then return false end
  -- Another pane was switched into the zoom: it goes home first, so the
  -- origin floats again and its own split can be rebuilt.
  if z.block ~= z.origin and has_block(tiled_layer(w), z.origin) then
    swap(session_id, z.block, z.origin)
    z.block = z.origin
    w = get_window(view(session_id), window_id)
  end
  local tiled = tiled_layer(w)
  if not has_block(tiled, z.anchor) then z.anchor = first_block(tiled and tiled.layout) end
  if z.anchor == nil then error("No pane to put this one back beside", 0) end
  local r, err = rex.session.move_block {
    session_id = session_id, block_id = z.block, anchor_block_id = z.anchor,
    direction = z.direction, side = z.side, ratio = z.ratio,
  }
  if r == nil then error(err, 0) end
  -- The emptied floating layer should go with its block; close it if it stayed.
  local after = get_window(view(session_id), window_id)
  for _, layer in ipairs(after and after.layers or {}) do
    if layer.layer_id == z.layer and #(layer.blocks or {}) == 0 then
      rex.session.close_layer { session_id = session_id, layer_id = layer.layer_id }
    end
  end
  zoomed[window_id] = nil
  save_state()
  return true
end

-- Move the zoom to another pane with swaps: the floating layer stays, only its
-- occupant changes, and the origin always sits in the zoomed pane's slot.
local function switch_to(session_id, z, target)
  if z.block == target then return end
  if z.block ~= z.origin then
    swap(session_id, z.block, z.origin) -- the current pane goes home, the origin floats
    z.block = z.origin
  end
  if target ~= z.origin then
    swap(session_id, z.origin, target) -- the target floats, the origin takes its slot
    z.block = target
  end
  save_state()
end

-- The pane after the zoomed one, wrapping around, in the order the panes had
-- when the zoom began. Swaps shuffle the tiled slots while zoomed, so the
-- layout order is no guide; this is tmux's stable pane-index order. Panes
-- closed since are dropped, panes split since are appended.
local function next_pane(w, z)
  local tiled = tiled_layer(w)
  local present = tiled_order(tiled and tiled.layout)
  local alive, seen, cycle = { [z.block] = true }, {}, {}
  for _, id in ipairs(present) do alive[id] = true end
  for _, id in ipairs(z.cycle or { z.origin }) do
    if alive[id] and not seen[id] then cycle[#cycle + 1] = id seen[id] = true end
  end
  for _, id in ipairs(present) do
    if not seen[id] then cycle[#cycle + 1] = id seen[id] = true end
  end
  if not seen[z.block] then cycle[#cycle + 1] = z.block end
  z.cycle = cycle
  if #cycle < 2 then return nil end
  local i = index_of(cycle, z.block) or 0
  return cycle[i % #cycle + 1]
end

-- How many of the app's own next-pane hops take the pressed pane, now tiled,
-- to the zoomed one: the app walks the tiled panes in layout order and reaches
-- the floating pane after the last of them (observed with three panes).
local function hops_to_zoom(w, pressed)
  local tiled = tiled_layer(w)
  local order = tiled_order(tiled and tiled.layout)
  local idx = index_of(order, pressed)
  if idx == nil then return 1 end
  return #order - idx + 1
end

rex.action {
  name = "tmux_zoom_toggle",
  title = "Zoom Pane (floating, no capsule)",
  description = "resize-pane -Z without Rex's zoom state: float the pane over its tab, or put it back.",
  category = "Pane",
  keywords = "zoom maximize restore float",
  run = function(ctx, args)
    assert(ctx.session_id and ctx.block_id, "No focused pane")
    local w = find_block(view(ctx.session_id), ctx.block_id)
    assert(w, "No window for the focused pane")
    local z
    z, w = zoom_record(ctx.session_id, w)
    if z == nil then return zoom(ctx.session_id, ctx.block_id) end
    if z.block == ctx.block_id then
      unzoom(ctx.session_id, w.window_id)
      return { window_id = w.window_id, zoomed = false }
    end
    -- The keys go to a pane hidden under another pane's zoom: zoom this one instead.
    switch_to(ctx.session_id, z, ctx.block_id)
    return { window_id = w.window_id, zoomed = true, block_id = ctx.block_id }
  end,
}

rex.action {
  name = "tmux_next_pane_zoom",
  title = "Next Pane and Zoom",
  description = "select-pane -t .+1 followed by resize-pane -Z, with the floating zoom. The panes swap places in the zoom; the app then focuses its next pane.",
  category = "Pane",
  repeats = true,
  run = function(ctx, args)
    assert(ctx.session_id and ctx.block_id, "No focused pane")
    local w = find_block(view(ctx.session_id), ctx.block_id)
    assert(w, "No window for the focused pane")
    if pane_count(w) < 2 then return { window_id = w.window_id, switched = false, reason = "alone in its tab" } end
    local z
    z, w = zoom_record(ctx.session_id, w)
    if z == nil then
      -- Not zoomed yet: zoom the pane the keys come from, then move on from it.
      local r = zoom(ctx.session_id, ctx.block_id)
      if not r.zoomed then return r end
      w = get_window(view(ctx.session_id), w.window_id)
      z, w = zoom_record(ctx.session_id, w)
    elseif z.block ~= ctx.block_id then
      -- The keys go to a pane hidden under the zoom: bring the zoom to it first.
      switch_to(ctx.session_id, z, ctx.block_id)
      w = get_window(view(ctx.session_id), w.window_id)
    end
    local target = next_pane(w, z)
    assert(target, "No next pane")
    switch_to(ctx.session_id, z, target)
    -- Only the app can move its keyboard focus: its own next-pane action runs
    -- once this returns, as many times as it takes to get from the pane the
    -- keys came from, now tiled, to the pane in the zoom.
    w = get_window(view(ctx.session_id), w.window_id)
    local hops = hops_to_zoom(w, ctx.block_id)
    for _ = 1, hops do rex.client.queue("pane.focus_next") end
    return { window_id = w.window_id, zoomed = true, block_id = target, from = ctx.block_id, hops = hops }
  end,
}

rex.action {
  name = "tmux_split",
  title = "Split Pane (unzoom first)",
  description = "split-window: a zoomed tab unzooms before the split, so the new pane is a tiled pane, not a split inside the zoom.",
  category = "Pane",
  args = { direction = "string" },
  run = function(ctx, args)
    assert(ctx.session_id and ctx.block_id, "No focused pane")
    local w = find_block(view(ctx.session_id), ctx.block_id)
    assert(w, "No window for the focused pane")
    local z
    z, w = zoom_record(ctx.session_id, w)
    if z then unzoom(ctx.session_id, w.window_id) end
    rex.client.queue("pane.split", { direction = args.direction })
    return { window_id = w.window_id, direction = args.direction, unzoomed = z ~= nil }
  end,
}

rex.action {
  name = "tmux_kill_pane",
  title = "Kill Pane (tmux)",
  description = "kill-pane: close the pane the keys come from. A tab's last pane closes the tab, since the app's Close Pane does nothing for a lone pane and the key then falls through to the program.",
  category = "Pane",
  run = function(ctx, args)
    assert(ctx.session_id and ctx.block_id, "No focused pane")
    local w = find_block(view(ctx.session_id), ctx.block_id)
    assert(w, "No window for the focused pane")
    if pane_count(w) > 1 then
      rex.client.queue("pane.close")
      return { window_id = w.window_id, closing = "pane" }
    end
    rex.client.queue("client.tab.close")
    return { window_id = w.window_id, closing = "tab" }
  end,
}

rex.bind("alt+z", "tmux_zoom_toggle")
rex.bind("ctrl+a>z", "tmux_zoom_toggle")
rex.bind("alt+q", "tmux_next_pane_zoom")
rex.bind("ctrl+a>o", "tmux_next_pane_zoom")
