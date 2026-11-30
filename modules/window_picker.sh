#!/usr/bin/env bash
# The fzf side of tmux_pick_window_popup (modules/picker.lua): a tmux-sessionx
# style popup. Rex runs this in a floating pane as
#   window_picker.sh pick REX FZF CLIENT SERVER SESSION_LABEL ROW...
# where each ROW is "session_id|window_id<TAB>display text". On Enter it calls
# back into Rex with `rex -C CLIENT do tmux_goto_picked id=...`. That is a
# client action, so the app's Remote Control (Settings > General) must be on.
# Adapted from pperanich's rex-project-picker launcher.
set -euo pipefail

scratch=$(mktemp -d "${TMPDIR:-/tmp}/rex-window-picker.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT

pick() {
  local rex_cli=$1 fzf_cli=$2 client=$3 server=$4 label=$5 selected status
  shift 5
  (($#)) || {
    echo 'No windows to pick from.' >&2
    return 1
  }
  # The server may launch this with a minimal PATH.
  export PATH="${rex_cli%/*}:${fzf_cli%/*}:$PATH"
  # Plain fzf: type to filter, arrows to move, Enter to jump, Esc to close.
  if printf '%s\0' "$@" | FZF_DEFAULT_OPTS='' FZF_DEFAULT_OPTS_FILE='' "$fzf_cli" \
    --read0 --print0 --sync --no-multi --ansi \
    --delimiter=$'\t' --with-nth=2.. \
    --layout=reverse --border=rounded --border-label=" Current session: \"$label\" " \
    --prompt='> ' --pointer='' --marker='' --color=gutter:-1 >|"$scratch/selected"; then
    IFS= read -r -d '' selected <"$scratch/selected" || return
  else
    status=$?
    # 1: nothing matched; 130: Esc or Ctrl-C. Both just close the popup.
    case $status in 1 | 130) return 0 ;; *) return "$status" ;; esac
  fi
  local id=${selected%%$'\t'*}
  local rex_args=(--autostart=false --color=never -C "$client")
  [[ -z $server ]] || rex_args+=(-S "$server")
  # Rex sets REX_BLOCK in every pane. REX_SESSION is not guaranteed (absent in
  # popups on preview.37), and a block id is enough for Rex to find the session.
  if [[ -z ${REX_BLOCK:-} ]]; then
    echo 'The popup has no REX_BLOCK, so it cannot call back into Rex.' >&2
    return 3
  fi
  local target=(--block "$REX_BLOCK")
  [[ -z ${REX_SESSION:-} ]] || target=(--session "$REX_SESSION" "${target[@]}")
  "$rex_cli" "${rex_args[@]}" 'do' tmux_goto_picked "${target[@]}" "id=$id"
}

case ${1:-} in
pick)
  shift
  if pick "$@"; then exit 0; else status=$?; fi
  printf '\nWindow picker failed (%s). Press Enter to close.\n' "$status" >&2
  read -r _ || true
  exit "$status"
  ;;
*)
  echo "Usage: $0 pick REX FZF CLIENT SERVER SESSION_LABEL ROW..." >&2
  exit 2
  ;;
esac
