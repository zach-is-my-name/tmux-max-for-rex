**tmux-max for Rex**: a config for tmux (and Ghostty) refugees.

Keep the best of Rex, two of which are outright upgrades over tmux: native speed (no tmux screen redrawn inside another terminal) and real scrollback (scroll the live terminal in place, no copy buffer or history-limit in the way). Plus sessions on the server, native floating panes, vi copy mode, the sidebar and the palette, agent awareness, Lua config with live reload. Bring your tmux habits with you: the Ctrl-A prefix table, windows named at birth, zoom without the restore capsule (Alt-Z / Alt-Q), last window and last session, a sessionx-style fzf picker over every session's windows (Alt-M), display-message (Alt-N), pop a pane out and back, kill-pane that knows a lone pane means the window.

Caveat: it runs my day on preview.37, but it is not finished and some of it works around app behaviour that may change. Expect to tune it on your machine. With the Rex MCP server and the rex skill installed, your LLM can read the config and Rex's docs and fix it up for you.

Repo: https://github.com/zach-is-my-name/tmux-max-for-rex
