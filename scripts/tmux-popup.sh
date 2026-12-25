#!/usr/bin/env bash
# display-popup starts us in the caller's cwd. Keep the existing Claude session
# names, including the newline in the hash, so an upgrade reattaches live work.
set -euo pipefail

main() {
  local role=$1 socket=${TMUX%,*} digest session program
  socket=${socket%,*}
  case $role in
    claude | lazygit) program=$role ;;
    shell) program=zsh ;;
    *) printf 'Unknown popup %s. Use shell, claude or lazygit.\n' "$role" >&2; return 2 ;;
  esac
  digest=$(printf '%s\n' "$PWD" | md5 -q)
  session="$role-${digest:0:8}"

  # Use the caller's server even under tmux -L. Mark the inner session so
  # repeating its chord detaches this client and leaves the program running.
  exec env -u TMUX -u TMUX_PANE tmux -S "$socket" new-session -A -s "$session" \
    -c "$PWD" "$program" \; set-option -t "$session" @project-popup "$role"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
