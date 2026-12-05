# Keynote and AeroSpace

`keynote_aerospace.lua` pauses AeroSpace while Keynote is running, including
editing and time spent in other apps. Quit Keynote with Command-Q to restore
AeroSpace. Closing its document window alone does not quit Keynote.
Both Keynote Creator Studio (`com.apple.Keynote`) and standalone Keynote
(`com.apple.iWork.Keynote`) are recognized.

This avoids [AeroSpace #804](https://github.com/nikitabobko/AeroSpace/issues/804),
which can hide a Keynote slideshow as soon as it starts. A floating-window rule
does not avoid the bug. Launch/quit detection avoids relying on a fullscreen
event that may arrive after AeroSpace has already interfered.

The module restores AeroSpace only when its own pause command succeeded.
An existing manual pause is preserved. Normal Hammerspoon reloads and quits
restore an owned pause; loading again pauses for an already-running Keynote.
If Hammerspoon crashes or is force-quit while it owns the pause, restore manually
with `aerospace enable on`. Errors appear in Hammerspoon Console and an alert.

## Validation

Run `bash tests/test_keynote_aerospace.sh` from the repository root for the
controller's process-boundary tests (Lua, installed through the Brewfile).
The Hammerspoon app watcher, shutdown callback and real slideshow are covered
by the platform-bound testing carve-out: they need a macOS GUI session with
Hammerspoon Accessibility access. Validate those as follows:

1. With AeroSpace enabled, open Keynote. Expect the pause alert and AeroSpace's
   menu to show it is disabled. Start a fullscreen slideshow; it must stay up.
2. Switch apps while Keynote remains open. AeroSpace must remain paused.
3. Reload Hammerspoon with Keynote open. AeroSpace must end paused. Quit Keynote;
   expect the resume alert and working AeroSpace workspace shortcuts.
4. Run `aerospace enable off` before opening Keynote. Quit Keynote; AeroSpace must
   remain disabled. Restore it with `aerospace enable on` after this check.

`linkall.sh` installs the module's symlink on new machines. On an existing
machine, create only the missing `~/.hammerspoon/keynote_aerospace.lua` symlink
to this module, then reload Hammerspoon; a full relink is unnecessary.

# Agents menu

`agents.lua` puts a 🤖 menu in the menu bar listing every coding agent in a
Rex pane, grouped by session, with the status the agent reports (◐ working,
❗ blocked, ✓ done, · idle) and its message. Clicking an agent jumps to its
pane; clicking a session header, or a tab under **Sessions**, jumps there.

It reads Rex through two scripts in `rex/scripts/` (linked with the rest of
`rex/` to `~/.config/rex`), each run with `rex do`:

- `agents-list.lua` returns every terminal pane's foreground process, status
  records and title in one call. Try it by hand with
  `rex do ~/.config/rex/scripts/agents-list.lua --json`.
- `agents-focus.lua session_id=… block_id=…` focuses the pane and switches
  the Rex app to its session. That switch is a client action, so Rex's
  **Remote Control** setting must be on.

## Validation

Run `bash tests/test_agents_menu.sh` for the tests that decide which pane is an
agent and build the menu. The Rex scripts and the Hammerspoon glue fall under
the platform-bound testing carve-out: they need a running Rex server and app
and a macOS GUI session. Validate them as follows:

1. With agents running in two Rex sessions, open the menu. Each agent appears
   under its session with its status icon; the title counts them and shows ❗
   while any agent is blocked.
2. Click an agent in a session other than the one on screen. Rex comes to the
   front showing that session, with the agent's tab active and its pane
   focused.
3. Under **Sessions**, pick a tab. Rex switches to it.
4. Turn off Remote Control in Rex and click an agent. Expect an alert naming
   the refusal, and no switch. Turn it back on.
5. Quit the Rex server (only on a machine where nothing is running in it).
   The menu shows "Rex: …" instead of agents, and no server starts.
