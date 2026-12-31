# Hammerspoon 2

This directory is a [Hammerspoon 2](https://github.com/Hammerspoon/Hammerspoon2)
config, in JavaScript. `linkall.sh` links each file into `~/.config/Hammerspoon2/`;
pick that folder when Hammerspoon 2 asks on first launch. `init.js` starts each
module and writes what loaded, or why one failed, to `/tmp/hammerspoon.log`.
Any `.js` change here reloads the config.

| Module | Does |
|---|---|
| `agents.js` | 🤖 menu of coding agents in Rex panes (below) |
| `proc.js` | runs a program and resolves to `{code, stdout, stderr}` |

## Tests and the platform-bound carve-out

The deterministic parts run under node, through `scripts/run-tests.sh`:

- `tests/test_agents_menu.sh`: which pane is an agent, and the menu built from it.
- `tests/test_hammerspoon_helpers.sh`: `proc.js` exit codes.
- `tests/test_linkall_hammerspoon.sh`: linkall links `~/.config/Hammerspoon2`,
  removes retired Lua links without deleting a regular file, and removes the
  links of the retired AeroSpace and SketchyBar modules.

Each module's `start()` drives a macOS GUI through Hammerspoon 2 and falls under
the platform-bound testing carve-out. The Validation section below covers the
agents menu.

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

# Agents menu

`agents.js` puts a 🤖 menu in the menu bar listing every coding agent in a
Rex pane, grouped by session, with the status the agent reports (◐ working,
❗ blocked, ✓ done, · idle) and its message. Clicking an agent jumps to its
pane; clicking a session header, or a tab under **Sessions**, jumps there.

**Check recovery…** runs the [read-only check](../SETUP-NEW-MACHINE.md#rex-agent-recovery)
on demand. It shows counts for each supported agent, including missing and
unconfirmed records. The three-second refresh only updates the agent list.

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
6. With Rex running, click **Check recovery…**. Compare the alert with the
   CLI check on the same Mac. Check again with an unavailable CLI or helper
   in a test configuration. It should report the gap or failure.
