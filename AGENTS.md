

# Agent Rules <!-- tessl-managed -->

@.tessl/RULES.md follow the [instructions](.tessl/RULES.md)

<!-- Everything below is hand-maintained, NOT tessl-managed. -->

# Working in this repo

## Setting up a machine

`SETUP-NEW-MACHINE.md` is the runbook, and its first section says which steps an
agent may run unattended and which must be handed to the human. Read that before
starting: roughly half the work — `sudo`, 1Password, TCC grants, `gh auth`,
Tailscale, accepting a host key — cannot be scripted, and a setup that skips
them looks finished while every keybinding is dead.

Do not reach for Migration Assistant. This repo exists so a machine is rebuilt
rather than copied.

On a machine that is **already** set up, run `./reconcile-check.sh` first and
resolve everything it reports before `linkall.sh`. linkall `rm -f`s every path
it is about to relink, and it also deletes every Hammerspoon 1 module link in
`~/.hammerspoon` (the Lua config was retired for Hammerspoon 2) so an old copy
cannot keep loading. A config that drifted from a symlink into a regular file is
deleted with no backup — which is how local-only edits die. Union the two
copies; never pick a side.

## It is a PUBLIC repo

`git remote` is github.com/gAmUssA/dotfiles, public. Before committing anything
that a tool generated or that came from a live config:

- No secrets, obviously — but also **no permanent identifiers**. App Store
  Connect Key IDs and Issuer IDs, account IDs and similar are not credentials,
  yet they cannot be rotated, and the repo buys nothing by holding them. Derive
  them at runtime instead; `SETUP-SIGNING-KEYS.md` shows the pattern.
- Two scanners, and neither covers the other:
  - `githooks/pre-commit` reads staged file **content**. It matches
    secret-shaped patterns and, when the opsync keychain cache is available,
    the live secret values themselves. It does not understand plist structure.
  - `prefs-backup.sh` scans exported plist **key names** and refuses the
    snapshot on a hit. It cannot see PII inside a base64 `<data>` blob —
    those domains need an entry in `domain_strip_keys`.
  A clean hook run does not mean a plist snapshot is safe, and a clean
  prefs-backup run does not mean a source file has no secret value.
- Machine-specific absolute paths (`/Users/vikgamov/Library/...`) break every
  other machine. They belong in a per-machine file, not here.

## `~/.claude/settings.json` is a symlink INTO this repo

So anything written there lands in tracked, public content. Several tools
replace the file instead of editing through the link, which silently converts
it to a regular file and lets the live config drift from the tracked copy —
tmux-assistant-resurrect and Paseo have both done it.

- `claude/settings-link-guard.sh` runs at SessionStart and warns. Trust it, but
  check `ls -l ~/.claude/settings.json` if settings look wrong.
- **There is no per-machine, all-projects settings file.** Claude Code reads
  `settings.local.json` only from a *project's* `.claude/`, so
  `~/.claude/settings.local.json` applies only when `claude` runs in `~` — a
  hook moved there silently stops firing everywhere else. (That was this file's
  rule until moshi-hook on Daystrom proved it wrong.) So:
  - Make the command portable and track it: `$HOME`-relative, PATH-resolved,
    or a standard Homebrew path (`/opt/homebrew/opt/<formula>/bin/...`) for a
    tool the Brewfile installs everywhere.
  - Never `/Users/<name>/...`, and never a script that lives outside the repo —
    track the script and point at it with `~/projects/dotfiles/...`.
  - If it truly cannot be portable, the only global per-machine scope is
    managed settings (`/Library/Application Support/ClaudeCode/`, needs sudo).
- `moshi-hook install` also rewrites this file (and re-sorts every key); its
  hooks are tracked, so after an upgrade diff, merge, relink. Keep its hook
  **last** in every event — the daemon calls anything else "out of date".
  `env.CLAUDE_CODE_PLUGIN_DIRS` is tracked as `~/.claude/moshi-plugin`
  (Claude Code expands `~` there, not `$HOME`). moshi 0.4.28–0.4.37 accepted
  only the absolute `/Users/<name>/...` path and appended it on install;
  0.4.38 fixed both after a report to support@getmoshi.app. If doctor calls
  claude "out of date" again, check that string before anything else.
- `tessl install` (global plugins such as `gamussa/coding-policy`) did the same
  on Oct 6, adding hooks with `/Users/<name>/.tessl/...` paths and breaking the
  symlink for a week. The tracked versions use `$HOME` and are guarded with
  `if [ -f … ]` so a machine without tessl gets a no-op, not a hook error.
- Never "fix" drift by picking a side. Diff both, union the hooks **as a set**,
  then relink.

## GUI app preferences: never symlink a plist

cfprefsd caches and rewrites files under `~/Library/Preferences`, replacing
symlinks. Use `prefs-backup.sh` (`defaults export` / `import`) instead.

- Per-domain junk goes in `domain_strip_keys` — volatile blobs and PII that the
  name-based secret scan cannot catch.
