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
    # Directory targets (rex, karabiner) are linked whole; a real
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

# --------------------------------------------------------------- Codex hooks
# hooks.json stays local (moshi-hook and Rex rewrite it), so it is audited, not
# linked. Codex keys each hook's on/off state by POSITION in config.toml:
# removing an entry slides the next hook into a slot that may say
# `enabled = false`, and that hook stops running with no message.
# Trust is not checked: the trusted_hash cannot be recomputed here.
head2 "Codex hooks"
codex_home="${CODEX_HOME:-$HOME/.codex}"
hooks_json="$codex_home/hooks.json"
codex_toml="$codex_home/config.toml"
hooks_shown="${hooks_json/#$HOME/$tilde}"

# One line per hook: "<event>:<group>:<hook>" (the config.toml slot), a tab,
# then the command.
codex_slots() {
  jq -r '
    (.hooks // {}) | to_entries[]
    | (.key | gsub("(?<a>[a-z0-9])(?<b>[A-Z])"; "\(.a)_\(.b)") | ascii_downcase) as $event
    | .value | to_entries[] | .key as $group
    | (.value.hooks // []) | to_entries[]
    | "\($event):\($group):\(.key)\t\(.value.command // "")"
  ' "$hooks_json"
}

# Slots of this hooks.json that config.toml marks `enabled = false`. The line
# may sit before or after trusted_hash, so read the whole table.
codex_disabled_slots() {
  PREFIX="[hooks.state.\"$hooks_json:" awk '
    function flush() { if (slot != "" && off) print slot }
    /^[[:space:]]*\[/ {
      flush(); slot = ""; off = 0
      prefix = ENVIRON["PREFIX"]
      if (index($0, prefix) == 1) {
        slot = substr($0, length(prefix) + 1)
        sub(/"\][[:space:]]*$/, "", slot)
      }
      next
    }
    slot != "" && /^[[:space:]]*enabled[[:space:]]*=[[:space:]]*false([[:space:]#]|$)/ { off = 1 }
    END { flush() }
  ' "$codex_toml"
}

# Restrict to one event when the same program also handles other hooks.
codex_expect() {
  local label=$1 needle=$2 fix=$3 event=${4:-} found=0 slot cmd
  while IFS=$'\t' read -r slot cmd; do
    if [[ -n $event && ${slot%%:*} != "$event" ]]; then continue; fi
    case "$cmd" in *"$needle"*) ;; *) continue ;; esac
    found=1
    case $'\n'"$codex_disabled"$'\n' in
      *$'\n'"$slot"$'\n'*)
        note "DISABLED  $label hook at $slot  <- config.toml says enabled = false for that slot; turn it on with /hooks in Codex"
        drift=1 ;;
      *) note "ok        $label hook at $slot" ;;
    esac
  done <<<"$codex_all"
  if [ "$found" -eq 0 ]; then
    note "MISSING   $label hook  <- not in $hooks_shown; $fix"
    drift=1
  fi
}

if [ ! -d "$codex_home" ]; then
  note "no ${codex_home/#$HOME/$tilde} — Codex is not set up here"
elif ! command -v jq >/dev/null; then
  note "jq not on PATH — cannot read $hooks_shown; install jq and re-run"
  drift=1
else
  codex_ok=1
  codex_all=""
  codex_disabled=""
  if [ -f "$hooks_json" ] && ! codex_all=$(codex_slots 2>/dev/null); then
    note "UNREADABLE  $hooks_shown  <- not valid hooks JSON; fix it by hand"
    drift=1
    codex_ok=0
  fi
  if [ -f "$codex_toml" ] && ! codex_disabled=$(codex_disabled_slots 2>/dev/null); then
    note "UNREADABLE  ${codex_toml/#$HOME/$tilde}  <- hook state unknown"
    drift=1
    codex_ok=0
  fi
  if [ "$codex_ok" -eq 1 ]; then
    # A hook is expected only where its tool is installed. `rex` is on PATH
    # only inside Rex terminals, so Rex is detected by its state directory.
    expected=0
    if [ -d "$HOME/Library/Application Support/rex" ]; then
      expected=1
      codex_expect "Rex" "rex __internal session-start" "start Codex in a Rex pane so Rex installs it again"
      if command -v rex-agent-restore >/dev/null; then
        codex_expect "Rex Agent Restore" "rex-agent-restore" "preview rex-agent-restore install --dry-run and review /hooks" session_start
      fi
    fi
    if command -v moshi-hook >/dev/null; then
      expected=1
      codex_expect "moshi" "moshi-hook" "run: moshi-hook install"
    fi
    [ "$expected" -eq 0 ] && note "neither Rex nor moshi-hook is installed — no hooks expected"

    # Leftover state for a slot with no hook: the next hook a tool appends
    # there starts disabled. Reported, not counted as drift.
    while IFS= read -r slot; do
      [ -z "$slot" ] && continue
      case $'\n'"$codex_all" in
        *$'\n'"$slot"$'\t'*) ;;
        *) note "stale     enabled = false kept for empty slot $slot  <- a hook added there starts disabled" ;;
      esac
    done <<<"$codex_disabled"
    note "trust is not checked here; review hooks with /hooks in Codex"
  fi
fi

if [[ -d "$HOME/Library/Application Support/rex" ]] && command -v rex-agent-restore >/dev/null; then
  head2 "Rex recovery records"
  if ! command -v rex >/dev/null; then
    note "Recovery check unavailable outside Rex. Re-run in a Rex terminal."
    drift=1
  elif uv run --no-project --no-python-downloads --python '>=3.11' rex/scripts/recovery.py; then
    note "Every listed agent has a matching record."
  else
    case $? in
      1) note "Check uncovered chats before restarting Rex. See SETUP-NEW-MACHINE.md." ;;
      *) note "Recovery check unavailable. Check uv and the running Rex server." ;;
    esac
    drift=1
  fi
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
