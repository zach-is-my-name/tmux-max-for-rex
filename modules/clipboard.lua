-- Clipboard helpers for Claude Code output. A screen copy of a reply carries
-- the pane-width line breaks Claude Code's renderer emits; ~/bin/unwrap
-- rejoins them, and ~/bin/cclast reads the reply itself from the session
-- transcript. The same keys do the same in tmux (~/.tmux.conf).

local function sh(command)
  local p, err = rex.exec({ "/bin/bash", "-c", command }, { timeout = 10 })
  if p == nil then error(err, 0) end
  if not p.ok then error(tostring(p.stderr ~= "" and p.stderr or "command failed"), 0) end
  return p
end

rex.action {
  name = "paste_unwrapped",
  title = "Paste Clipboard Unwrapped",
  description = "pbpaste | unwrap | pbcopy, then paste: rejoins lines a screen copy broke at the pane width.",
  category = "Edit",
  keywords = "paste unwrap clipboard claude wrap rejoin",
  run = function(ctx, args)
    -- The server has no locale; without UTF-8, pbpaste and pbcopy turn every
    -- non-ASCII character into "?".
    sh("export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; /usr/bin/pbpaste | \"$HOME/bin/unwrap\" | /usr/bin/pbcopy")
    rex.client.queue("pane.paste")
  end,
}

rex.action {
  name = "copy_claude_reply",
  title = "Copy Claude's Last Reply",
  description = "The last reply in the newest Claude Code transcript, exactly as written, to the clipboard.",
  category = "Edit",
  keywords = "copy claude reply transcript clipboard",
  run = function(ctx, args)
    sh("export LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 PATH=/opt/homebrew/bin:/usr/local/bin:$PATH; \"$HOME/bin/cclast\" -a | /usr/bin/pbcopy")
    return { copied = true }
  end,
}

rex.bind("alt+p", "paste_unwrapped")
rex.bind("alt+c", "copy_claude_reply")
