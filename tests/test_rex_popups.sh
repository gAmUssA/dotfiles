#!/usr/bin/env bash
set -euo pipefail

test_links() (
  # shellcheck source=rex/scripts/pick-url.sh
  source rex/scripts/pick-url.sh
  local source_kind=tiled focused=src needle='https://example.org/pull/42?a=1&b=2' selected
  export REX_BLOCK=picker
  export FZF_DEFAULT_OPTS="--filter=example.org"
  rex() {
    case "$*" in
      'session inspect --json')
        printf '{"active_window_id":"w","windows":[{"window_id":"w","focused_block_id":"%s","layers":[{"kind":"%s","blocks":[{"block_id":"src"}]}]}]}\n' "$focused" "$source_kind" ;;
      'block call -b src size') echo '{"rows":12}' ;;
      'capture -b src --unwrap')
        printf 'old https://old.example.org\n'
        printf 'line %.0s\n' {1..2013}
        printf 'printf "%s\\n"\n(%s).\n' "$needle" "$needle" ;;
      'focus picker') ;;
      'open -- '*) [[ $# == 3 ]] && printf '%s\n' "$3" ;;
      *) printf 'Unexpected rex arguments %s\n' "$*" >&2; return 2 ;;
    esac
  }
  sesh() {
    [[ $source_kind == tiled && "$*" == 'url --list' ]] || return 2
    printf '%s\n' "$needle"
  }

  selected=$(main src)
  [[ $selected == "$needle" ]] || { echo "Wrong tiled link: $selected" >&2; exit 1; }
  source_kind=floating
  selected=$(main src)
  [[ $selected == "$needle" ]] || { echo "Wrong floating link: $selected" >&2; exit 1; }
  FZF_DEFAULT_OPTS="--filter=no-match"
  selected=$(main src)
  [[ -z $selected ]] || { echo "Opened a link on cancellation" >&2; exit 1; }
  focused=elsewhere
  FZF_DEFAULT_OPTS="--filter=example.org"
  selected=$(main src)
  [[ -z $selected ]] || { echo "Showed links after changing focus" >&2; exit 1; }
  echo "PASS: Rex URL selection, client opening, scrollback limit, deduplication, focus and cancellation"
)

test_popups() {
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
  lua tests/test_rex_popups.lua
  test_links
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  test_popups
fi
