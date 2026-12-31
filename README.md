# dotfiles

Configs for the Macs I actually use (DS9, Daystrom, and the laptop). macOS only.
This repo is public. A new machine is rebuilt from here, not copied with
Migration Assistant — the runbook is [SETUP-NEW-MACHINE.md](SETUP-NEW-MACHINE.md).
Rules an agent has to follow while working in here are in [AGENTS.md](AGENTS.md).

Three mechanisms, because three different things store state:

| What | How |
|---|---|
| Text configs (zsh, tmux, Rex, Ghostty, Claude, Karabiner, …) | symlinks from `linkall.sh` |
| GUI app plists (Bartender, PopClip, iStat, iTerm2, …) | `prefs-backup.sh` / `prefs-restore.sh` |
| macOS itself (Dock, Finder, keyboard, trackpad, …) | `macos-defaults.sh` |

`cfprefsd` rewrites files under `~/Library/Preferences` and replaces symlinks,
which is why the old Mackup setup died. App prefs are snapshots. Mackup is
not part of this machine anymore.

## Install

A fresh machine:

```bash
git clone https://github.com/gAmUssA/dotfiles ~/projects/dotfiles
cd ~/projects/dotfiles
brew bundle
./linkall.sh
```

Install Rex separately. Link its config before the first launch, then set up
[agent recovery](SETUP-NEW-MACHINE.md#rex-agent-recovery).

That is the sketch. The runbook says which steps an agent may run and which
need a person at the keyboard (`sudo`, 1Password, TCC grants, `gh auth`,
Tailscale, accepting a host key). Skipping those leaves a machine that looks
finished while every keybinding is dead.

On a machine that is **already** in use, run `./reconcile-check.sh` first and
resolve what it reports. `linkall.sh` `rm -f`s every path it is about to
relink, then creates the symlink. A config that drifted from a symlink into a
regular file is deleted with no backup and no prompt. Union the two copies.

## Secrets in shells and agent apps

A new terminal needs no 1Password prompt. Keep Codex, Claude, Copilot, Rex
workers and other parent apps on native sign-in. The shared launcher is
`~/.local/bin/secrets`. Use the same command in Bash, Zsh and task runners.

```bash
secrets list                       # registered actions
secrets status                     # profile names and inherited state
secrets doctor                     # check local tools, references and inheritance
secrets exec openai -- python eval.py       # any command, with only the named keys
secrets exec openai,gemini -- npm test
secrets shell openai               # a console session with one key
secrets run tavily "MLX releases" 5
secrets run tavily '"VibeKey Driver" macOS' 5 --domain gamov.io --domain github.com --exact
```

The first three commands work offline. They never read secret values from a
vault or print them. The doctor cannot verify your account or vault access.
Sign in to 1Password and enable **Settings → Developer → Integrate with
1Password CLI**. An authorization can cover more than one command in the
same terminal. See [1Password session behavior](https://developer.1password.com/docs/cli/app-integration-security/).

### Keys for any command, including unattended agents

`secrets list` shows how each profile opens:

- **unattended**: the item is in the `Agents Unattended` vault. A read-only
  1Password service account opens it with no prompt. OpenAI, Tavily and
  Google AI work this way.
- **approval on screen**: every other profile. Someone approves at the Mac.

The command inherits your environment plus the keys you named. It can read
those keys, and any process running as you can reach the unattended vault, so
keep that vault small and set spending limits with each provider. Output is
masked when piped and unmasked in a terminal. Jev is not available to `exec`.

Agents learn this from the `onepassword-keys` skill. To store the service
account token on a Mac, follow [AGENTS.md](AGENTS.md#secrets). The reasons are
in [ADR 0004](docs/adr/0004-unattended-key-access.md).

### Registered actions

Tavily returns up to five results by default. Set a count from 1 to 20.
Repeat `--domain` to limit results to specific hosts. Use `--exact` to
match the whole query or put double quotes around just the phrases you
want to match. In the second search, only `VibeKey Driver` has to match
as a phrase. Run `secrets run tavily --help` to see the options offline.

| Consumer | How it gets access |
| --- | --- |
| Tavily search skill | `secrets run tavily` forwards only the search profile. |
| OpenCode Tavily MCP | `secrets run tavily-mcp` starts the local server. The URL carries no key. |
| Nano Banana MCP | `secrets run gemini` starts the image server with only its Google key. |
| Pi Nebius | Pi reads one reference through its provider command on first use. Pi may cache the result for its lifetime. |
| Hosted Jev | `secrets run jev` asks for approval of the exact redacted comparison before contacting 1Password. |

For an explicitly requested visual comparison, run
`secrets run jev-images REFERENCE.png CANDIDATE.png` with two already
redacted local PNGs (up to 4 MiB and 16 megapixels each). Inspect the
originals and the preview. **Send pair** approves two paid TypeSafe Jev
requests, one per image order. The launcher re-encodes the images locally
and sends only the approved bytes. Cancel if a detail is too small to verify.
A result of `unclear` calls for manual inspection. Always verify required
controls and values independently.

For a hosted comparison, check the text yourself. Omit private names, paths,
logs, code and credentials. **Send once** sends the three fields to TypeSafe
and may incur a charge. Cancel, timeout or a missing desktop means no send.

```bash
secrets run jev <<'PAIR'
{"criterion":"Edits survive reload","open":"Saved title disappears","new":"Refresh restores the old title"}
PAIR
```

Registered actions use [op run](https://developer.1password.com/docs/cli/reference/commands/run/)
with one profile, a small environment and a fixed executable. A child of that
executable can inherit its key. Restart the affected consumer after rotating
a credential. The two MCP launchers prepare pinned npm packages before key
lookup. The first launch may require network access and 1Password approval.
For a GUI client without `~/.local/bin` on PATH, select the full installed
launcher path in that client's local settings.

### Moving off the old cache

1. Follow the [existing Mac runbook](SETUP-NEW-MACHINE.md#reconciling-a-machine-that-is-already-set-up).
   New installs get the launcher from `linkall.sh`.
2. Quit old agents and start fresh shells. Long-lived terminals, tmux servers,
   Rex workers and apps can retain their original environment. Save work before
   restarting them. Run `secrets doctor` from each launch context.
3. `opsync`, `opload` and `opx` are retired. The old macOS Keychain item
   stays in place for the Stream Deck printer plugin. Move that plugin to a
   dedicated source for its two Bambu codes and verify it after a restart.
   Only then run `opclear --remove-legacy-cache` from Zsh to delete the old
   shared item. This cannot revoke credentials already held by running processes.

Profiles with no registered action are available through `secrets exec`. No
profile loads by itself. See [agent rules](AGENTS.md#secrets).

### Claude Code settings

`claude/settings.json` is symlinked to `~/.claude/settings.json`, so a write
there lands in this public repo. `claude/settings-link-guard.sh` warns at
SessionStart when a tool has replaced the symlink with a regular file.

There is no per-machine, all-projects settings file. Claude Code reads
`settings.local.json` only from a project's `.claude/`, so
`~/.claude/settings.local.json` applies only when `claude` is run in `$HOME`.
A hook moved there silently stops firing everywhere else. Put the command in
the tracked file, portable: `$HOME`-relative, on `PATH`, or a Homebrew opt
path (`/opt/homebrew/opt/<formula>/bin/...`). The only global per-machine
scope is managed settings (`/Library/Application Support/ClaudeCode/`), and
that needs `sudo`.

## What's in here

Daily shell and terminal:

- `.zshrc` + `zsh_custom/` — zinit, lazy-loaded SDKMAN/NVM, one `compinit`, p10k. Non-interactive tools (`ssh host <cmd>`, `mosh-server`) read `.zshenv` only; anything they need on `PATH` goes there.
- `rex/` — the multiplexer in daily use: `init.lua` (`Ctrl-Space` prefix, Ctrl+Alt pane chords, floating popups) and themes. Linked whole to `~/.config/rex`.
- `.tmux.conf` — `Ctrl-Space` prefix. `prefix + y` pops a per-directory Claude session named `claude-<md5-of-cwd>`. Windows auto-name to the directory basename; the robot glyph comes from tmux-agentbar, not from `automatic-rename-format`.
- `ghostty/config` — Dracula-ish palette, IosevkaTerm Nerd Font with ligatures on. Linked into Ghostty's macOS Application Support path, which wins over the XDG one.
- `cmux/settings.json` — tmux-style keybindings for [manaflow-ai/cmux](https://github.com/manaflow-ai/cmux).
- `iterm2-icons/` — `.icns` files from [jasonlong/iterm2-icons](https://github.com/jasonlong/iterm2-icons) plus the PNGs the Stop-hook banner uses.
- `claude-dev.sh` — project-scoped tmux launcher: one window for `claude`, one shell, one for tests when a test runner is detected.
- `Brewfile` — the package set `brew bundle` installs. It adds; it does not uninstall.
- `install-completions.sh` — keeps `~/.zfunc` fresh for kubectl, terraform, gh, and friends.

Window management and keys. One owner per modifier family; the table and the
Karabiner traps are in `AGENTS.md`.

- `karabiner/` — the complex modification that makes right Command a Control, plus the simple mods (`caps_lock` → `f19` for the EN/RU switch, `right_control` → `right_option`).
- `hammerspoon/` — Hammerspoon 2 (JavaScript) config: agents menu (coding agents in Rex panes with their reported status, grouped by session; click to jump). Keep-awake is Vorssaint's job.
- `keyboard-layouts/` + `keyboard-layouts.sh` — the customized Birman EN/RU layouts, with backup, compare, and restore.

Agents:

- `claude/` — shared status line, Stop hook, secret-blocking PreToolUse hook, and the settings-link guard.
- `junie/` — opt-in Junie lifecycle status in Rex; see [how to enable and verify it](junie/README.md).
- `agents/statusline-install.sh` — points grok, agy, copilot, pi, and opencode at that same status line. For Codex it enables the native Git branch item in `$CODEX_HOME/config.toml` (default `~/.codex/config.toml`). Each terminal shows the branch of its own checkout. Restart Codex after installation.
- `op/` — per-consumer `op://` references (`profiles/*.refs`) and the 1Password SSH agent allowlist (`ssh-agent.toml`). No secret values.
- `opencode/`, `pi/`, `copilot/` — the config files safe to share. Generated hook files with absolute paths are not linked; `linkall.sh` re-runs the installers.

Other:

- `clean_projects.sh` — preview or interactively remove project artifacts with Kondo. Also linked at `~/projects/clean_projects.sh` when that path is free.
- `cloud-tabs-to-notes.sh` — snapshot Safari iCloud tabs from a given device into Notes, or `--open` them. Reads `~/Library/Safari/CloudTabs.db` directly.
- `tmux-paste-image.sh` — clipboard image to `/image <path>`. Not bound; Claude Code pastes images itself.
- `ollama-restore.sh` — local-model restore. The benchmarks and their results live in [gAmUssA/agent-bench](https://github.com/gAmUssA/agent-bench) ([gamov.io/agent-bench](https://gamov.io/agent-bench)); this repo only carries the provider and model setup they read (`pi/models.json`, `opencode/opencode.json`).
- `capture4k.sh`, `obs4k.sh` — capture helpers for this desk, not part of machine setup.

### App preferences (Bartender, iStat Menus, PopClip, Marked, TaskPaper, Cyberduck, iTerm2)

```bash
./prefs-backup.sh    # after changing settings worth keeping; review diff, commit
./prefs-restore.sh   # on a new machine, after the apps are installed; restart apps
```

Snapshots live in `prefs/` as XML plists. The backup script scans every export
for license/serial/credential key names and refuses to write ones that match.
That scan reads key *names* only, so domains that bury PII in a `<data>` blob
also get a per-domain drop list — see `domain_strip_keys` in `prefs-backup.sh`,
which is what keeps OpenUsage's account email and its ~40 KB of churning usage
snapshots out of the repo. `githooks/pre-commit` is a different check: it
scans staged content for secret patterns and invalid profile entries without
reading the Keychain. A clean run of one says nothing about the other.

The modified Birman English/Russian keyboard bundle lives in
[`keyboard-layouts/`](keyboard-layouts/README.md). `prefs-backup.sh` snapshots
it with the portable input-source preferences; `prefs-restore.sh` installs the
matching bundle before importing those preferences. For just the keyboard:

```bash
./keyboard-layouts.sh backup           # capture installed custom mappings
./keyboard-layouts.sh check            # compare installed and tracked bundles
./keyboard-layouts.sh restore --dry-run
./keyboard-layouts.sh restore          # another Mac, after pulling the repo
```

Log out and back in after installation, then verify both input sources and
typing. Fresh installs use the user Library; updating an existing system-wide
installation may require the human-run sudo command documented in the runbook.

iTerm2 is snapshotted the same way rather than through its own "load
preferences from a custom folder" option — that writes on every quit with no
review step, and this repo is public.

PopClip needs two things, not one. Its settings live in `com.pilotmoon.popclip`
(98 keys); the `-setapp` domain holds only the menu-bar position. Its
extensions are `.popclipext` bundles on disk, not plist entries, so they are
rsynced to `popclip/Extensions/` and restored alongside the domain — without
them you get settings pointing at extensions that aren't installed.

### macOS system settings

Dock, Finder, keyboard, hot corners, trackpad, screenshots. These are
`defaults write`s, not symlinks and not plist snapshots.

```bash
./macos-defaults.sh --dry-run   # show current vs intended, change nothing
./macos-defaults.sh             # apply, then restart Dock/Finder/SystemUIServer
```

56 settings across 10 domains, all read off this machine rather than copied
from a generic "awesome macOS defaults" list — if it's not customised here,
it's not in there. Idempotent. Tap-to-click and key-repeat rates need a logout
to take effect.

### Ollama models

`./ollama-restore.sh` pulls the registry models and recreates the local
`-ctx64k` variants used by the OpenCode/Pi agent setup.

### Project cleanup

Install [Kondo](https://github.com/tbillington/kondo) 0.9 or newer with
`brew install kondo` (also declared in the Brewfile). Homebrew upgrades renew
the dependency alongside the other CLI tools.

```bash
~/projects/clean_projects.sh                     # preview ~/projects
~/projects/clean_projects.sh --older 3M          # preview older projects
~/projects/clean_projects.sh --apply             # choose projects interactively
~/projects/clean_projects.sh --exclude ~/projects/keep-this-project
~/projects/clean_projects.sh ~/projects/demo ~/projects/demo/app
```

The tracked script is `clean_projects.sh` in this repo; the old location is a
symlink. `linkall.sh` creates that link when absent and leaves existing files
or different links for reconciliation. The default root is always
`~/projects`, even when called from another directory. Relative paths resolve
from the calling directory. `--apply` requires terminal input and retains
Kondo's project-by-project prompts. There is no unattended delete-all mode.

Kondo identifies projects by their manifests and deletes their known artifact
directories: for example, Node's `node_modules`, Maven's `target`, and Gradle's
`build` and `.gradle`. It does not check whether artifacts are tracked in Git.
Preview first and use `--exclude` for projects that retain those files;
exclusions protect entire projects, not individual artifacts. The wrapper does
not enable symlink traversal and restricts scanning to the root filesystem.

Kondo 0.9 stops descending after recognizing a project. Pass nested Gradle
modules as additional paths, as in the last example, to include their build
outputs. Its deletion diagnostics are forwarded and cause this wrapper to
fail, even when Kondo itself returns success. Sizes in Kondo's summary are
estimates of file content, not a measurement of reclaimed disk blocks.

Shared caches (`~/.gradle`, `~/.npm`, `~/.cache/uv`) are not scanned by default.
Maintain those separately with Gradle's retention settings, `npm cache verify`,
`npm cache npx ls` / `npm cache npx rm <key>`, and `uv cache prune`.

Run the cleanup checks with `bash scripts/run-tests.sh`. The real Kondo
integration checks use temporary fixtures and require Kondo on PATH.

## The agent bits

### Coding policy

Install the Brewfile and keep a trusted checkout of
[the policy](https://github.com/gAmUssA/coding-policy) on its default branch at
`~/projects/coding-policy`. From this dotfiles checkout run
`uv run --script agents/policy-install.py`. Repeat for a refresh. Review new
commands in Codex with `/hooks` and start a new session.

ACR installs published rules and skills under `~/.local/share/coding-policy/acr`.
The installer links skills into the user directories. The native hooks run the
trusted checkout for Claude Code and Codex only. They also work before the next
policy release. Keep that checkout current. Local configuration backups live
under `~/.local/state/coding-policy`.

In a project with `agents.yaml`, run `acr realize` and `acr check`. Keep the
reviewed `.agents/registry.lock` and `.agents/.gitignore` in Git. Never commit
the local realization cache. Enroll a hosted reviewer separately.

`claude/statusline.sh` is one status line for Claude Code, grok, agy, copilot,
pi, and opencode. A segment is dropped when its field is absent, so a CLI that
sends less than Claude does not render zeros. What it shows, when the payload
has it: model, directory, git branch with a dirty marker, agent and worktree
badges, context-window percentage (green/yellow/red), lines added/removed,
session duration, plan limits (Claude's `rate_limits`, or agy's tightest
`quota` bucket) with a burn-rate warning, dollar cost only when there is no
plan limit, and Copilot premium requests. Claude's prompt cache gets a second
line. Tests pin the clock with `STATUSLINE_NOW`.

`claude/stop-hook.sh` runs on every Claude Code `Stop` event and raises one
macOS banner via `alerter` (iTerm icon on the left, Claude icon on the right).
It does not write a terminal BEL. tmux-agentbar does that, once per window,
when the aggregate status becomes `waiting` or `done`, and tmux marks that
tab with `window-status-bell-style` (`visual-bell` is off, so the whole bar
does not flash).

Two things worth knowing if you're copying the banner onto macOS 26 (Tahoe):

1. **`terminal-notifier` is dead on Tahoe.** It uses the deprecated `NSUserNotification` API and errors with "Unable to post a notification."
   Install `alerter` instead (`brew install alerter`).
   It's a Swift rewrite on `UNUserNotificationCenter` and works inside and outside tmux.
2. **Do not pass `--sender`.** macOS validates the bundle identity of the sender process, and any bundle that isn't `com.apple.Terminal` silently hangs.
   I tested both `com.googlecode.iterm2` and `com.mitchellh.ghostty`; both hang.
   Drop the flag and customize the banner's appearance with `--app-icon` instead.

I wrote a long blog post on the notification rabbit holes, with screenshots.
The `.adoc` is in my writing repo.

## Rex and tmux

Both use `Ctrl-Space` as the prefix. Press `o` after it to search sessions
with previews, pinned projects and zoxide, or `s` for the native picker.
Previews appear when the popup has at least 80 columns. Sesh auto-detects
the multiplexer. In Rex, [register each host](SETUP-NEW-MACHINE.md#rex-server)
to include remote sessions as `session@host`.

- `prefix + u` picks links from the pane and 2,000 lines of scrollback. In Rex,
  `rex open` opens the selected link on the client and forwards localhost.
  Inside a Rex float the picker reads HTTP(S) links from that pane directly.
- `prefix + Enter`, `g` and `y` toggle a shell, Lazygit and Claude respectively.
  Repeat the same chord to hide the running program. Return to the directory
  where you opened it to resume, even if you ran `cd` inside the popup.
  Exiting the program ends it. The local model picker stays on `prefix + a`.
- Rex uses one named floating pane per tool and directory in a session.
  **Restore Minimized Pane** in the command palette finds hidden panes across
  its tabs. Renaming a popup gives it a separate identity. In tmux each
  popup has a detached session, keeping the original `claude-<md5-of-cwd>` names.

### tmux details

- Window names stay the directory basename. The robot glyph on a window that is running an agent is drawn by tmux-agentbar's window-status script, which walks the process tree (claude, copilot, aider, codex, gemini, and others).
- `extended-keys always` plus `terminal-features 'xterm*:extkeys'` makes Shift+Enter work inside tmux, so Claude's "newline in prompt" behavior survives the multiplexer.
- Prefix-free pane and workspace chords are Ctrl+Alt, shared with Rex. Alt belongs to the program in the pane. Change a binding in one, change it in the others, then update `tmux-help.md` and `tmux-shortcuts.md`.

## The ligature trap

If ligatures in iTerm2 are not rendering (`->`, `=>`, `!=` stay as separate characters), the font is almost certainly a pre-v3 Nerd Font "Complete" build.
Those strip ligatures as part of the patching process.
Install `font-iosevka-term-nerd-font` (v3+), quit iTerm2 completely, then run `./fix-iterm-ligatures.sh`.
The script rewrites profile fonts in the plist and flips the ligature toggles.

One footgun: the Regular weight of IosevkaTermNF has no `-Regular` suffix in its PostScript name.
It is just `IosevkaTermNF`.
Other weights ship with suffixes — `IosevkaTermNF-Light`, `IosevkaTermNF-ExtraLight` — so Regular is the exception, and if you hard-code `IosevkaTermNF-Regular` anywhere, the profile silently falls back to Menlo.

## Aliases worth stealing

```zsh
alias yolo='claude --dangerously-skip-permissions'
alias cdev='~/projects/dotfiles/claude-dev.sh'
alias reload!='exec zsh'     # beats `. ~/.zshrc` because it avoids re-registering precmd hooks
alias top='htop'             # htop on macOS does not need sudo
```

## What I do not use

- **oh-my-zsh as a framework.** Migrated to zinit for load time.
  A couple of OMZ snippets (`git`, `docker-compose`, `brew`) still come in lazily via `zinit snippet OMZP::*`.
- **Mackup.** cfprefsd on Sonoma and later replaces symlinked plists, so the snapshot scripts above own app prefs. `linkall.sh` does not install or delete `~/.mackup.cfg`.
- **`~/.claude/settings.local.json` as a global config.** See the Claude Code settings section.
- **Terminal.app.** iTerm2 is still configured, and the workflow is moving to Rex. Ghostty stays installed because a second terminal made the ligature problem diagnosable without restarting iTerm2.
- **Migration Assistant.** A clean install plus the runbook reproduces the environment without the accumulated cruft.

## License

MIT where applicable.
The `iterm2-icons/` `.icns` files are from [jasonlong/iterm2-icons](https://github.com/jasonlong/iterm2-icons) (MIT).
The Claude icon PNG is extracted from the stock Claude.app bundle.
