#!/usr/bin/env bash
# tmux-max for Rex: copy the config into ~/.config/rex, with a backup.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cfg=${XDG_CONFIG_HOME:-$HOME/.config}/rex
if [[ -e $cfg/init.lua || -d $cfg/modules ]]; then
  backup="$cfg.bak-$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$backup"
  [[ -e $cfg/init.lua ]] && cp "$cfg/init.lua" "$backup/"
  [[ -d $cfg/modules ]] && cp -R "$cfg/modules" "$backup/"
  echo "Backed up the existing config to $backup"
fi
mkdir -p "$cfg/modules" "$HOME/bin"
cp "$here/init.lua" "$cfg/"
cp "$here"/modules/* "$cfg/modules/"
for tool in unwrap cclast; do
  if [[ -e $HOME/bin/$tool ]]; then echo "Keeping your existing ~/bin/$tool"; else cp "$here/bin/$tool" "$HOME/bin/"; fi
done
for dep in fzf bash; do
  command -v "$dep" >/dev/null || echo "Missing $dep (Homebrew): the Alt-M picker needs it; see the paths at the top of modules/picker.lua"
done
if command -v rex >/dev/null; then
  rex config check
  rex config reload
else
  echo "rex is not on PATH; open Rex and run 'rex config reload' from a Rex pane"
fi
echo "Installed. Turn on Remote Control in Rex's Settings > General for Alt-M, and run 'Rex Groove' from the palette once for the Ghostty look."
