-- Copy mode, prompt jumps, paste, and scrolling. Inside copy mode Rex
-- already uses vi keys: h/j/k/l, w/b, v/V/Ctrl-V, y, /, n/N, o, q.

rex.bind("ctrl+a>escape", "pane.copy_mode.enter")
rex.bind("alt+escape", "pane.copy_mode.enter")
rex.bind("ctrl+a>p", "pane.paste")

-- Alt-J / Alt-K: previous / next shell prompt.
rex.bind("alt+j", "client.prompt.previous")
rex.bind("alt+k", "client.prompt.next")

-- Enter copy mode already moved, like tmux's copy-mode -u.
local function copy_and_move(name, title, to)
  rex.action {
    name = name,
    title = title,
    category = "Pane",
    repeats = true,
    run = function(ctx, args)
      rex.client.queue("pane.copy_mode.enter")
      rex.client.queue("pane.copy_mode.move", { to = to })
    end,
  }
end
copy_and_move("tmux_copy_page_up", "Copy Mode: Page Up", "page_up")

rex.bind("ctrl+a>pageup", "tmux_copy_page_up")

-- Ghostty's Option+U/D and Option+Y/E (physical Command here): half pages and
-- single lines through the live scrollback, never entering copy mode. Since
-- preview.37 the same actions move the cursor along with the view inside copy
-- mode, so one binding per key covers both.
rex.bind("alt+u", "client.scroll.pages", { count = -0.5 })
rex.bind("alt+d", "client.scroll.pages", { count = 0.5 })
rex.bind("alt+y", "client.scroll.lines", { count = -1 })
rex.bind("alt+e", "client.scroll.lines", { count = 1 })

-- The vim keys outside copy mode too: Ctrl-U/D half pages, Ctrl-Y/E lines, on
-- the live view. One guard: a pane showing a full-screen program (Neovim, less,
-- htop: anything on the alternate screen) gets the key itself, so Neovim's own
-- Ctrl-U keeps working. At a shell prompt and in Claude Code's input these keys
-- scroll instead of editing the line; Ctrl-D no longer exits a shell (type exit).
local function on_alternate_screen(session_id, block_id)
  local r = rex.block.call("com.superlogical.terminal", "modes", { session_id = session_id, block_id = block_id })
  if type(r) ~= "table" then return false end
  if r.screen == "alternate" then return true end
  for _, m in ipairs(r.modes or {}) do
    if (m.name == "alt_screen" or m.name == "alt_screen_legacy" or m.number == 1049) and (m.set == true or m.on == true) then
      return true
    end
  end
  return false
end
local function scroll_or_forward(name, title, key, action, args)
  rex.action {
    name = name,
    title = title,
    description = "Scroll the live view, or pass " .. key .. " to a full-screen program.",
    category = "Pane",
    repeats = true,
    run = function(ctx)
      if ctx.session_id and ctx.block_id and on_alternate_screen(ctx.session_id, ctx.block_id) then
        rex.client.queue("pane.send_key", { key = key })
      else
        rex.client.queue(action, args)
      end
    end,
  }
  rex.bind(key, name)
end
scroll_or_forward("tmux_scroll_half_up", "Scroll Half Page Up (or Ctrl-U to the program)", "ctrl+u", "client.scroll.pages", { count = -0.5 })
scroll_or_forward("tmux_scroll_half_down", "Scroll Half Page Down (or Ctrl-D to the program)", "ctrl+d", "client.scroll.pages", { count = 0.5 })
scroll_or_forward("tmux_scroll_line_up", "Scroll Line Up (or Ctrl-Y to the program)", "ctrl+y", "client.scroll.lines", { count = -1 })
scroll_or_forward("tmux_scroll_line_down", "Scroll Line Down (or Ctrl-E to the program)", "ctrl+e", "client.scroll.lines", { count = 1 })

-- Inside copy mode, the vim and tmux keys: Ctrl-U/D half pages, Ctrl-Y/E single
-- lines. Only there: outside copy mode these four belong to the program
-- (clear line, EOF, end of line, yank), as they do in tmux.
rex.bind("copy/ctrl+u", "pane.copy_mode.move", { to = "half_page_up" })
rex.bind("copy/ctrl+d", "pane.copy_mode.move", { to = "half_page_down" })
rex.bind("copy/ctrl+y", "client.scroll.lines", { count = -1 })
rex.bind("copy/ctrl+e", "client.scroll.lines", { count = 1 })
