#!/usr/bin/env bash
# Run real shell startup until the (stubbed) plugin manager takes over.
set -euo pipefail

main() (
  local repo sandbox zsh_bin
  repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
  sandbox=$(mktemp -d "${TMPDIR:-/tmp}/rex-start.XXXXXX")
  trap 'rm -rf -- "$sandbox"' EXIT
  zsh_bin=$(command -v zsh)
  mkdir -p "$sandbox/.local/share/zinit/zinit.git" "$sandbox/.cache"
  cat >"$sandbox/.local/share/zinit/zinit.git/zinit.zsh" <<'ZSH'
print -r -- "${instant:-skipped}"
exit 0
ZSH
  printf '%s\n' 'instant=loaded' >"$sandbox/.cache/p10k-instant-prompt-$(id -un).zsh"

  check_prompt() {
    local result want=$1
    shift
    result=$(env -i HOME="$sandbox" PATH=/usr/bin:/bin "$@" "$zsh_bin" -df "$repo/.zshrc")
    if [[ $result != "$want" ]]; then
      printf 'FAIL: instant prompt expected %s, got %s\n' "$want" "$result" >&2
      exit 1
    fi
  }

  mkdir -p "$sandbox/.local/state/rex-agent-restore/panes"
  touch "$sandbox/.local/state/rex-agent-restore/panes/saved.json"
  check_prompt loaded
  check_prompt loaded REX_BLOCK=block:fresh
  check_prompt skipped REX_BLOCK=block:saved
  mkdir -p "$sandbox/custom state/rex-agent-restore/panes"
  touch "$sandbox/custom state/rex-agent-restore/panes/other.json"
  check_prompt loaded REX_BLOCK=block:saved XDG_STATE_HOME="$sandbox/custom state"
  check_prompt skipped REX_BLOCK=block:other XDG_STATE_HOME="$sandbox/custom state"
  check_prompt skipped REX_BLOCK=block:other REX_AGENT_RESTORE_STATE_DIR="$sandbox/custom state/rex-agent-restore"
  check_prompt loaded REX_BLOCK=block:saved REX_AGENT_RESTORE_STATE_DIR="$sandbox/custom state/rex-agent-restore"
  echo "PASS: instant prompt stays out of pending Rex restores only"
)

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi
