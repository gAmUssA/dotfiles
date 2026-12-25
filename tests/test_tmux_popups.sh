#!/usr/bin/env bash
# A second, private tmux server supplies a real terminal for the popup client.
set -euo pipefail

main() (
  local repo root target driver directory binding key role before after
  repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
  root=$(mktemp -d /tmp/dotfiles-tmux.XXXXXXXX)
  target="$root/target"
  driver="$root/driver"
  directory="$root/project's path ; echo \$"
  # shellcheck disable=SC2329 # Invoked by the EXIT trap.
  cleanup() {
    local socket
    for socket in "$driver" "$target"; do
      if [[ -S $socket ]]; then tmux -S "$socket" kill-server; fi
    done
    rm -rf -- "$root"
  }
  trap cleanup EXIT

  unset TMUX TMUX_PANE REX_BLOCK REX_SERVER REX_CLIENT REX_SESSION
  export HOME="$root/home" TERM=xterm-256color SHELL=/bin/sh
  export XDG_CONFIG_HOME="$HOME/.config" PATH="$root/bin:$PATH"
  export SESH_NO_UPDATE_NOTIFIER=1
  mkdir -p "$directory" "$root/bin" "$HOME/projects" "$HOME/.tmux/plugins/tpm"
  ln -s "$repo" "$HOME/projects/dotfiles"
  # No real plugins, network, Git UI or agent sessions in this test.
  printf '%s\n' '#!/bin/sh' 'tmux bind o display-message sessionx' \
    'tmux bind U display-message update-plugins' > "$HOME/.tmux/plugins/tpm/tpm"
  chmod +x "$HOME/.tmux/plugins/tpm/tpm"
  for role in claude lazygit zsh; do
    printf '%s\n' '#!/bin/sh' 'exec /bin/sh -i' > "$root/bin/$role"
    chmod +x "$root/bin/$role"
  done
  tmux -S "$target" -f /dev/null new-session -d -s base -c "$directory" /bin/sh -i
  tmux -S "$target" source-file "$repo/.tmux.conf"
  tmux -S "$target" set status off
  binding=$(tmux -S "$target" list-keys -T prefix o)
  [[ $binding == *'sesh picker --icons --preview'* ]]
  binding=$(tmux -S "$target" list-keys -T prefix s)
  [[ $binding == *choose-tree* ]]
  binding=$(tmux -S "$target" list-keys -T prefix u)
  [[ $binding == *'sesh url'* ]]
  binding=$(tmux -S "$target" list-keys -T prefix U)
  [[ $binding == *update-plugins* ]]
  echo 'PASS: Sesh wins after TPM, native s and plugin update U survive'

  tmux -S "$driver" -f /dev/null new-session -d -s control -x 120 -y 40 \
    env -u TMUX -u TMUX_PANE tmux -S "$target" attach-session -t base

  wait_for_client() {
    local kind=$1 attached=$2 actual i
    for ((i = 0; i < 100; ++i)); do
      actual=$(tmux -S "$target" list-sessions -F '#{@project-popup} #{session_attached}' \
        -f "#{==:#{@project-popup},$kind}")
      if [[ $actual == "$kind $attached" ]]; then return; fi
      sleep 0.03
    done
    printf 'Expected popup "%s %s", got "%s"\n' "$kind" "$attached" "$actual" >&2
    tmux -S "$driver" capture-pane -p >&2
    exit 1
  }

  wait_for_client "" 1
  for role in shell claude lazygit; do
    case $role in
      shell) key=Enter ;;
      claude) key=y ;;
      lazygit) key=g ;;
    esac
    tmux -S "$driver" send-keys C-Space "$key"
    wait_for_client "$role" 1
    before=$(tmux -S "$target" list-panes -a -f "#{==:#{@project-popup},$role}" \
      -F '#{pane_id} #{pane_pid} #{pane_current_path}')
    [[ $before == *"/project's path ; echo $" ]]
    tmux -S "$driver" send-keys C-Space "$key"
    wait_for_client "$role" 0
    tmux -S "$driver" send-keys C-Space "$key"
    wait_for_client "$role" 1
    after=$(tmux -S "$target" list-panes -a -f "#{==:#{@project-popup},$role}" \
      -F '#{pane_id} #{pane_pid} #{pane_current_path}')
    [[ $before == "$after" ]]
    tmux -S "$driver" send-keys C-Space "$key"
    wait_for_client "$role" 0
    echo "PASS: $role preserves its pane, process and literal working directory"
  done
)

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main
fi
