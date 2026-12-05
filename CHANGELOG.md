# Changelog

## 2026-12-05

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
  the Hammerspoon agents menu lists tmux agents only.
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
