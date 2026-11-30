-- tmux's display-message: Alt-N flashes "session:index label" of the current
-- window in a small floating pane near the bottom of the tab for a moment.
-- The pane runs a one-shot printf and exits, which closes the layer; it
-- never takes focus, so typing continues where it was.

local display_y = 0.88          -- top edge, as a window fraction
local display_fallback = { 0.40, 0.88, 0.20, 0.06 }

-- The focused pane's cell size and its share of the window give the window's
-- size in cells, so the box can be as wide as the text and two rows tall.
local function leaf_rect(node, block_id)
  if node == nil then return nil end
  if node.block_id == block_id then return node.rect end
  if node.split then return leaf_rect(node.split.before, block_id) or leaf_rect(node.split.after, block_id) end
end
local function bounds_for(session_id, block_id, text)
  if block_id == nil then return display_fallback end
  local size = rex.block.call("com.superlogical.terminal", "size", { session_id = session_id, block_id = block_id })
  local v = rex.session.view { session_id = session_id }
  if not (size and size.columns and size.rows and v) then return display_fallback end
  local share_w, share_h
  for _, w in ipairs(v.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then
          local lb = layer.bounds or { 0, 0, 1, 1 }
          local r = leaf_rect(layer.layout, block_id) or { 0, 0, 1, 1 }
          share_w, share_h = (lb[3] or lb.w or 1) * (r[3] or 1), (lb[4] or lb.h or 1) * (r[4] or 1)
        end
      end
    end
  end
  if not share_w or share_w <= 0 or share_h <= 0 then return display_fallback end
  local cols, rows = size.columns / share_w, size.rows / share_h
  local w = math.min(0.8, math.max(0.1, (#text + 5) / cols))
  local h = math.min(0.2, math.max(0.04, 2.5 / rows))
  return { (1 - w) / 2, display_y, w, h }
end
local display_seconds = "2"

local function window_identity(session_id)
  local list, err = rex.call("session.list")
  if list == nil then error(err, 0) end
  local label = ""
  for _, s in ipairs(list.sessions or {}) do
    if s.session_id == session_id then label = s.label or "" end
  end
  local v, verr = rex.session.view { session_id = session_id }
  if v == nil then error(verr, 0) end
  for i, w in ipairs(v.windows or {}) do
    if w.window_id == v.active_window_id then
      -- tmux's pane index and Z flag: which pane this is of how many, and
      -- whether a pane is zoomed (a full-window floating layer) over the rest.
      local panes, at, zoomed = {}, nil, false
      for _, layer in ipairs(w.layers or {}) do
        local b = layer.bounds or {}
        local full = layer.kind ~= "tiled" and layer.state ~= "minimized"
          and (b[1] or b.x) == 0 and (b[2] or b.y) == 0 and (b[3] or b.w) == 1 and (b[4] or b.h) == 1
        if full then zoomed = true end
        for _, blk in ipairs(layer.blocks or {}) do
          if blk.label ~= "display-message" and blk.label ~= "Session window picker" then
            panes[#panes + 1] = blk.block_id
            if blk.block_id == w.focused_block_id then at = #panes end
          end
        end
      end
      local text = string.format("%s:%d %s", label, i, w.label or "")
      if #panes > 1 then text = text .. string.format("  pane %s of %d", at and tostring(at) or "?", #panes) end
      if zoomed then text = text .. "  Z" end
      return text, w.window_id
    end
  end
  return label, v.active_window_id
end

rex.action {
  name = "tmux_display_window",
  title = "Display Current Window",
  description = "tmux display-message: flash session:index label in a small floating pane.",
  category = "Session",
  keywords = "display message which window where am i flash",
  run = function(ctx, args)
    assert(ctx.session_id, "No current session")
    local text, window_id = window_identity(ctx.session_id)
    local r, err = rex.session.new_layer {
      session_id = ctx.session_id,
      window_id = window_id,
      bounds = bounds_for(ctx.session_id, ctx.block_id, text),
      focus = false,
      layout = {
        block = {
          flavor = "com.superlogical.terminal.shell",
          label = "display-message",
          options = {
            -- \033[?25l hides the pane's cursor before the text is drawn.
            -- ?25l hides the cursor, ?7l turns off autowrap so a tight box never scrolls.
            command = { "/bin/sh", "-c", 'printf "\\033[?25l\\033[?7l\\033[1m %s\\033[0m" "$1"; sleep "$2"', "sh", text, display_seconds },
            shell = "none",
            login = false,
            cwd = os.getenv("HOME"),
          },
        },
      },
    }
    if r == nil then error(err, 0) end
    return { text = text, layer_id = r.layer_id }
  end,
}

rex.bind("alt+n", "tmux_display_window")
