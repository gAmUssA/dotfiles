#!/usr/bin/env bash
# Run linkall.sh against a throwaway HOME and check the Hammerspoon cutover:
# Hammerspoon 2's files are linked into ~/.config/Hammerspoon2, retired
# Hammerspoon 1 links are removed, and a retired path that is a regular file
# (it may hold local edits) is reported and left alone.
#
# Same sandbox as test_linkall_rex.sh: the fake HOME holds its own copy of
# linkall.sh, git and launchctl are stubbed, and PATH holds only the stubs and
# the system directories.
set -euo pipefail

main() (
  local repo sandbox fake_home dotfiles m
  repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
  sandbox=$(mktemp -d "${TMPDIR:-/tmp}/linkall-hs-test.XXXXXX")
  sandbox=$(cd -- "$sandbox" && pwd -P)
  trap 'rm -rf -- "$sandbox"' EXIT

  mkdir -p "$sandbox/bin"
  for stub in git launchctl; do
    printf '#!/bin/sh\nexit 0\n' >"$sandbox/bin/$stub"
    chmod +x "$sandbox/bin/$stub"
  done

  fail() {
    printf 'FAIL: %s\n' "$*" >&2
    printf -- '--- linkall.sh stderr\n' >&2
    cat "$sandbox/stderr" >&2
    exit 1
  }

  fake_home="$sandbox/home"
  dotfiles="$fake_home/projects/dotfiles"
  mkdir -p "$dotfiles/rex" "$fake_home/.ssh" "$fake_home/.hammerspoon" "$sandbox/old"
  cp "$repo/linkall.sh" "$dotfiles/linkall.sh"

  # agents.lua: an old link (must go). init.lua: a regular file with local
  # edits (must stay, and be reported). Spoons/: not ours (must stay).
  printf 'old\n' >"$sandbox/old/agents.lua"
  ln -s "$sandbox/old/agents.lua" "$fake_home/.hammerspoon/agents.lua"
  printf -- '-- local edit\n' >"$fake_home/.hammerspoon/init.lua"
  mkdir -p "$fake_home/.hammerspoon/Spoons"

  # Links older runs made for retired AeroSpace and SketchyBar (must go).
  mkdir -p "$fake_home/.config/aerospace" "$fake_home/.config/Hammerspoon2"
  ln -s "$dotfiles/aerospace/aerospace.toml" "$fake_home/.config/aerospace/aerospace.toml"
  ln -s "$dotfiles/sketchybar" "$fake_home/.config/sketchybar"
  ln -s "$dotfiles/hammerspoon/keynote_aerospace.js" "$fake_home/.config/Hammerspoon2/keynote_aerospace.js"

  HOME="$fake_home" PATH="$sandbox/bin:/usr/bin:/bin" \
    sh "$dotfiles/linkall.sh" >/dev/null 2>"$sandbox/stderr" \
    || fail "linkall.sh returned nonzero (exit $?)"

  [[ ! -e "$fake_home/.hammerspoon/agents.lua" && ! -L "$fake_home/.hammerspoon/agents.lua" ]] \
    || fail "a retired link was left in place"
  [[ -f "$sandbox/old/agents.lua" ]] || fail "removing the link touched its target"
  [[ -f "$fake_home/.hammerspoon/init.lua" && ! -L "$fake_home/.hammerspoon/init.lua" ]] \
    || fail "a retired regular file was deleted"
  [[ "$(cat "$fake_home/.hammerspoon/init.lua")" == '-- local edit' ]] \
    || fail "a retired regular file was changed"
  [[ -d "$fake_home/.hammerspoon/Spoons" ]] || fail "Spoons/ was removed"

  local rc=0
  grep -qF 'skip: ~/.hammerspoon/init.lua is a regular file' "$sandbox/stderr" || rc=$?
  case "$rc" in
    0) ;;
    1) fail "the kept regular file was not reported" ;;
    *) fail "grep exited $rc reading linkall.sh's stderr" ;;
  esac

  for m in init proc agents; do
    [[ "$(readlink "$fake_home/.config/Hammerspoon2/$m.js")" == "$fake_home/projects/dotfiles/hammerspoon/$m.js" ]] \
      || fail ".config/Hammerspoon2/$m.js in the fake HOME is not linked into the repo"
  done

  for m in .config/aerospace/aerospace.toml .config/sketchybar .config/Hammerspoon2/keynote_aerospace.js; do
    [[ ! -e "$fake_home/$m" && ! -L "$fake_home/$m" ]] || fail "the retired link ~/$m was left in place"
  done

  echo "ok: linkall.sh links Hammerspoon 2 and retires Hammerspoon 1, AeroSpace and SketchyBar links safely (4 cases)"
)

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
