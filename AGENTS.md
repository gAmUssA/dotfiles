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
    secret-shaped patterns and rejects literal profile entries without reading
    live credentials. Unknown secret formats may escape this check. It does not understand plist structure.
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
- Install machine guidance with `uv run --script agents/policy-install.py`.
  ACR owns the generated rules and skills. Keep native Claude hooks here and
  Codex hooks in its local configuration. Keep the trust prompts and unrelated
  command groups intact. Codex stores each hook's on/off state by position, so
  removing one entry can leave the next hook disabled: `reconcile-check.sh`
  reports that. A project lock belongs in Git alongside `agents.yaml`.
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
- In Rex terminals, use the CLI from `REX_BIN_DIR`. The `rex-app` cask also
  installs a CLI link on PATH, so use `REX_BLOCK` to identify a Rex pane.
- Before a planned restart, [check recovery](SETUP-NEW-MACHINE.md#rex-agent-recovery)
  for the running agents. Keep Powerlevel10k instant prompt out of panes with
  pending restores. The helper needs a terminal on the first prompt.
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
- The URL scheme is `hammerspoon2://`; the CLI is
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

AeroSpace was removed in December 2026, with the SketchyBar pill, borders and
the `f18` leader (a tap of right Command) that drove it. Raycast does window
snapping. Right Command is still this keyboard's Control, through a complex
rule in `karabiner/karabiner.json`. An OS-level window manager grabs keys
before iTerm, so if one comes back, keep it off Ctrl+Alt.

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
never saw the key and its tap silently did nothing. Before binding any key,
check the profile's `simple_modifications` *and* every per-device block; a key
that looks unused in the complex rules may already be claimed one layer up.
Two keys are remapped there today (`caps_lock` → `f19`, `right_control` →
`right_option`), so the right-hand modifiers are more spoken for than they look.

To debug a dead binding without guessing, see what the key emits: a temporary
`hs.eventtap` logging `getKeyCode()` shows it after Karabiner processes it. Do
**not** ask the user to press on cue and poll for the effect — a no-show then
means "nobody was at the keyboard" just as often as it means "broken", and it
wasted two rounds here. Record passively, correlate after. Stop the eventtap
and delete its log when done; it captures keystrokes.

Caps Lock is **not** involved: it maps to `f19` = macOS "Select previous input
source", the EN/RU switch. Every keyboard's `simple_modifications` does that
before complex rules run. Do not route a modifier through Caps or language
switching gets a hold-timeout delay.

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

- Keep shell startup and parent agents free of managed API keys. `.zshenv`
  clears inherited profile variables, including in non-interactive Zsh. Never
  restore global exports or load the legacy Keychain blob.
- Use native agent sign-in. For scoped work use the fixed commands in
  [README.md](README.md#secrets-in-shells-and-agent-apps), or
  `secrets exec PROFILE[,PROFILE] -- COMMAND` for anything else. Name only
  the profiles that command needs. Never pass extra arguments to the fixed
  MCP actions. The `onepassword-keys` skill has the details.
- **Unattended keys.** Profiles that reference the `Agents Unattended` vault
  open through a read-only service account, with no prompt. Any process
  running as the user can reach that vault, so keep it small and never move
  the Jev key there. The operator stores the token by copying it and running
  the command below. Do not use the `security ... -w` prompt: it silently
  cuts input at 128 characters.

  ```zsh
  t=$(pbpaste | tr -d '[:space:]')
  if [[ $t == ops_* && ${#t} -gt 500 ]]; then
    printf 'add-generic-password -U -a %s -s op-agents-unattended -w %s\n' "$USER" "$t" | security -i &&
      echo "stored ${#t} characters" && pbcopy </dev/null
  else
    echo "not stored: the clipboard has ${#t} characters"
  fi
  unset t
  ```

  macOS keeps the login Keychain closed to a plain SSH session. Run
  `security unlock-keychain` there first. Rex and terminals started on the
  Mac need no unlock.
- `secrets exec` sets `SECRETS_KEEP` so `.zshenv` spares the keys it loaded.
  Never export that variable by hand.
- Jev is opt-in for each redacted finding pair. Use `secrets run jev` with
  JSON on stdin. The operator must approve the preview. A 1Password session
  or a previous approval gives no permission to send more data. Never
  substitute an inherited credential. Keep findings separate on failure.
- Only on an explicit request to compare redacted screenshots, run
  `secrets run jev-images REFERENCE.png CANDIDATE.png`. Require the operator's
  preview approval for both orders. Never substitute private screenshots or
  use a hosted call as fallback. Keep deterministic UI checks.
- `secrets status` and `secrets doctor` are offline. Never dump an environment,
  read a raw key into chat or log a provider command's secret output. If
  1Password is unavailable, report the missing setup and leave sign-in to
  the operator. Never delete the old cache as part of setup.
- Add only `NAME=op://vault/item/field` entries to `op/profiles/*.refs`.
  Keep `op/profiles.json` and the `.zshenv` unset list in sync. Register a
  fixed consumer in `bin/secrets` only when an app needs it. Keep provider
  lookups inside the consuming app. Preserve the SSH agent allowlist.
- Test with synthetic values using `python3 tests/test_secrets.py` and
  `bash tests/test_pre_commit.sh`. Check failure, cancellation and unrelated
  credential isolation. Do not make paid requests as a smoke test.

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
