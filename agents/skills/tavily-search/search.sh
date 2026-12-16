#!/usr/bin/env bash
# Keep the skill entry point usable from Bash, Zsh and agent sessions.
set -euo pipefail
exec "$HOME/.local/bin/secrets" run tavily "$@"
