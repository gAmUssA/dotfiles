#!/usr/bin/env bash
# Checks that rex/scripts/ask-picker.zsh turns a menu line into the right chat command.
set -euo pipefail

fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
script="$repo/rex/scripts/ask-picker.zsh"

[[ -x $script ]] || fail "$script is not executable — chmod +x it"

# zsh -f skips rc files: dry runs never call `ask` or `ollama`.
pick() { ASK_PICKER_DRY_RUN=1 ASK_PICKER_CHOICE="$1" zsh -f "$script"; }

out=$(pick $'ask qwen4\tQwen4-35B-A3B, oMLX (quickest)')
[[ $out == 'ask qwen4' ]] || fail "ask entry ran '$out', want 'ask qwen4'"
printf 'PASS: ask entries run ask with the model name\n'

out=$(pick $'ollama qwen3-coder:30b\tqwen3-coder:30b (3/3, fastest 74 tok/s)')
[[ $out == 'ollama qwen3-coder:30b' ]] || fail "ollama entry ran '$out'"
printf 'PASS: ollama entries keep the tag after the colon\n'

if pick $'rm -rf\tnot a model' 2>/dev/null; then
  fail 'an unknown entry was accepted'
else
  rc=$?
  [[ $rc == 2 ]] || fail "unknown entry exited $rc, want 2"
fi
printf 'PASS: unknown entries are refused with exit 2\n'
