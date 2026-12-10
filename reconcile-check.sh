#!/usr/bin/env bash
# Read-only audit of an ALREADY configured machine against this repo.
#
# Run this before `linkall.sh` on a machine that has been in use. linkall.sh
# `rm -f`s every target before relinking, so a config that has drifted from a
# symlink into a regular file — which tmux-assistant-resurrect and Paseo have
# both done to claude/settings.json — is destroyed silently, with no backup and
# no diff. This finds those first.
#
# Writes nothing. Exits 1 if anything needs a human decision.
#
# Usage: ./reconcile-check.sh

set -uo pipefail

REPO="$HOME/projects/dotfiles"
drift=0

note()  { printf '  %s\n' "$*"; }
head2() { printf '\n== %s\n' "$*"; }

cd "$REPO" || { echo "No repo at $REPO"; exit 1; }

# ---------------------------------------------------------------- repo state
head2 "Repository"
git fetch --quiet origin 2>/dev/null || note "fetch failed (offline?) — comparisons may be stale"
branch=$(git rev-parse --abbrev-ref HEAD)
behind=$(git rev-list --count "HEAD..origin/$branch" 2>/dev/null || echo '?')
ahead=$(git rev-list --count "origin/$branch..HEAD" 2>/dev/null || echo '?')
dirty=$(git status --porcelain | wc -l | tr -d ' ')
note "branch $branch — $behind behind, $ahead ahead, $dirty uncommitted"
[ "$dirty" != "0" ] && { note "UNCOMMITTED changes here; they are this machine's, not the repo's:"; git status --short | sed 's/^/    /'; drift=1; }
[ "$ahead" != "0" ] && [ "$ahead" != "?" ] && { note "UNPUSHED commits — push before reconciling elsewhere"; drift=1; }

# ------------------------------------------------------------- symlink drift
# Expected targets come from linkall.sh itself, so the two cannot diverge.
head2 "Config links (expected vs actual)"
ghostty_dir="$HOME/Library/Application Support/com.mitchellh.ghostty"
# A variable, not a literal: bash 3.2 (the /bin/bash `env bash` finds before
# Homebrew is on PATH) keeps the backslash of `\~` in a replacement.
tilde="~"

while IFS= read -r line; do
  target=${line#*ln -s *dotfiles/}      # strip indentation and the source path
  target=${target#* }                    # leave only the destination
  target=${target//\"/}
  target=${target/\$GHOSTTY_MACOS_DIR/$ghostty_dir}
  target=${target/#\~/$HOME}
  [ -z "$target" ] && continue

  if [ -L "$target" ]; then
    dest=$(readlink "$target")
    case "$dest" in
      "$REPO"/*|"$HOME/projects/dotfiles/"*) : ;;
      *) note "WRONG TARGET  ${target/#$HOME/$tilde}  ->  $dest"; drift=1 ;;
    esac
  elif [ -d "$target" ]; then
    # Directory targets (rex, karabiner, sketchybar) are linked whole; a real
    # directory there is the live config, and linkall.sh skips, moves or
    # deletes it depending on the app.
    note "REAL DIRECTORY  ${target/#$HOME/$tilde}  <- union it into the repo, then move it aside"
    drift=1
  elif [ -e "$target" ]; then
    note "REGULAR FILE  ${target/#$HOME/$tilde}  <- linkall.sh would DELETE this"
    drift=1
  else
    note "missing       ${target/#$HOME/$tilde}  (linkall.sh will create it)"
  fi
done < <(grep -E '^[[:space:]]*ln -s ' linkall.sh)

# Retired Hammerspoon 1 modules: linkall.sh removes their links but leaves a
# regular file, which may hold local edits. The list comes from linkall.sh.
retired=$(sed -n 's/^retired_hammerspoon="\(.*\)"$/\1/p' linkall.sh)
[ -z "$retired" ] && { note "cannot read retired_hammerspoon from linkall.sh — check it by hand"; drift=1; }
for m in $retired; do
  f="$HOME/.hammerspoon/$m.lua"
  if [ -e "$f" ] && [ ! -L "$f" ]; then
    note "REGULAR FILE  ~/.hammerspoon/$m.lua  <- retired Hammerspoon 1 module; union its edits into hammerspoon/*.js, then delete it"
    drift=1
  fi
done

# ------------------------------------------------------------------ Homebrew
head2 "Homebrew"
if command -v brew >/dev/null; then
  # Capture first, then match. `... | grep -q` under pipefail reports failure
  # even on a match, because grep exits at the first hit and the producer takes
  # SIGPIPE. That gotcha is in AGENTS.md and it bit this script once already.
  # Trust the exit code, not the wording: brew says "needs to be installed or
  # updated" / "needs to be tapped", and matching 'not installed' reported a
  # bare machine as satisfied.
  if ! check_out=$(brew bundle check --file="$REPO/Brewfile" --verbose 2>&1); then
    note "Brewfile has unsatisfied entries ($(printf '%s\n' "$check_out" | grep -c '^→') total):"
    printf '%s\n' "$check_out" | grep '^→' | head -10 | sed 's/^/    /'
    note "run: brew bundle --file=Brewfile"
  else
    note "Brewfile satisfied"
  fi
  note "entries installed here but NOT in the Brewfile (brew bundle cleanup would remove):"
  cleanup=$(brew bundle cleanup --file="$REPO/Brewfile" 2>/dev/null | head -20)
  if [ -n "$cleanup" ]; then printf '%s\n' "$cleanup" | sed 's/^/    /'; drift=1; else note "  none"; fi
  note "NOTE: brew bundle ADDS but never REMOVES. Entries deleted from the"
  note "      Brewfile stay installed until you cleanup deliberately."
else
  note "brew not on PATH"
fi

# ------------------------------------------------------------------- verdict
head2 "Verdict"
if [ "$drift" -eq 0 ]; then
  note "No drift. linkall.sh is safe to re-run."
  exit 0
fi
note "Drift found. Do NOT run linkall.sh until each item above is resolved."
note "Never resolve drift by picking a side — diff both, union the changes,"
note "then relink. See AGENTS.md."
exit 1