- Removing a key whose name contains a dot needs **PlistBuddy**, not
  `plutil -remove`: plutil reads `.` as a keypath separator and silently no-ops.
- A running app overwrites its prefs on quit, so quit it before `defaults write`.

## Rex is the multiplexer

Rex replaced herdr, which was removed from this repo in December 2026. tmux
stays for mosh sessions from a phone.

- Config is `rex/`, linked whole to `~/.config/rex`. `rex keymap` shows what
  each key does and where it is bound; `rex config check` validates.
- The `rex` CLI is on PATH only in terminals Rex opens (`REX_BIN_DIR`).
- Rex panes set `REX_*` but not `ITERM_SESSION_ID`, so `claude/stop-hook.sh`
  raises its banner there and a click does not route back to the pane.
- The Hammerspoon agents menu reads Rex, not tmux: `rex/scripts/agents-list.lua`
  returns every pane with its foreground process and the status the agent
  reports (OSC 7501), and `rex/scripts/agents-focus.lua` jumps to a pane. Both
  run through `rex do`; the jump needs Rex's Remote Control setting. Agents in
  tmux (phone sessions) are not listed.

## Hammerspoon 2

`hammerspoon/` is a Hammerspoon 2 (JavaScript) config, linked file by file into
`~/.config/Hammerspoon2/`. Hammerspoon 1's Lua config was retired in December
2026; v2 needs macOS 27.

- Each module exports `start()`; `init.js` calls it. Requiring a module has no
  side effects, so `tests/test_*.js` load the same files under node.
- Type-check against the `hammerspoon.d.ts` the app ships
  (`/Applications/Hammerspoon 2.app/Contents/Resources/`) with
  `tsc --allowJs --checkJs`; that catches API drift between betas.
- The URL scheme is `hammerspoon2://` (AeroSpace bindings use it); the CLI is
  `hs2`, reachable only because `init.js` calls `hs.ipc.start()`.
- `hs.task.runAsync` rejects on a non-zero exit. Go through `proc.js`, which
  resolves to `{code, stdout, stderr}` with a timeout.
- `hs.onShutdown` must finish before it returns; tasks die right after it.
  Anything that must run at reload or quit blocks with `blockUntilExit`.
- Rex's JSON writes an empty Lua table as `{}`, not `[]`. Lua's `ipairs` hid
  that; JS `for…of` throws on it. Read every Rex list through `list()`.

## Keybindings: tmux and Rex must agree

- **No Alt-based direct (prefix-free) chords.** The multiplexer swallows them
  before the pane's program sees them, which is why `alt+up` was unreachable in
  codex. The whole Alt family belongs to whatever runs in the pane.
- Prefix-free bindings live on **ctrl+alt** — the one modifier family terminals
  and desktops leave alone. Prefer letters over arrows, and avoid `ctrl+alt+[`:
  `ctrl+[` is Escape.
- Change a binding in tmux, change it in `rex/init.lua` too. Then update **both**
  `tmux-help.md` (the `prefix + ?` popup) and `tmux-shortcuts.md`.
- `tmux source-file` does **not** remove bindings deleted from the config —
  `unbind -n <key>` explicitly, or the old chord lingers in the running server.

## Modifier layers: one owner per family

Keys are claimed at different layers, and an outer layer steals a chord before
an inner one ever sees it. Each modifier family has exactly one owner:

| Family | Owner | Why |
|---|---|---|
| **Alt** | the program in the pane (codex, editors) | multiplexers swallowed it before |
| **Ctrl+Alt** | tmux + Rex (panes, tabs, sessions) | terminals and desktops leave it free |
| **f18 leader** (tap right Command) | AeroSpace (`aerospace/aerospace.toml`) | OS-level WM — must not touch Ctrl+Alt |

AeroSpace and SketchyBar are not installed on the always-on hosts (ds9,
daystrom): the Brewfile skips them by `LocalHostName`, and the Hammerspoon
modules that drive them skip themselves when the binary is missing.

AeroSpace uses a **leader**, not a held modifier: Karabiner turns a *tap* of
right Command into `f18` (holding it is still Command), and `f18` enters aero
mode where bare keys act and Shift gives the move-variants. A held four-modifier
Hyper was tried first and dropped — holding was awkward and it ate Shift, which
forced move-to-workspace into a second mode.

The leader key itself moved once, from right **Shift** to right **Command**:
Shift worked but is a pinky stretch. Right Command is **not** a free key here —
it is this keyboard's Control — so the remap moved *out* of
`simple_modifications` and *into* the same complex rule: tap gives `f18`, hold
gives `left_control`. Nothing is given up, because a bare Control tap meant
nothing to begin with. The tap window is pinned at 350ms; Karabiner's 1000ms
default is long enough that a deliberate hold can still register as a tap.

Two Karabiner traps, both of which cost a debugging session here:

**`to_if_alone_timeout_milliseconds` is not a manipulator property.** It only
exists as `parameters: { "basic.to_if_alone_timeout_milliseconds": N }`. Written
bare next to `to_if_alone`, Karabiner logs **nothing** — no error, no warning,
`core_configuration is updated` as usual — and the manipulator simply never
fires. A silently-invalid key looks exactly like a wrong key choice, so verify
the JSON shape against Karabiner's docs before re-picking the key.

