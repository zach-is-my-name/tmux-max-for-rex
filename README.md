# tmux-max for Rex

A [Rex](https://www.superlogical.com/rex) config for people coming from tmux (and Ghostty). Keep the best of Rex, including two things tmux cannot match, native speed and real scrollback; bring your muscle memory, your window and pane abstractions, and your minimalist navigation with you.

**Status: daily driver, not finished.** It runs the author's day on Rex for Mac preview.37 with server preview.25 (late November 2026). Some of it works around app behaviour that may change, so expect to tune it on your machine. With Rex's MCP server and the `rex` skill installed, your LLM can read this config and Rex's own docs and adjust it for you.

## What you keep from Rex

Two of these are outright upgrades over tmux, not just parity.

- **Native speed.** Rex draws its panes itself; there is no tmux screen being redrawn inside another terminal. Splits, resizes, zooms and scrolling feel immediate.
- **Real scrollback.** You scroll the live terminal in place (Alt-U/D, Alt-Y/E, Ctrl-U/D/Y/E) and search it in copy mode; nothing is capped by a copy buffer or a history-limit, and no mode has to be entered to look back.
- Sessions live on the Rex server. They survive app restarts and are reachable from Rex's other clients.
- Native floating panes. The zoom and the popup picker are built on them.
- Rex's vi copy mode (prefix Esc or Alt-Esc), prompt jumps, line and half-page scrolling.
- The sidebar (prefix Ctrl-X), the command palette (prefix `:`), undo close, agent awareness in tabs.
- Lua config with live reload (prefix `r`), and the `rex` CLI and API, which the picker's callback uses.

## What you bring from tmux

- The Ctrl-A prefix table: `c` `x` `&` `|` `_` `h/j/k/l` `H/J/K/L` `n/b` `z` `o` `Tab` `Up/Down` `PageUp` `Esc` `p` `:` `r`.
- Windows named at birth (prefix `c` asks first), and kill-pane that closes a lone pane's window.
- Zoom without Rex's restore capsule: a full-tab floating pane (Alt-Z), and next-pane-and-zoom (Alt-Q) with a stable pane order.
- Last window (Alt-Shift-L, prefix Tab), last session (Alt-L), next and previous session.
- A sessionx-style fzf picker over every window of every session (Alt-M), and the same list in the palette (Alt-W).
- display-message (Alt-N): `session:index name  pane 2 of 3  Z` flashes for two seconds in a tiny floating pane.
- Pop a pane out to its own window and put it back (prefix Up, prefix Down).
- Ghostty's extras: Shift-Enter newline for Claude Code, Shift-arrows focus-with-zoom, Alt-U/D/Y/E and Ctrl-U/D/Y/E scrolling that still reaches full-screen programs, Cmd-V paste.
- Claude Code clipboard keys: Alt-P pastes the clipboard unwrapped, Alt-C copies the last reply from the transcript (the two scripts in `bin/`).

## Requirements

- Rex for Mac preview.37 or newer. Remote Control on (Settings > General) for the Alt-M popup's callback.
- `fzf` and a current `bash` from Homebrew. The paths are the first thing in `modules/picker.lua`.
- For the clipboard keys: `python3` and `jq`.

## Install

```
git clone https://github.com/zach-is-my-name/tmux-max-for-rex.git ~/tmux-max-for-rex
cd ~/tmux-max-for-rex && ./install.sh
```

The installer backs up an existing `~/.config/rex`, copies `init.lua` and `modules/`, puts `bin/unwrap` and `bin/cclast` in `~/bin` if they are not there, then runs `rex config check` and `rex config reload`. Afterwards, run **Rex Groove** once from the command palette for the Ghostty look (block cursor, no blink, Option sends Alt, hidden tab bar and pane headers). Everything it sets is an ordinary Rex setting you can change back.

## Modifiers

Rex names keys logically: `ctrl`, `alt`, `cmd`, `shift`. `alt` is Option with Rex's "Option sends Alt" on. The author remaps physical Command to `alt`, Option to `ctrl` and left Control to `cmd` for terminal apps with Karabiner, so the prefix lands on physical Option-A and the Alt chords on Command. Without that remap the same bindings are plain Ctrl-A and Option-letter; nothing in the config depends on the remap.

## Bindings

"Prefix" means Ctrl-A, release, then the key.

| Keys | Rex behavior | Module |
| --- | --- | --- |
| Prefix `\|` / `_` | Split right / down; a zoomed tab unzooms first, as tmux does, so the new pane is a tiled pane and not a split inside the zoom | prefix, zoom |
| Prefix `h/j/k/l` | Focus left / down / up / right | prefix |
| Prefix `H/J/K/L` | Resize toward that side, 5% of the split | prefix |
| Prefix `c` | New tab in the current session | prefix |
| Prefix `x` | Close the pane the keys come from; a tab's last pane closes the tab, as tmux's kill-pane kills the window (the app's Close Pane does nothing for a lone pane, and the chord's `x` then reaches the program) | prefix, zoom |
| Prefix `n` / `b` | Next / previous tab | prefix |
| Prefix `z`, Alt-Z | Toggle zoom as a full-tab floating pane (Rex's own zoom always draws a restore capsule); unzoom restores the exact split | zoom |
| Prefix `o`, Alt-Q | Next pane, zoomed: the panes swap places inside the zoom layer, then the app focuses its next pane with its own `pane.focus_next` | zoom |
| Prefix Shift-Left / Shift-Right | Move tab backward / forward | prefix |
| Prefix Ctrl-X | Toggle the sidebar (tmux: toggle status bar) | prefix |
| Prefix `r` | Reload config | prefix |
| Prefix Ctrl-A, Prefix Alt-A | Send a real Ctrl-A | prefix |
| Alt-I / Alt-O, Alt-[ / Alt-] | Previous / next tab | prefix |
| Alt-1 … Alt-7 | Tab by position | prefix |
| Alt-N | Flash "session:index label" in a small floating pane, tmux's display-message | display |
| Alt-Shift-L, Prefix Tab | Last window | navigation |
| Alt-L | Last session | navigation |
| Alt-9, Alt-) | Previous session; Alt-( next session (remembered for Alt-L) | navigation |
| Prefix Up | Pop the pane out to its own tab | navigation |
| Prefix Down | Put the popped pane back beside its old neighbour | navigation |
| Alt-M | Session:window picker as an fzf floating pane, like sessionx's popup (needs Remote Control on, Settings > General; `modules/window_picker.sh`). The popup calls back with its `REX_BLOCK` only: Rex does not set `REX_SESSION` in popups on preview.37, and a block id is enough to find the session | picker |
| Alt-W | Session:window picker in the command palette (`rex.ui.pick`) | picker |
| Alt-P | Paste the clipboard unwrapped (`~/bin/unwrap` rejoins Claude Code's pane-width line breaks); same key in tmux | clipboard |
| Alt-C | Copy Claude Code's last reply exactly, from the transcript (`~/bin/cclast`); same key in tmux | clipboard |
| Prefix Esc, Alt-Esc | Enter copy mode (vi keys: h/j/k/l, w/b, v/V/Ctrl-V, y, /, n/N, o, q) | copy_mode |
| Prefix `p` | Paste | copy_mode |
| Alt-J / Alt-K | Previous / next shell prompt | copy_mode |
| Prefix PageUp | Copy mode, one page up | copy_mode |
| Alt-U / Alt-D | Scroll half a page up / down (`client.scroll.pages`, preview.37); in copy mode the cursor moves with the view | copy_mode |
| Alt-Y / Alt-E | Scroll one line up / down (`client.scroll.lines`, preview.37); in copy mode the cursor moves with the view | copy_mode |
| Ctrl-U / Ctrl-D, Ctrl-Y / Ctrl-E | Half page and single-line scrolling everywhere: copy-mode moves inside copy mode, live-view scroll outside it; a pane on the alternate screen (Neovim, less) gets the key itself | copy_mode |
| Shift-Enter | Sends ESC CR, Claude Code's newline (Ghostty `text:\x1b\r`) | ghostty |
| Shift-Arrows | Focus the neighbouring split and carry the zoom (Ghostty chains) | ghostty |
| Cmd-V, Shift-Cmd-V | Paste (Karabiner turns physical Ctrl+Shift+V into Shift-Cmd-V, which Rex had no binding for) | ghostty |

## How it works, and what to know

- **Focus belongs to the app.** A focus change the server makes inside a key-bound action is pulled back by the app a moment later whenever the action also opened or closed a floating layer. So the zoom module never moves focus itself: Alt-Z acts on the pane the keys come from, and Alt-Q rearranges panes with `session.swap_blocks` (the zoom layer keeps its identity and only changes occupant), then queues the app's own `pane.focus_next` as many times as the pressed pane's slot needs.
- **Alt-Q keeps the pane order it saw when the zoom began**, like tmux's pane indexes; panes closed since are dropped, panes split since appended. A split made inside the zoom by any other route is undone by the next Alt-Q or Alt-Z. Prefix `|` and `_` unzoom before they split, as tmux does.
- **Prefix `x`** calls the app's Close Pane when the tab has other panes and Close Tab when the pane is alone; Close Pane does nothing for a lone pane and the key would otherwise reach your shell.
- **The popup picker** runs `modules/window_picker.sh` in a floating pane and calls back through `rex -C <app> do tmux_goto_picked`. Rex does not set `REX_SESSION` in popups, so the callback passes the block id only.
- **Last window** records the switches this config makes (keys and pickers). Mouse and sidebar switches are not recorded; with nothing remembered it falls back to Rex's own `client.navigate.back`.
- State files: `~/.local/state/rex/navigation.json` (last window and session) and `~/.local/state/rex/zoom.json` (the zoom's origin pane, current pane, anchor and ratio). Both survive `rex config reload`.
- Rex's own zoom still exists (`pane.zoom`); it always draws a restore capsule, which is why the zoom here is a floating pane.

## tmux side

The same Alt-P and Alt-C keys for tmux, if you still run it elsewhere, are in `tmux/clipboard.conf`.

## License

MIT.
