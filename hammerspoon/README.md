# Hammerspoon 2

This directory is a [Hammerspoon 2](https://github.com/Hammerspoon/Hammerspoon2)
config, in JavaScript. `linkall.sh` links each file into `~/.config/Hammerspoon2/`;
pick that folder when Hammerspoon 2 asks on first launch. `init.js` starts each
module and writes what loaded, or why one failed, to `/tmp/hammerspoon.log`.
Any `.js` change here reloads the config.

| Module | Does |
|---|---|
| `agents.js` | 🤖 menu of coding agents in Rex panes (below) |
| `keynote_aerospace.js` | pauses AeroSpace while Keynote runs (below) |
| `aerospace_hud.js` | names the AeroSpace command that just ran (`hammerspoon2://aerospace-hud`) |
| `aerospace_windows.js` | fuzzy picker over every AeroSpace window (`hammerspoon2://aerospace-windows`) |
| `sketchybar_reveal.js` | shows the SketchyBar pill while the pointer is at the bottom edge |
| `proc.js` | runs a program and resolves to `{code, stdout, stderr}` |

## Tests and the platform-bound carve-out

The deterministic parts run under node, through `scripts/run-tests.sh`:

- `tests/test_agents_menu.sh`: which pane is an agent, and the menu built from it.
- `tests/test_keynote_aerospace.sh`: the pause/restore controller.
- `tests/test_hammerspoon_helpers.sh`: `proc.js` exit codes, the window
  picker's rows, and the SketchyBar reveal's poll step.
- `tests/test_linkall_hammerspoon.sh`: linkall links `~/.config/Hammerspoon2`
  and removes retired Lua links without deleting a regular file.

Each module's `start()` drives a macOS GUI through Hammerspoon 2 and falls under
the platform-bound testing carve-out. The Validation sections below cover the
agents menu and the Keynote pause. For the HUD, run
`open -g "hammerspoon2://aerospace-hud?msg=Focus%20left&key=Hyper%2Bh"`: a
dark rounded panel with both lines appears for about a second on the screen
under the pointer. For the picker, press AERO mode + `w` with AeroSpace
running: every window is listed, and choosing one focuses it.

Type-check the modules against the API of the installed version before a
change, with TypeScript from any scratch directory:

```bash
tsc --allowJs --checkJs --noEmit --target es2022 --lib es2022 \
  "/Applications/Hammerspoon 2.app/Contents/Resources/hammerspoon.d.ts" \
  shim.d.ts ~/projects/dotfiles/hammerspoon/*.js
```

where `shim.d.ts` declares `module` and `require`
(`declare var module: {exports: any}; declare function require(p: string): any;`).

`hs2` (the CLI) evaluates JavaScript in the running config, for example
`echo 'require("./agents.js").menu.title' | hs2 --no-prompt`.

# Keynote and AeroSpace

`keynote_aerospace.js` pauses AeroSpace while Keynote is running, including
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
restore an owned pause (synchronously, in `hs.onShutdown`); loading again pauses for an already-running Keynote.
If Hammerspoon crashes or is force-quit while it owns the pause, restore manually
with `aerospace enable on`. Errors appear in Hammerspoon Console and an alert.
Where AeroSpace is not installed (ds9, daystrom) the module logs one warning
and does not start, so a Keynote launch there raises no alert.

## Validation

Run `bash tests/test_keynote_aerospace.sh` from the repository root for the
controller's process-boundary tests (node, installed through the Brewfile).
The Hammerspoon app watcher, shutdown callback and real slideshow are covered
by the platform-bound testing carve-out: they need a macOS GUI session with
Hammerspoon 2 Accessibility access. Validate those as follows:

1. With AeroSpace enabled, open Keynote. Expect the pause alert and AeroSpace's
   menu to show it is disabled. Start a fullscreen slideshow; it must stay up.
2. Switch apps while Keynote remains open. AeroSpace must remain paused.
3. Reload Hammerspoon with Keynote open. AeroSpace must end paused. Quit Keynote;
   expect the resume alert and working AeroSpace workspace shortcuts.
4. Run `aerospace enable off` before opening Keynote. Quit Keynote; AeroSpace must
   remain disabled. Restore it with `aerospace enable on` after this check.

`linkall.sh` installs the module's symlink on new machines.

# Agents menu

`agents.js` puts a 🤖 menu in the menu bar listing every coding agent in a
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
agent and build the menu. The Rex scripts (Rex Lua, run by the Rex server) and
the Hammerspoon glue fall under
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
