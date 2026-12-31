# Changelog

## 2026-12-31

- Rex panes with a pending restore skip Powerlevel10k instant prompt so
  the agent can read the terminal. [Check recovery](SETUP-NEW-MACHINE.md#rex-agent-recovery)
  in Hammerspoon or `reconcile-check.sh`. The CLI can save a missing
  Codex record from a verified open chat. See [ADR 0005](docs/adr/0005-rex-agent-recovery.md).

## 2026-12-25

- `secrets exec PROFILES -- COMMAND` runs any command with only the keys you
  name, and `secrets shell PROFILES` opens a console session with them. OpenAI,
  Tavily and Google AI open without a prompt through a read-only service
  account. Each Mac needs [the token stored once](AGENTS.md#secrets). See
  [ADR 0004](docs/adr/0004-unattended-key-access.md).
- The `onepassword-keys` skill teaches agents to use the launcher.
  `linkall.sh` links it and `tavily-search` for Claude Code as well.

## 2026-12-24

- OpenCode uses Inkling 2 Mini with medium reasoning for the main and
  small model. Local oMLX models use the keyless loopback proxy at
  `http://127.0.0.1:18000/v1`. Start the proxy before using these models.

## 2026-12-23

- `reconcile-check.sh` audits Codex hooks. It reports a Rex or moshi hook
  that is missing from `~/.codex/hooks.json` or sits in a slot that
  `config.toml` marks `enabled = false`.

## 2026-12-17

- Limit Tavily searches with repeatable `--domain` filters and match
  phrases with `--exact`. The launcher validates both before opening
  1Password. See [ADR 0003](docs/adr/0003-tavily-search-filters.md).

## 2026-12-16

- Install coding policy through ACR and keep its native session and handoff hooks in dotfiles.

- Preview a redacted screenshot pair before approving two scoped Jev comparisons.

- Shells no longer load a shared Keychain cache. `secrets` launches scoped
  Tavily, Nano Banana and approved Jev operations. Pi resolves Nebius on
  demand. Follow the [migration steps](README.md#moving-off-the-old-cache)
  before removing the old printer credentials.

## 2026-12-15

- AeroSpace is removed, with everything that existed for it: the SketchyBar
  workspace pill and its font, borders, the Hammerspoon HUD, window picker,
  Keynote pause and pill reveal, and the `f18` leader in Karabiner. Right
  Command is still Control. `linkall.sh` removes the links older runs made;
  `brew bundle` never uninstalls, so on a laptop run
  `brew uninstall --cask aerospace font-sketchybar-app-font` and
  `brew uninstall borders sketchybar`, then `brew untap nikitabobko/tap FelixKratz/formulae`.
- Gradle, Maven and Kotlin come from SDKMAN, like Java, and the Homebrew JDKs
  (`temurin@21` and the `openjdk` those formulae pulled in) are gone. On a
  machine that had them, run `sdk install gradle`, `sdk install maven` and
  `sdk install kotlin`, then `brew uninstall gradle maven kotlin bfg` and
  `brew uninstall --cask temurin@21`. `bfg` is dropped; `git filter-repo`
  does its job without a JDK.
- `apache-flink`, `inkscape` and `firefox@developer-edition` are no longer in
  the Brewfile.
- oMLX is no longer a Brewfile formula on daystrom. The desktop app owns the
  server on port 8000, and the formula would have started a second one.

## 2026-12-14

- Rex and tmux share `Ctrl-Space o` for Sesh previews, `s` for the native
  session picker and `u` for links in the current pane. Sesh includes the
  other Macs registered with Rex. Connect each host in the app to switch.
- Repeat `Ctrl-Space Enter`, `g` or `y` to hide and resume a directory's shell,
  Lazygit or Claude. In Rex, **Restore Minimized Pane** finds hidden panes
  across the session's tabs.

## 2026-12-12

- The agent status line installer adds the current Git branch to Codex.
  It keeps existing footer items and leaves an explicitly empty layout disabled.

## 2026-12-11

- AeroSpace, borders and SketchyBar (with its font) are no longer installed on
  the always-on hosts, ds9 and daystrom. The Brewfile skips them there by
  `LocalHostName`, the pattern daystrom's Ollama service already uses, so
  `brew bundle` stops reinstalling them. linkall still links their configs on
  every host: a host-conditional link would make reconcile-check, which reads
  linkall's literal `ln -s` lines, report the skipped links as missing.
- The setup runbook now sets `LocalHostName` before the first `brew bundle`
  on ds9 and daystrom (raised in review). It used to come in step 6, after
  the bundle had already installed the wrong branch, which `brew bundle`
  never undoes. Daystrom's Ollama branch had the same gap.
- `keynote_aerospace.js` skips itself when `aerospace` is missing, as
  `sketchybar_reveal.js` already did. Before, a Keynote launch on a host
  without AeroSpace raised "Cannot pause AeroSpace" every time.

## 2026-12-09

- Hammerspoon moves to Hammerspoon 2 (1.0.0 beta, JavaScript, macOS 27).
  There is no converter, so every module was ported by hand from Lua to
  `hammerspoon/*.js`, linked into `~/.config/Hammerspoon2/`. The Brewfile
  swaps the `hammerspoon` cask for `hammerspoon/tap/hammerspoon2`; linkall
  removes the old `~/.hammerspoon/*.lua` links. Running both apps was
  rejected: two agents menus, two SketchyBar pollers and two Keynote
  controllers fighting over `aerospace enable`.
- AeroSpace bindings now open `hammerspoon2://` URLs, the scheme v2 registers.
- Modules export `start()` and have no load-time side effects, so the tests
  run them under node (Lua is no longer needed for them). `proc.js` wraps
  `hs.task.runAsync`, which rejects on a non-zero exit, back into exit codes,
  and adds a timeout: a hung `rex do` used to leave the agents menu's busy
  flag set forever.
- Found live: Rex's JSON writes an empty Lua table as `{}`. v1's `ipairs`
  walked it as an empty list; JS `for…of` threw on every refresh. All Rex
  lists now go through `list()`, with a test on that shape.
- The Keynote controller serializes its `aerospace enable` calls, since v2's
  calls are async and a launch plus an activation arrive together. The
  restore at reload or quit blocks in `hs.onShutdown`, the one place v2
  still allows synchronous work before tasks are killed. Two races that async
  opened (both raised in review): a reload landing while `enable off` is
  still answering now blocks on that call and restores only an off that took
  effect, not a hand-made pause; and a reply from an AeroSpace that has since
  relaunched is discarded instead of claiming the new process's pause.
- linkall removes the retired `~/.hammerspoon/*.lua` paths only when they are
  links. A regular file there may hold local edits; it is reported and kept,
  and reconcile-check flags it as drift.
- The SketchyBar reveal skips itself when `sketchybar` is not installed,
  instead of failing a task on every edge crossing. Denied Notifications or
  Location grants are logged with the setting to change.
- Rex gains the tmux keys that were still missing: `ctrl+space c`, `1`–`9`,
  `,`, `&`, `[`, `ctrl+k`, plus `?` for Rex's own key hints, `space` for the
  previous pane (Herdr's last_pane) and `shift+a` for View Activity. Layout
  presets, synchronize-panes and resize-to-80 stay tmux-only: Rex has no
  actions for them.
- `ctrl+space a` picks the model first, like tmux's `prefix + a` menu, via
  `rex/scripts/ask-picker.zsh` (fzf). A failed chat keeps the popup open so the
  error is readable; before, the pane closed on the error. Ollama chats there
  don't persist, since tmux's `ai-popup.sh` is tied to tmux sessions.
- `ctrl+space y` runs `claude --continue`, resuming the directory's last
  conversation, close to tmux's per-directory reattach.

## 2026-12-05

- The Hammerspoon agents menu reads Rex instead of tmux. One
  `rex do rex/scripts/agents-list.lua` call per refresh returns every pane,
  its foreground process and the status the agent reports itself (working,
  blocked, done, idle, with its message), replacing three `ps` walks and a
  ppid climb to a tmux tty. Rows are grouped by session; a click runs
  `rex/scripts/agents-focus.lua`, which focuses the pane, switches the Rex
  app to its session (a client action, so Rex's Remote Control must be on)
  and raises Rex. A Sessions submenu jumps to any tab. A status record whose
  owner pid is not the pane's foreground program is ignored as a leftover.
  Copilot reports no status and runs under node; Rex's `script` field names
  it, so no `ps` call is needed. A `ps` lookup was tried first and missed it:
  `hs.json` decodes pids as floats, so the `"81763"` key never matched
  `"81763.0"`. Refresh passes `--autostart=false` so the menu never starts a
  Rex server. tmux agents (phone sessions) are no longer listed.
- herdr is gone. Its live sessions moved to Rex and the binary was
  uninstalled, so `herdr/config.toml`, `herdr-dev.sh` (and the `hdev` alias),
  `herdr-reconnect.py`, `herdr-model-report.sh` and `herdr-plugins/` are
  deleted. `linkall.sh` no longer links herdr's config or installs its plugin
  and agent integrations, and it removes the dangling `~/.config/herdr`
  config link on machines that still have one. `reconcile-check.sh` drops its
  herdr section.
- `claude/settings.json` loses the herdr agent-state and model-report hooks;
  the agent-state script no longer exists, so its SessionStart hook would have
  errored in every new session.
- `claude/stop-hook.sh` no longer stays quiet for herdr's notify plugin, and
  the Hammerspoon agents menu drops its herdr source (it now reads Rex; see
  the entry above).
- `SETUP-NEW-MACHINE.md`: connecting from a phone is now `mosh ds9` → `tmux`
  (or Rex's own pairing) instead of `herdr`. `AGENTS.md`, `README.md` and
  config comments stop describing herdr.

## 2026-12-04

- `SETUP-NEW-MACHINE.md` treats Rex as the multiplexer and herdr as legacy. The
  always-on host step gains network, Screen Sharing, the FileVault versus
  unattended reboot decision, Rex over the tailnet, and a ready checklist. New
  Backups and Disk hygiene sections.
- `AGENTS.md`, `README.md`, the AeroSpace and tmux help, and script comments
  now describe Rex as current and herdr as legacy. `reconcile-check.sh` no
  longer reports drift on a machine without herdr.
- Step 5 links agent-bench's inferd weights to the model drive and adds an
  audit command for weights on the internal disk.

## 2026-11-24

- The benchmark moved to [gAmUssA/agent-bench](https://github.com/gAmUssA/agent-bench), results at
  [gamov.io/agent-bench](https://gamov.io/agent-bench): `agent-bench/`, `bench-results/`,
  `bench-record.sh`, `ollama-*bench*.sh`, the gemma4 sweep scripts and their tests are gone from
  here, and dotfiles keeps only the provider setup. `pi/models.json` gains the `unsloth` 256k
  alias and the `mtplx` provider, and an Inkling model on `omlx`.

## 2026-11-21

- `agent-bench`'s `rec` provider preflight honours `REC_BASE_URL` (default
  `http://127.0.0.1:11500`), and `tests/test_agent_bench_rec.sh` smoke-tests it
  against a loopback stub: closed port and failing `rec auth token` are
  rejected, a stub that requires the bearer key is accepted.

- `agent-bench` gains a `claude` harness (`-h claude -p anthropic opus`) that
  runs `claude -p` on the CLI login and never on an API key, and its report
  keeps earlier rows instead of rebuilding from the last invocation alone.
  Inkling 2 mini, 256k-context variants and an Opus run are recorded in
  `bench-results/agent-m5-max-64gb.md`; `qwen3-coder` is dropped from the pi
  and OpenCode configs.

## 2026-11-06

- The README, `AGENTS.md`, and Claude's auto-mode notes now match the
  machine: `~/.claude/settings.local.json` is not a global settings file,
  Mackup stays retired, and the Stop hook does not ring the tmux bell
  (tmux-agentbar does). `linkall.sh` no longer deletes `~/.mackup.cfg`.

## 2026-11-04

- Pause AeroSpace automatically while Keynote or Keynote Creator Studio is
  running, preventing fullscreen slideshows from disappearing. Restore an
  automation-owned pause when Keynote quits; preserve existing manual pauses.
