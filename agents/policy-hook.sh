#!/usr/bin/env bash
# Native Claude Code and Codex handlers. Never resolve executables from the project.
set -eu
root="$HOME/projects/coding-policy/hooks"
case "${1:-}" in
  start)
    script=session-start.sh
    # Earlier releases also ran retired package-manager checks on startup.
    if [[ -f "$root/check-tessl-latest.sh" ]]; then
      export SESSION_START_HOOKS="check-git-sync.sh beans-prime.sh rex-team-status.sh"
    fi
    ;;
  handoff) script=stop-handoff-hygiene.sh ;;
  rex) script=rex-team-stop.sh ;;
  *) echo "usage: policy-hook.sh start|handoff|rex" >&2; exit 2 ;;
esac
if [[ ! -f "$root/$script" ]]; then
  echo "Missing $root/$script. Restore the trusted coding-policy checkout." >&2
  exit 1
fi
exec bash "$root/$script"
