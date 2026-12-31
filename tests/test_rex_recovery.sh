#!/usr/bin/env bash
set -euo pipefail

main() (
  cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
  lua tests/test_rex_recovery.lua
  uv run --no-project --no-python-downloads --python '>=3.11' tests/test_rex_recovery.py
)

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi
