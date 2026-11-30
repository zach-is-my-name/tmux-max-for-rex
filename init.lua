-- tmux-max for Rex: tmux and Ghostty habits on Rex's own abstractions.
--
-- Key names are Rex's logical names (ctrl, alt, cmd, shift). "alt" is the
-- Option key with Rex's "Option sends Alt" on (Rex Groove sets it). The
-- author remaps physical Command -> alt, Option -> ctrl and left Control ->
-- cmd for terminal apps with Karabiner, so the prefix "ctrl+a" sits on
-- physical Option-A and every "alt+" chord on Command; without that remap the
-- same bindings are Ctrl-A and Option-letter.
--
-- Reload with `rex config reload`, or prefix then r. Check with
-- `rex config check` and `rex keymap`. The bindings are tabled in README.md.

require("modules.prefix")      -- Ctrl-A prefix table: splits, focus, resize, tabs
require("modules.navigation")  -- last window / last session, pane pop-out and return
require("modules.zoom")        -- floating zoom: no restore capsule (Alt-Z, Alt-Q)
require("modules.clipboard")   -- Alt-P paste unwrapped, Alt-C copy Claude's last reply
require("modules.display")     -- Alt-N: flash the current window like tmux display-message
require("modules.picker")      -- sessionx-style session:window picker
require("modules.copy_mode")   -- copy mode, prompt jumps, paste, scrolling
require("modules.ghostty")     -- Shift+Enter, Shift+Arrow focus-with-zoom, look settings
