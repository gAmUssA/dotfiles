#!/usr/bin/env bash
# Run in an unfocused Rex popup. The block that requested the picker is $1.
set -euo pipefail

focused_layer() {
  rex session inspect --json | jq -r --arg id "$1" '
    .active_window_id as $window | .windows[]?
    | select(.window_id == $window and .focused_block_id == $id)
    | .layers[]? | select(any(.blocks[]?; .block_id == $id)) | .kind'
}

# Sesh 2.37 always scans a tiled pane. In a floating terminal, read just
# that block instead of offering links from an unrelated pane underneath.
floating_links() {
  local rows
  rows=$(rex block call -b "$1" size | jq -er '.rows') || return 1
  rex capture -b "$1" --unwrap | tail -n "$((2000 + rows))" |
    perl -ne 'while (m{https?://[^\s<>"\\\x27\x60]+}g) {
      $url = $&; $url =~ s/[.,;:!?\]}]+$//;
      $url =~ s/\)$// if ($url =~ tr/)//) > ($url =~ tr/(//);
      print "$url\n" unless $seen{$url}++;
    }'
}

main() {
  local source=$1 kind links chosen rc
  kind=$(focused_layer "$source")
  [[ -n $kind ]] || return 0
  if [[ $kind == floating ]]; then
    links=$(floating_links "$source")
  else
    links=$(sesh url --list)
  fi

  # A large scrollback can take a moment. Don't steal focus if the user moved.
  [[ $(focused_layer "$source") == "$kind" ]] || return 0
  rex focus "$REX_BLOCK"
  if [[ -z $links ]]; then
    printf 'No URLs in this pane. Press any key to close.\n'
    read -rsn1
    return
  fi
  if chosen=$(fzf --no-sort --tac --reverse --prompt='Open URL › ' <<<"$links"); then
    # macOS "open" would launch a browser on the server. Rex also forwards localhost.
    rex open -- "$chosen"
  else
    rc=$?
    case $rc in
      1 | 130) return 0 ;;
      *) return "$rc" ;;
    esac
  fi
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
