#!/usr/bin/env bash
set -euo pipefail

main() {
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
  node tests/test_keynote_aerospace.js
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