**`simple_modifications` run before `complex_modifications`**, and this bit
twice now. The first attempt bound `right_command` in a complex rule while a
simple modification was still rewriting it to `left_control` — the complex rule
never saw the key and the leader silently did nothing. Before binding any key,
check the profile's `simple_modifications` *and* every per-device block; a key
that looks unused in the complex rules may already be claimed one layer up.
Two keys are remapped there today (`caps_lock` → `f19`, `right_control` →
`right_option`), so the right-hand modifiers are more spoken for than they look.

To debug a dead binding without guessing, check the two halves separately.
AeroSpace side: `osascript -e 'tell application "System Events" to key code 79'`
(79 = f18) then `aerospace list-modes --current` — if it says `aero`, the config
is fine and the problem is upstream in Karabiner. Karabiner side: a temporary
`hs.eventtap` logging `getKeyCode()` shows what the key actually emits after
Karabiner processes it. Do **not** poll for a mode change and ask the user to
press on cue — a no-show then means "nobody was at the keyboard" just as often
as it means "broken", and it wasted two rounds here. Record passively, correlate
after. Stop the eventtap and delete its log when done; it captures keystrokes.

Caps Lock is **not** involved: it maps to `f19` = macOS "Select previous input
source", the EN/RU switch. Every keyboard's `simple_modifications` does that
before complex rules run. Do not route a modifier through Caps or language
switching gets a hold-timeout delay.

AeroSpace grabs keys at the OS level, before iTerm. A Ctrl+Alt binding there
silently breaks tmux/Rex navigation even though every config file looks fine.

AeroSpace runs **float-by-default**: auto-tiling was tried and rejected, so
windows stay where they are put and tiling is opt-in per window. Raycast keeps
snapping duty (Center, halves); AeroSpace covers workspaces, focus and
display-to-display moves. Do not "fix" the float rule into tiling — it is the
deliberate choice, recorded after two keymap rewrites that missed the real
problem.

## Agent status lines

Codex uses its native `tui.status_line` items. The installer adds the Git branch
to the machine's layout. Keep credentials, project trust and other settings local.

One script, `claude/statusline.sh`, renders the status line for Claude Code,
grok, agy, copilot, pi and opencode. The first four pipe Claude-shaped JSON to
a command; pi (`pi/extensions/statusline.ts`, a footer) and opencode
(`opencode/statusline/tui.tsx`, a v2 TUI slot) build that JSON themselves.
`agents/statusline-install.sh` (run by linkall) wires each CLI. Other CLIs omit
fields Claude sends, so a segment is dropped when its field is absent — keep
it that way when adding one. Plan limits come from Claude's `rate_limits` or
agy's `quota`; cost shows only without them, since a subscription reports an
API-price estimate, not money spent. Tests pin the clock with `STATUSLINE_NOW`. Debug a CLI's payload with
`STATUSLINE_CAPTURE_DIR=<dir> <cli>`. grok paints its row only after the first
turn; opencode v1 TUI plugins do not load on v2 (`tui.jsonc` is ignored).

## `.zshenv` vs `.zshrc`

`.zshenv` is read by **non-interactive** shells — `ssh host <cmd>`, and
therefore incoming `mosh-server`. `.zshrc` is interactive
only. Anything a remote or headless tool needs on PATH goes in `.zshenv`.

## Secrets

1Password is the source of truth. `op/agents.refs` holds `op://` pointers (no
values); `opsync` caches them, `opload` hydrates each shell, `opx` bypasses the
cache. SSH keys come from the 1Password agent, and `op/ssh-agent.toml` is an
**allowlist** — a key in the vault but missing from that file is invisible to
ssh, which is the usual reason a new key "does nothing".

**1Password shell plugins were considered and do not replace this.** They alias
a specific CLI binary so *that command* gets credentials injected, gated behind
a biometric prompt. Everything in `agents.refs` is consumed by a long-lived
process Claude Code spawns — MCP servers, SDKs — which never goes through a
shell alias, so a plugin cannot reach it. They also re-introduce the per-command
prompt that `opsync`'s keychain cache exists to remove — see
`zsh_custom/onepassword.zsh` — and `opx` already covers the case where that gate
is wanted. Plugins would only be additive, for hand-typed CLIs like `gh` or
`aws` that are not in `agents.refs` at all.

## Commits

Topical and small; the message explains **why**, not what the diff already
shows. Note surprises and rejected alternatives — most of this file came from
re-deriving something a commit message could have told us.

**Do not append `Claude-Session:` / session URL trailers** to commit messages or
PR descriptions, even when a harness default asks for it. This repo's history
stays tool-agnostic.

## Shell gotcha seen more than once

`set -o pipefail` plus `cmd | grep -q` reports failure even on a match: `grep -q`
exits at the first hit, `cmd` takes SIGPIPE. Capture output first, then match.
