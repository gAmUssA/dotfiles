# Setting up a new Mac (DS9, Daystrom & friends)

Step-by-step to bring a fresh macOS machine up to this environment from the
dotfiles repo. Written for the always-on hosts — **DS9** (home-office Mac mini)
and **Daystrom** (Mac Studio, agents and builds) — but works for any new Mac.

Machines are named from Star Trek, and the class of name encodes the class of
hardware: stations and institutions stay put (`DS9`, `Daystrom`), starships
travel (`Voyager`), small craft attach to a parent (the iPad). Pick the name
**before** step 6 — Tailscale derives its node name from the hostname.

**Rex is the multiplexer.** herdr was retired in December 2026; nothing here
installs or links it any more.

The repo's model, so the steps make sense:

- **`linkall.sh`** — symlinks every config file from the repo into `$HOME`
  (`.zshrc`, `.gitconfig`, `.ssh/config`, ghostty, cmux, **Rex**, sesh,
  Claude Code settings, …).
- **`Brewfile`** — every package/app, installed by `brew bundle`.
- **`prefs-restore.sh`** — GUI app preferences (Bartender, PopClip, iStat, …).
- **`macos-defaults.sh`** — system settings (Dock, Finder, keyboard, …).
- Deliberately **NOT in git**: kube/docker credentials, Apple signing keys
  (see [SETUP-SIGNING-KEYS.md](SETUP-SIGNING-KEYS.md)). Those are per-machine
  on purpose. Claude Code has no per-machine global settings file — see AGENTS.md.

---

## If an agent is driving this setup

An agent can do most of the typing but **cannot finish this alone**, and the
failure mode is quiet: the machine looks configured, and nothing keyboard-
related works. Split the work explicitly.

**The agent must stop and hand back for these.** None can be scripted, and
several need a human physically at the machine:

| Gate | Why it is human-only |
|---|---|
| Any `sudo` | No password on the agent's side. Print the command, let the human run it. |
| Apple ID / iCloud sign-in | Interactive, 2FA |
| 1Password sign-in + *Settings → Developer → Use the SSH agent* | Nothing else creates the agent socket that `~/.1password/agent.sock` (linked by `linkall.sh`) points at, and the tracked `.ssh/config` points every host there |
| `gh auth login` | Browser + device code |
| Rex setup (steps 2–3) | Choose the app installation, review the agent hooks and grant trust in each CLI |
| TCC grants (Accessibility, Input Monitoring, Full Disk Access) | macOS refuses programmatic grants by design |
| `sudo tailscale up` | Prints an auth URL to open |
| Rex Tailscale sign-in (`rex server tailscale login`) | Sign-in link to open |
| Screen Sharing, FileVault, automatic login | System Settings toggles; the last two are a security decision |
| Keyboard layout activation after restore | Log out and back in, then verify EN/RU sources and real typing; the customized bundle itself is restored by script |
| Accepting an SSH host key | The fingerprint must be **compared**, not accepted. See the verification ladder. |
| Deciding what user data to copy | Judgment, and irreversible |

**The agent can run unattended:** steps 1–4 (clone, `brew bundle`,
`linkall.sh`, `macos-defaults.sh`, `prefs-restore.sh`), every verification
command in this file, the repo sweep below, and reporting what it found.

**Order matters** — these gate each other, and skipping ahead produces errors
that read like something else entirely:

1. 1Password SSH agent **before** any push or `ssh <host>`: the clone is public
   HTTPS and needs nothing, but every host in `.ssh/config` goes through the agent.
2. TCC grants **before** claiming the desktop environment works.
3. Hostname set **before** `tailscale up`, or the node name is wrong.

**Report honestly.** `brew bundle` partially failing, a cask needing a password,
a TCC grant not yet made — say so with the output. A setup reported as complete
when a keybinding layer is dead costs more than the setup did. Verify with the
commands in each section rather than assuming a command that exited 0 did what
it claimed.

---

### Scoped 1Password access

The operator signs in to the desktop app and enables **Settings → Developer →
Integrate with 1Password CLI**. This is separate from the SSH agent. Confirm
the launcher is linked at `~/.local/bin/secrets` and run `secrets doctor`
in a new terminal. The doctor checks local wiring only. Use native login for
agent apps.

For unattended agents, the operator stores the service account token in this
Mac's login Keychain with the command in [AGENTS.md](AGENTS.md#secrets). The
token does not sync between Macs. Until it is stored, every profile asks for
approval on screen. Check it with
`secrets exec openai -- sh -c 'echo ${#OPENAI_API_KEY}'`, which prints a length.

See [the migration steps](README.md#moving-off-the-old-cache)
before removing any legacy Keychain data.

## Reconciling a machine that is already set up

DS9 was configured months ago and the repo has moved since. This is **not** the
fresh-install path: on a machine in use, `linkall.sh` is destructive.

It `rm -f`s every path it is about to relink, and it also deletes every
Hammerspoon 1 module link in `~/.hammerspoon` (the Lua config was retired for
Hammerspoon 2) so an old copy cannot keep loading. Anything that drifted from a symlink into a
**regular file** is deleted with no backup and no diff — and tools do convert
them: tmux-assistant-resurrect and Paseo have each done it to
`claude/settings.json`. The local edits in that file are the ones that exist
nowhere else.

### Step 1 — audit before touching anything

```bash
cd ~/projects/dotfiles && git pull --ff-only
./reconcile-check.sh          # read-only; exits 1 if a human decision is needed
```

It reports repo state (behind/ahead/dirty), every expected link as
`OK / REGULAR FILE / REAL DIRECTORY / WRONG TARGET / missing`, and Brewfile
gaps. A `REGULAR FILE` or
`REAL DIRECTORY` line is the dangerous case: it holds changes the repo has
never seen.

This is not hypothetical. Run on the laptop the day it was written, it found
`~/.config/opencode/opencode.json` carrying a `railway` MCP server that existed
in no commit.

### Step 2 — resolve each drift by union, never by choosing a side

For every `REGULAR FILE`, diff it against the repo copy and merge **both**
directions before relinking:

```bash
diff ~/.config/<path> ~/projects/dotfiles/<path>
# fold anything the live file has and the repo lacks INTO the repo, commit it,
# then relink just that one file:
rm -f ~/.config/<path> && ln -s ~/projects/dotfiles/<path> ~/.config/<path>
```

A `REAL DIRECTORY` (`~/.config/rex`, `~/.config/karabiner`) is the same job for a whole tree. For Rex, `linkall.sh`
refuses to touch one and says `skip:`, so move it aside yourself once its
content is in the repo:

```bash
diff -r -x .DS_Store ~/.config/rex ~/projects/dotfiles/rex
# fold the differences into the repo and commit them, then:
mv ~/.config/rex ~/.config/rex.pre-symlink-backup
ln -s ~/projects/dotfiles/rex ~/.config/rex
# in a terminal opened by Rex — only those have `rex` on PATH:
rex config check && rex config reload
```

Overwriting the live file loses local work; overwriting the repo copy loses
every other machine's. For `claude/settings.json` specifically, union the hooks
**as a set** — `AGENTS.md` says the same thing, and says it because the rule was
learned twice.

### Step 3 — only now re-run the scripts

```bash
brew bundle --file=Brewfile     # adds; never removes
sh linkall.sh                   # safe once reconcile-check.sh is clean
sh macos-defaults.sh
```

Two cautions specific to an existing machine:

- **`brew bundle` never uninstalls.** Packages dropped from the Brewfile (Moom,
  for one) stay installed until `brew bundle cleanup` is run deliberately.
  Read its dry run before agreeing to it.
- **`prefs-restore.sh` overwrites live app settings** with the repo's snapshot,
  which may be *older* than what this machine has. On a machine in use, run
  `prefs-backup.sh` first and diff, rather than restoring blind. Quit the app
  first either way — a running app rewrites its plist on quit.

### The agent's part

Audit, diff, report, and propose the union — all read-only or repo-local, so all
safe to do unattended. Do **not** run `linkall.sh`, `prefs-restore.sh`, or
`brew bundle cleanup` on a machine in use until a human has signed off on each
drift the audit found. Reporting "reconciled" after deleting a config that
existed only on that machine is the failure this whole section exists to
prevent.

---

## Migrating from an existing Mac — do NOT use Migration Assistant

This repo exists so a new machine can be **rebuilt**, not copied. Migration
Assistant faithfully reproduces years of accumulated cruft; a clean install plus
steps 0–7 gives the same environment with none of it. Measured on the laptop
before the Daystrom build, of 746 GiB used:

| Category | Size | Migrate? |
|---|---|---|
| `/Applications` | 97 G | **No** — reinstall; most of it is the video rig, not this machine's job |
| `/opt/homebrew` | 26 G | **No** — `brew bundle` rebuilds it exactly (step 2) |
| `/Library` + system caches | 80 G | **No** — regenerates |
| Genuine user data | ~540 G | **Only what the new machine will use** — see below |

### If the old machine stays, copy less

A second machine alongside a live one needs far less than a replacement does.
Daystrom runs agents and builds; it does not need the media libraries, the
Downloads pile, or every repo — the laptop is still there, reachable over
Tailscale, and remains the fallback for anything not copied. Start with the
dotfiles repo and the toolchain, add projects when a task actually needs one,
and let `~/Downloads`, `Music`, `Pictures` and archived talks stay put.

Copy over the tailnet rather than a drive:

```bash
rsync -aP ~/Library/Fonts/ daystrom:~/Library/Fonts/     # after brew bundle
rsync -aP ~/projects/<repo> daystrom:~/projects/
```

### Before decommissioning or erasing a machine

Only when the source machine is going away:

**Sweep every repo for work that exists nowhere else.** This found 60+ repos
with unpushed commits, and three with no remote at all:

```bash
cd ~/projects && for r in $(find . -maxdepth 3 -name .git -type d | sed 's|/.git$||'); do
  dirty=$(git -C "$r" status --porcelain 2>/dev/null | wc -l | tr -d " ")
  unpushed=$(git -C "$r" log --branches --not --remotes --oneline 2>/dev/null | wc -l | tr -d " ")
  remote=$(git -C "$r" remote get-url origin 2>/dev/null || echo NO-REMOTE)
  [ "$dirty" != "0" ] || [ "$unpushed" != "0" ] || [ "$remote" = "NO-REMOTE" ] &&
    printf "%-55s dirty=%-5s unpushed=%-5s %s\n" "$r" "$dirty" "$unpushed" "$remote"
done
```

A repo with `NO-REMOTE` is the dangerous case: nothing is backing it up. Push it
somewhere, or copy the directory off, before the disk is erased. If the
machine is staying, this is hygiene rather than a deadline.

Also check what is genuinely per-machine and therefore nowhere in git:
`~/.kube/config`, `~/.docker/config.json`, `~/.appstoreconnect`,
`~/.claude/settings.local.json` (if it has hooks, they only ever fired from
`~` — port them into the tracked settings), and anything under `~/Downloads` you still want.

### Time Machine local snapshots hide your free space

**Turn Time Machine off before any cleanup or migration:**

```bash
sudo tmutil disable        # re-enable with `sudo tmutil enable` when finished
```

APFS local snapshots pin every block you delete. During the Daystrom prep, ~589
GiB of deletions — a 329 GB runaway clipboard cache, a 97 GB project move, 130
GiB of caches — returned **zero** free space until two hourly snapshots aged
out, at which point it all appeared at once. The cleanup looked broken for an
hour and was not.

The trap inside the trap: `diskutil apfs listSnapshots /` checks the **System**
volume and reports nothing. Your data lives on the Data volume:

```bash
tmutil listlocalsnapshots /                      # the honest answer
diskutil apfs listSnapshots /System/Volumes/Data # ditto, with a Purgeable flag
sudo tmutil deletelocalsnapshots <YYYY-MM-DD-HHMMSS>
```

Related: `du` reports cloned and snapshot-pinned blocks at full size, so a
directory can look enormous while costing almost nothing — and `du` is aliased
in this shell to a tool that rejects `-s`. Use `/usr/bin/du -shx`.

---

## 0. Prerequisites (do these first, they gate everything)

```bash
# Xcode command line tools — provides git
xcode-select --install

# Homebrew (Apple Silicon path assumed: /opt/homebrew)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval "$(/opt/homebrew/bin/brew shellenv)"
```

Sign in to GitHub. The dotfiles repo is **public**, so cloning it needs no auth;
signing in is for pushing. Choose **SSH** at the `gh auth login` prompt:

```bash
brew install gh
gh auth login          # protocol: SSH
```

**1Password SSH agent.** The tracked `.ssh/config` points `IdentityAgent` at
`~/.1password/agent.sock` for every host, so install 1Password and turn the SSH
agent on (Settings → Developer → Use the SSH agent) before relying on SSH. Until
then that socket does not exist. The app only creates the real socket inside
its group container; `~/.1password/agent.sock` is a symlink to it that
`linkall.sh` makes — 1Password does not. This is the primary key path on every machine —
the `ssh-keygen` in step 5 is only for hosts you'd rather key separately.

---

## 1. Clone the repo to the exact expected path

`linkall.sh` hard-codes `~/projects/dotfiles`. Match it or the symlinks break.

```bash
mkdir -p ~/projects
git clone https://github.com/gAmUssA/dotfiles.git ~/projects/dotfiles
cd ~/projects/dotfiles
```

---

## 2. Install everything from the Brewfile

On an always-on host (ds9, daystrom), set its name **first**. The Brewfile
branches on `LocalHostName` (Ollama as a service on daystrom, the app
elsewhere), and `brew bundle` never removes what a wrong name
installed. Step 6 sets the other two names.

```bash
# Always-on hosts only, before the first bundle run:
sudo scutil --set LocalHostName "ds9"        # or "daystrom"

brew bundle --file=~/projects/dotfiles/Brewfile
```

Big list — grab a coffee. This lands the whole toolchain plus **mosh**,
**tailscale**, tmux, sesh, etc.

**Install Rex separately** from [Superlogical](https://www.superlogical.com/rex/docs/installation)
or with [`brew install --cask rex-app`](https://formulae.brew.sh/cask/rex-app).
Keep an existing app installation. The `rex` formula installs the unrelated
Rexify tool. The Brewfile installs the Rex Agent Restore helper.

Its config is tracked in `rex/` (`init.lua` and the `themes/` imported from
iTerm2), and `linkall.sh` links the whole directory in step 3. **Install the
app now, but do not launch it until after step 3.** Rex's first-run setup
can write its own `~/.config/rex`; this machine's `init.lua` opens with "Rex
config migrated from tmux, Herdr, Ghostty and iTerm2". A real directory there
makes `linkall.sh` print `skip:` and leave it alone. If that has already
happened, follow the `REAL DIRECTORY` steps under
[Reconciling a machine that is already set up](#reconciling-a-machine-that-is-already-set-up),
then re-run `linkall.sh`.

Run the `rex` commands below in a terminal opened by Rex. It sets `REX_BLOCK`
and puts its own CLI first on [`PATH`](https://www.superlogical.com/rex/docs/automate/cli#path).
The cask also provides a CLI link in Homebrew's bin directory.

---

## 3. Symlink the config files

```bash
cd ~/projects/dotfiles
sh linkall.sh
```

Safe to re-run — it `rm -f`s each target before re-linking, so no "file exists"
spam and no accidental no-ops. Brings over `.zshrc`, `.gitconfig`, **`.ssh/config`**
(including the `unifi` and `qnap` host blocks), ghostty, cmux, Rex, sesh,
and Claude Code `settings.json`.

Then start a fresh shell (or `exec zsh`) so p10k + plugins load.

If Rex is installed, check the link from any shell, then launch Rex for the
first time:

```bash
ls -l ~/.config/rex            # -> ~/projects/dotfiles/rex, not a directory
open -a "Rex"
```

In a terminal **opened by Rex**, check that
it reads the linked config:

```bash
command -v rex
rex config check               # path, binding count, no errors
rex config reload
```

Agent integration is optional: **Install Rex for Agents** in the command
palette, or `rex skill setup` in that same Rex terminal. It **adds a hook to
`~/.claude/settings.json`**, which is a symlink into this public repo, so run
`rex skill setup --dry-run` first. Afterwards, check
`git -C ~/projects/dotfiles diff claude/settings.json` and
`ls -l ~/.claude/settings.json`, and follow `AGENTS.md`: a portable command
gets tracked, and a `/Users/<name>/...` path does not.

Rex keeps its appearance in the app's preferences, not in `init.lua`: the
font (IosevkaTerm Nerd Font Mono, from the Brewfile's
`font-iosevka-term-nerd-font`), size, light/dark theme choice, the imported
themes, and tab and sidebar layout. Those travel as
`prefs/com.superlogical.rex.plist`, restored by `prefs-restore.sh` in step 4;
**quit Rex before restoring**, or it writes its old values back on quit.
Remote access (tailnet, remote control) is deliberately not in that snapshot:
turn it on per machine in Rex's settings.

Set these by hand if the snapshot does not already carry them. In *Settings →
Terminal → Selection*, turn on **Copy on selection** and **Play animation on
copy**, which flashes the selection to confirm each copy. That covers
copy-on-select with a visible confirmation. `init.lua`
cannot set either one.

---

### Rex agent recovery

The Brewfile installs [Rex Agent Restore](https://github.com/pattont/RexAgentRestore).
Run these steps after installing the agents you use. From a Rex shell,
preview the hooks and the local Lua link first. Omit agents you don't use.
The tracked `.zshrc` already loads the helper on Apple silicon.

```bash
rex-agent-restore install --agents codex,grok,opencode --no-shell --dry-run
rex-agent-restore install --agents codex,grok,opencode --no-shell
rex-agent-restore doctor
```

Approve Rex Agent Restore in Codex's `/hooks`. Review Grok's hook prompt
and reopen OpenCode to load the plugin. Keep Claude Code's native Rex hook.
Never commit local chat records, installer backups or the generated Lua link.

**Before restarting**, use **Check recovery…** in the Hammerspoon agents menu
or run the read-only check below. It requires uv and Python 3.11 or newer.

```bash
cd ~/projects/dotfiles
uv run --no-project --no-python-downloads --python '>=3.11' rex/scripts/recovery.py
```

The counts cover foreground Claude Code, Codex, Grok and OpenCode in local
Rex panes. Exit 0 means all have matching records, 1 means gaps, 2 means the
check could not finish. Use `--json` for counts by source and failure reason.
The check does not start Rex, send keystrokes or verify hook trust.

Codex can defer the resume hook until the first turn in a reopened chat.
If the check reports missing Codex records,
run this from an ordinary Rex shell outside an agent.

```bash
uv run --no-project --no-python-downloads --python '>=3.11' rex/scripts/recovery.py --capture
```

This fills only missing records for an exact `codex resume <UUID>` with one
matching open transcript and project. It leaves native resumes, existing
records, attached threads, ambiguous processes and other agents alone.
Resolve any remaining gaps manually. A record captured from a different
shell cannot track an intentional exit before the next hook runs. If you
close such a chat, run `rex-agent-restore forget` in its now-empty pane.

### Install coding policy

The Brewfile installs ACR. Clone `https://github.com/gAmUssA/coding-policy.git`
into `~/projects/coding-policy` if missing. From `~/projects/dotfiles` run
`uv run --script agents/policy-install.py`. Verify with
`acr check --project "$HOME/.local/share/coding-policy/acr"`. Have the operator
review changed commands with `/hooks` in Codex. Keep the Claude settings link
intact. See [Coding policy](README.md#coding-policy) for project setup.

## 4. System settings + GUI app prefs (optional but nice)

```bash
sh macos-defaults.sh      # Dock, Finder, keyboard, mouse, hot corners
sh prefs-restore.sh       # Bartender, PopClip, iStat Menus, Rex (quit it first), etc.
```

Some Dock/Finder changes need a logout or `killall Dock Finder` to show.

### Keyboard layout — Ilya Birman Typography (EN + RU)

Both English and Russian typing use locally modified **Ilya Birman
Typography** layouts. The installed bundle is snapshotted in
`keyboard-layouts/`; a stock download would lose the modifications. Preserve
the bundle and layout IDs so the saved input-source selection still matches.
Stock 2.0.x downloads contain loose `.keylayout` and `.icns` files; those are
different from this customized bundle and its saved IDs.

```bash
./keyboard-layouts.sh restore --dry-run
./keyboard-layouts.sh restore
./prefs-restore.sh
```

Fresh installs use `~/Library/Keyboard Layouts` without sudo. An existing
installation is updated at its current user/system location and a differing
copy is backed up first. If a system-wide installation needs updating, the
human runs `sudo ./keyboard-layouts.sh restore --system`. Do not install another
copy under the other Library with the same IDs.

**Log out and back in**: macOS indexes new layouts at login. Until then the TIS
API (`TISRegisterInputSource` + `TISEnableInputSource`) can return success without
persisting the sources — observed on Daystrom. After login, verify both layouts
in System Settings → Keyboard → Text Input → Edit…; use `+` to add either one if
needed:

- `English - Ilya Birman Typography`
- `Russian - Ilya Birman Typography`

`prefs-restore.sh` installs the matching bundle before importing the allowlisted
`com.apple.HIToolbox` snapshot. After changing and installing a layout on the
source machine, run `./keyboard-layouts.sh backup`, then review and commit the
bundle and input-source diff. `./keyboard-layouts.sh check` compares the
installed bundle byte-for-byte with the repo. `prefs-backup.sh` also captures
this pair; see [keyboard-layouts/README.md](keyboard-layouts/README.md).
The earlier setup had no committed HIToolbox snapshot, which is why Daystrom
came up with stock input sources; the bundle and selection are now tracked
together. Do not copy the stock download's layout IDs into this snapshot.

The EN/RU switch is **Caps Lock**, remapped to `f19` ("Select previous input
source") in `karabiner/karabiner.json` — in the profile *and* in every
per-device block. That is why Caps Lock is not available as a modifier for
anything else; see `AGENTS.md`.

---

### Fonts — the Brewfile covers the coding ones, not the slide ones

43 font casks are in the Brewfile, including `font-iosevka-term-nerd-font`,
which is what `ghostty/config` actually sets. `brew bundle` restores all of
them.

It does **not** restore the rest of `~/Library/Fonts` — 1,491 files, 4.3 GB,
none of it symlinked or Homebrew-managed. The display faces used in talks live
there: `FinalFrontierOldStyle`, `Lazer84`, `KOMIKAX`, `ADAM.CG PRO`,
`Font Awesome 5/6`, plus Microsoft's `Aptos` and `calibri` that arrive with
Office.

These are **licensed assets, so they are not vendored here** — this repo is
public, and shipping font binaries is redistribution. Back them up instead,
and restore before the first talk:

```bash
# on the old machine
/usr/bin/du -sh ~/Library/Fonts
ditto ~/Library/Fonts /Volumes/<archive>/Fonts-$(date +%F)

# on the new one, after brew bundle has placed the cask fonts
ditto /Volumes/<archive>/Fonts-<date> ~/Library/Fonts
```

`ditto` merges rather than replacing, so it will not disturb what `brew bundle`
already installed. Font Book shows duplicates if both a cask and a hand-copied
version of the same family land — resolve those in Font Book, not by deleting
files, or `brew bundle` will simply put them back.

Worth skipping on the way over: `~/Library/Fonts` also holds X11 leftovers
(`fonts.dir`, `fonts.list`, `fonts.scale`, `encodings.dir`) and a stray `foo`.

---

### Desktop environment — Karabiner, Hammerspoon

Both are in the Brewfile, but each needs a TCC permission grant that no
script can make for you. Skip these and every keybinding is silently dead.

| App | System Settings → Privacy & Security → | Why |
|---|---|---|
| Karabiner-Elements | **Input Monitoring** (both `karabiner_grabber` and `karabiner_observer`) | remapping keys at all |
| Hammerspoon 2 | **Accessibility** | onboarding asks for it; no module here uses it since the AeroSpace HUD and picker went |

Hammerspoon 2 asks for its config folder on first launch: pick
`~/.config/Hammerspoon2`, where `linkall.sh` has already linked `init.js` (run
linkall first). Allow its **Notifications** and **Location** prompts too: the
Wi-Fi join/leave notice needs both, Location only for the network name. A
denied grant is logged to `/tmp/hammerspoon.log` with the setting to change.
Leave its **Launch at login** setting on (onboarding turns it on), or the
agents menu is gone after the next restart; it shows
as "Hammerspoon 2" in System Settings → General → Login Items.
Hammerspoon 1 (`Hammerspoon.app`) is retired; uninstall it if it is still there.

The Hammerspoon agents menu jumps to a Rex pane through a Rex client action,
which needs Rex's **Remote Control** setting (off by default). Without it the
menu still lists agents, and a click shows an alert instead of switching.

Then launch each once so it registers.

The modifier layers, and why each belongs to exactly one owner, are in
`AGENTS.md`. The short version: **Alt** belongs to the program in the pane and
**Ctrl+Alt** to tmux/Rex. Raycast does window snapping; there is no tiling
window manager.

---

## 5. The per-machine bits linkall.sh can't do (don't skip)

These are excluded from git on purpose — set them up by hand on DS9:

**SSH keys come from 1Password, not `ssh-keygen`.** Install the app, sign in,
then enable the agent (Settings → Developer → *Use the SSH agent*) — that
creates the socket in 1Password's group container, and `linkall.sh` links
`~/.1password/agent.sock` (what the tracked `.ssh/config` points every host at)
to it. The first signature pops an approval dialog in 1Password; until someone
clicks it, ssh reports `signing failed ... communication with agent failed`. `linkall.sh` already linked the key list. Verify:

```bash
ls -l ~/.1password/agent.sock                  # socket exists = agent is on
SSH_AUTH_SOCK=~/.1password/agent.sock ssh-add -l   # lists keys from op/ssh-agent.toml
ssh -T git@github.com                          # expect "Hi gAmUssA!"
```

If a key is in the vault but missing from `ssh-add -l`, it is not in
`op/ssh-agent.toml` — add it there and re-check. That file is the allowlist.

**`op` (the CLI) needs two more things than the agent does.** Turn on
*Settings → Developer → Integrate with 1Password CLI*, and give the terminal
(iTerm) **Full Disk Access**. `op` decides whether the integration is on by
reading the app's `settings.json` inside its group container, which macOS's
App Data protection blocks — and `op` reports that as *"No accounts configured"*,
never as a permission error. `op vault list --debug` shows the real
`operation not permitted`. The SSH agent keeps working throughout, which makes
this look like a 1Password problem when it is a TCC one. Found on Daystrom.

Everything else that is genuinely per-machine:

**Local model storage (machines with an external model drive, e.g. Daystrom's
StudioStack).** Models live on the drive, never the internal disk. Use
symlinks, not `OLLAMA_MODELS`: the Ollama menu-bar app does not read shell
env, and a link works for the app, the CLI and MLX tools alike. Do it before
the first `ollama pull`, or move what is already there first:

```bash
V=/Volumes/StudioStack
mkdir -p $V/models/ollama $V/models/huggingface
touch $V/.metadata_never_index            # no Spotlight indexing of weights
tmutil addexclusion $V/models             # keep weights out of Time Machine
ln -sfn $V/models/ollama      ~/.ollama/models
ln -sfn $V/models/huggingface ~/.cache/huggingface   # mlx-lm, HF downloads
```

agent-bench's inferd keeps its weights under `~/.cache`; link those too:

```bash
mkdir -p $V/models/inferd ~/.cache/agent-bench/inferd
ln -sfn $V/models/inferd ~/.cache/agent-bench/inferd/models   # only if not a real directory
```

Audit for weights that landed on the internal disk (`find` does not follow the
links, so anything listed is really local):

```bash
/usr/bin/find ~ /Library /private/var -xdev -type f -size +50M \
  \( -name '*.safetensors' -o -name '*.gguf' -o -name 'sha256-*' \) 2>/dev/null
```

`~/.omlx/cache` also shows up: it is oMLX's SSD state cache, not downloaded
models. Its location is `ssd_cache_dir` in `~/.omlx/settings.json`.

With the drive unplugged the links dangle and Ollama reports no models —
that is the signal, not a bug. Measured on Daystrom (StudioStack + SN850X):
~5.7 GB/s sequential write, so a 20 GB model loads in seconds.

**The Ollama menu-bar app can freeze its own server with a modal window.**
The cask auto-updates, and after an update it shows a welcome window; until
someone dismisses it, `ollama serve` answers nothing — not even
`/api/version` — restarts and `kill -9` do not help, and the server log shows
no error, only that no request ever arrives (the stuck thread sits in
`open()`). On a headless always-on host nobody sees that window. Seen on
Daystrom, where it first looked like qwen3.8 "overthinking" and then like a
permission problem; it was neither. Check the screen (Comet / ARD) first.

So **always-on hosts run the formula as a brew service instead** — no window,
no surprise auto-update (upgrade with `brew upgrade ollama`), starts at login.
The Brewfile picks by hostname (Daystrom today; add DS9 if it serves models).
Switching an existing host: quit the app, `brew uninstall --cask ollama-app`,
`brew bundle` (installs and starts it), models stay where `~/.ollama/models`
points. Two differences to know: it starts at *login*, not boot; and the
service sets `OLLAMA_KV_CACHE_TYPE=q8_0` + flash attention, which on Daystrom
cost ~20% decode speed on muse-glimmer MLX (55 vs 67 tok/s) for less memory.

**oMLX alongside Ollama (Daystrom).** Port 8000, models under
`~/.omlx/models` → `/Volumes/StudioStack/models/omlx` (same link pattern;
download with `hf download <repo> --local-dir`). Three things that are off or
missing by default and each cost real speed:

- **Native kernels:** `qwen35_prefill` must be available for Qwen3.x, or it
  falls back to a slow prefill path. Daystrom now runs the desktop app; the
  Homebrew formula (HEAD `--with-custom-kernel`) was dropped from the Brewfile
  so it cannot start a second server on port 8000.
- **Multi-token prediction:** `mtp_enabled` defaults to false. Set it per model
  in `~/.omlx/model_settings.json` (`{"version":1,"models":{"<id>":
  {"mtp_enabled":true}}}`) with the service stopped, then restart: 25 → 47
  tok/s on Qwen3.8-27B. The first request after a load does not use it.
- **Drive permission:** like Ollama, oMLX's Python needs macOS's Removable
  Volumes grant. Until someone clicks Allow it hangs in `opendir()` on the
  models link, with an empty log.

**Apple signing / App Store Connect API keys** live in `~/.appstoreconnect` and
are backed up as 1Password documents — restore steps, and why the local path
matters, are in [SETUP-SIGNING-KEYS.md](SETUP-SIGNING-KEYS.md):

```bash
op item list --tags appstoreconnect      # what's backed up
```

```bash
# Cluster / registry credentials (never in the repo):
#   ~/.kube/config      — copy from wherever your clusters live
#   ~/.docker/config.json — `docker login` as needed

# Claude Code:
claude          # run once, authenticate.
```

---

## 6. Always-on host (DS9, Daystrom)

For any machine that stays powered and serves sessions to the others — the Mac
mini (`DS9`) and the Mac Studio (`Daystrom`). Skip this on laptops. Substitute
the machine's own name for `ds9` throughout.

### Network

Use Ethernet, and reserve its address on the router **against the Ethernet MAC**,
not the Wi-Fi one. Renew the lease once and check the address did not change.
Never forward SSH or Screen Sharing on the public router.

### Power, SSH and the hostname

```bash
# Survive power loss, never sleep (display may sleep):
sudo pmset -a autorestart 1 sleep 0 displaysleep 10
pmset -g | grep -E "autorestart|^ sleep"     # verify

# Tailscale: install from Brewfile already done; now sign in to the tailnet:
sudo tailscale up
# then rename the machine in the Tailscale admin console (Machines → Edit),
# OR set the hostname BEFORE `tailscale up` and it derives automatically.
# Use the machine's own name — DS9/ds9 here, Daystrom/daystrom on the Studio.
# LocalHostName was already set before brew bundle (step 2); repeating it is harmless:
sudo scutil --set ComputerName "DS9"
sudo scutil --set LocalHostName  "ds9"
sudo scutil --set HostName       "ds9"

# Enable Remote Login (sshd). GUI equivalent: System Settings → General →
# Sharing → Remote Login. The CLI needs Full Disk Access for Terminal on recent
# macOS; if it errors, use the GUI toggle instead.
sudo systemsetup -setremotelogin on
sudo systemsetup -getremotelogin              # expect "Remote Login: On"

# mosh needs its server half present (Brewfile installs it, just confirm):
which mosh-server || brew install mosh
```

Then authorize the key you log in *with*. Run this **from the laptop**, where
the 1Password agent holds the key — it needs password auth for this one
connection, so do it before turning password auth off:

```bash
op item get "DS9 Mac Mini id_ed25519" --fields "public key" \
  | sed 's/[[:space:]]*$/ DS9-Mac-Mini/' \
  | ssh ds9 'umask 077; mkdir -p ~/.ssh; cat >> ~/.ssh/authorized_keys'
```

The `sed` tags the line with a comment. `op` returns the key bare, and an
untagged `authorized_keys` is a wall of anonymous base64 you cannot revoke
selectively later. Always append a comment naming the device.

### Screen Sharing

*System Settings → General → Sharing → Screen Sharing*, for your user only.
Connect by tailnet name, since `.local` is Bonjour and works only on the LAN:

```bash
open 'vnc://ds9.<tailnet>.ts.net'
```

Test it from the client you will travel with, before you need it.

### Decide: does it come back from a reboot unattended?

`pmset autorestart 1` powers the machine back on. It does not log anyone in.
With **FileVault on**, a cold boot waits for someone to unlock it, and automatic
login is unavailable. Pick one deliberately:

| Choice | You get | You give up |
|---|---|---|
| FileVault on | Encrypted disk | Someone must unlock after every power cut |
| FileVault off + automatic login | Unattended recovery, login-session jobs resume | Disk encryption behind your password, and a locked-by-default boot |

```bash
fdesetup status
```

Daystrom, checked 2026-12-04: FileVault on, no automatic login, so it does not
recover unattended.

### Rex server

The Rex server keeps sessions alive without an open client. Turn on remote
access in Rex's settings (step 3), or from a terminal opened by Rex:

```bash
rex server tailscale on --hostname ds9-rex   # one name per machine; the default is "rex"
rex server tailscale login      # sign-in link, if the node is not enrolled yet
rex server status               # shows the https://<node>.<tailnet>.ts.net address
rex server tailscale pair       # QR code for Rex on another device
```

On the client, save it as a host and check it:

```bash
rex hosts add ds9 https://<node>.<tailnet>.ts.net
rex hosts check
rex -S ds9 ls                   # the host's sessions, not the laptop's
```

Pick the host before starting work, or the command runs on the laptop.

### Sesh across hosts

Use Sesh 2.36 or newer on **each** Mac (`sesh --version`, then `brew upgrade sesh`
if needed). Keep the default multiplexer detection so tmux over mosh still works.
The linked `sesh/sesh.toml` enables `all_hosts`. Each server needs its own list
of peers, so register the laptop or other Macs in the reverse direction too.
Keep addresses in Rex's host list, outside the repo.

In the Rex app, check **Settings → Remote Hosts** on each Mac. Add any
missing hosts there, connect them and enable **Settings → General → Client
Info → Remote Control**. A CLI connection alone lets Sesh list and preview
remote sessions. Switching needs the app connected to the destination.
Check both directions
from Rex terminals with `rex hosts check` and `sesh list --running --no-cache`.
Press `Ctrl-Space o` to preview and select a `session@host` entry. From that
session, use the same keys to return. `Ctrl-Space s` is the native picker.

For a remote web server, run `rex open http://localhost:8080` in its Rex
session or pick the printed URL with `Ctrl-Space u`. The browser should open
on the client. Check that `Ctrl-Space Enter` hides and restores the same
shell by comparing `echo $$` before and after.

### Rex server persistence

`rex server tailscale on` is **runtime-only**: a restarted server goes back to
its start flags. Check `rex server status` after any restart or reboot.

The server runs as a per-user launchd job that Rex registers itself, with
nothing in `~/Library/LaunchAgents`. Do not assume it returns after a reboot:
test it (checklist below).

### Verification ladder

Test one hop at a time — a failure three rungs up is unreadable if the bottom
rungs were never checked. Run these **from the laptop**, against a fresh DS9:

Rung 0 first, once per client: DS9's **host key** — its server identity, which
is unrelated to the key you log in with. Print it on DS9, compare from the
laptop, and only then accept:

```bash
# ON DS9:
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub
# FROM THE LAPTOP — must print the same fingerprint:
ssh-keyscan -t ed25519 ds9 2>/dev/null | ssh-keygen -lf -
# match? then connect once and answer yes:
ssh ds9
```

Current DS9 host key: `SHA256:WKhWmCMkSw8uY8a14LDoMzh1OY7tYjnvqga4cxQjDTg`.
Current Daystrom host key: `SHA256:DseJ3XJsaLh7wHms0FvU9qQ1uGBag7xpccqWBc3+S1A`.
It changes only if macOS is reinstalled — a mismatch otherwise is worth stopping
for, not clearing with `ssh-keygen -R ds9`.

For Rex, check rungs 1 and 2 below, then:

```bash
rex hosts check                          # the host is reachable
rex -S ds9 ls                            # its sessions answer
```

Rungs 3 and 4 matter only for phone mosh.

```bash
tailscale status | grep ds9              # 1. on the tailnet at all
ssh ds9 true && echo "ssh ok"            # 2. sshd + 1Password agent + Remote Login
ssh ds9 'command -v mosh-server'         # 3. .zshenv PATH in a NON-interactive shell
mosh ds9 -- true && echo "mosh ok"       # 4. UDP 60000-61000 reachable
```

Rung 3 is the one that actually bites: `ssh ds9 <cmd>` is a non-interactive
shell that reads `.zshenv` and never `.zshrc`, which is why Homebrew must be on
PATH there. If rung 3 fails but an interactive `ssh ds9` finds `mosh-server`,
`.zshenv` is the file to fix.

### Ready checklist

A host is ready when each of these has been **observed**, not just configured:

- [ ] SSH from a different network.
- [ ] Screen Sharing by tailnet name from that network.
- [ ] `rex -S <host> ls` from the laptop; close the client, confirm a running
      task continued, reconnect.
- [ ] A cold boot: note what needs a human, and whether the Rex server returns
      without opening the app.
- [ ] Check recovery before a planned restart. Afterwards confirm the same
      chats in the same panes, including two Codex threads in one project.
      An interactive prompt must accept input. Verify running jobs separately.
- [ ] The first real run of each scheduled job, judged by its output.
- [ ] A finished backup and a restored file (see [Backups](#backups)).
- [ ] Free space checked (see [Disk hygiene](#disk-hygiene)).

---

## 7. Connect from Voyager / phone

**With Rex:** add the host as in step 6, or scan `rex server tailscale pair`
from Rex on the other device. Sessions on the host keep running while no client
is attached.

**Without Rex** (a phone terminal such as Blink or Moshi): Tailscale app →
`mosh ds9` → `tmux` (or `sesh`). The tracked `.ssh/config` has a `ds9` block
pinned to its tailnet IP (`100.124.8.59`), so this works from anywhere on the
tailnet. Mosh survives WiFi drops, sleep, and IP changes, and gives instant
local echo, but keeps no scrollback of its own; tmux supplies it, which is why
you run tmux inside mosh. Use OSC 52 for copy-out.

Mosh needs UDP 60000–61000, which hotel/café NAT routinely blocks — connecting
over the tailnet address sidesteps that and survives DS9 changing networks.

### osewa (Moshi's experimental transport)

[osewa](https://osewa.dev) is a persistent remote terminal from the Moshi
developer: TLS 1.3 with Ed25519 device keys, QUIC with a WebSocket fallback,
all on port 7322 (TCP required, UDP for speed). A host Moshi should reach this
way needs the binary and a server that survives reboots:

```bash
curl -fsSL https://osewa.dev/install.sh | sh   # → ~/.local/bin/osewa; no rc edits
osewa service install                          # launchd user service on :7322
moshi-hook osewa status                        # installed + running: true
```

`--listen` takes one address, so the choice is all interfaces or one. A desktop
that only ever sits on the home LAN (Daystrom, a Mac Studio) keeps the default `:7322`:
LAN plus tailnet. A laptop binds to the tailnet alone —
`osewa service install --listen "$(tailscale ip -4):7322"` — since osewa only
admits enrolled device keys but is new and unaudited, unlike sshd, and has no
business on café Wi-Fi.

There is no pairing step on the host. Picking osewa for the host in the Moshi
app makes the phone enroll its own key over SSH (`moshi-hook osewa enroll`).
From a Mac, `osewa login --service <ssh-host>` does the same for another host,
then `osewa attach <host>`.

### SSH keys, and the iOS exception

On any Mac, keys come from the **1Password SSH agent** — `.ssh/config` points
`IdentityAgent` at its socket and `op/ssh-agent.toml` lists what it offers. Sign
in to 1Password, enable the agent, and DS9 access follows you to a new machine
with nothing to copy.

**iOS has no SSH agent**, so Blink/Moshi cannot pull from 1Password. Copy the
private key out of the 1Password iOS app and paste it into the client's own key
store — the one place a private key legitimately leaves 1Password.

Use a **separate key per iOS device** rather than pasting the Mac's DS9 key:

```bash
# 1. Generate the key straight into 1Password (or use the GUI: New Item → SSH Key):
op item create --category "SSH Key" --title "DS9 iPad Moshi" \
  --vault Private --ssh-generate-key ed25519

# 2. Authorize it on DS9, tagged so it can be revoked by name later:
op item get "DS9 iPad Moshi" --fields "public key" \
  | sed 's/[[:space:]]*$/ DS9-iPad-Moshi/' \
  | ssh ds9 'umask 077; mkdir -p ~/.ssh; cat >> ~/.ssh/authorized_keys'

# 3. Confirm DS9 now lists both keys, by name:
ssh ds9 'ssh-keygen -lf ~/.ssh/authorized_keys'
```

4. On the iPad: 1Password app → the `DS9 iPad Moshi` item → copy the **private
   key** field → paste into Moshi's key store. This is a GUI step; iOS has no
   agent to broker it. Don't route a private key through a desktop terminal to
   get there.
5. Do **not** add it to `op/ssh-agent.toml` — that file is for Macs, and every
   extra key there is another attempt against sshd's `MaxAuthTries` (default 6).

To revoke that iPad later, remove its one line — the Mac key is untouched:

```bash
ssh ds9 "grep -v ' DS9-iPad-Moshi$' ~/.ssh/authorized_keys > ~/.ssh/ak.new && \
         mv ~/.ssh/ak.new ~/.ssh/authorized_keys && \
         ssh-keygen -lf ~/.ssh/authorized_keys"
```

That matches the comment appended in step 2 — which is exactly why the `sed`
is not optional. Then delete the item in 1Password and remove the key from
Moshi.

Losing the iPad then costs one line in `authorized_keys`, and the Mac key is
untouched. Full sequence on iOS: Tailscale connected → Moshi with the imported
key → `mosh ds9` → `tmux`.

This is also why `.zshenv` (not `.zshrc`) carries the PATH: `mosh ds9` starts
`mosh-server` through a non-interactive shell that never reads `.zshrc`.

Detach with `ctrl+space d` (the tracked `.tmux.conf` sets the prefix to
`ctrl+space`); reattach with `tmux attach`. Code lives on DS9; sync between
machines is **git only** — never iCloud/Drive for working trees.

---

## Local inference host (Daystrom, 64 GB)

What a Mac that runs local coding models needs beyond the steps above. Everything here was learned running the
[agent benchmark](https://github.com/gAmUssA/agent-bench) overnight on a Mac Studio M5 Max; the sections say what
was verified and what was not.

### The GPU memory limit (needs `sudo`, so it is a human step)

macOS lets the GPU wire only part of unified memory. The limit is `iogpu.wired_limit_mb`, and `0` means the OS
default:

```bash
sysctl iogpu.wired_limit_mb hw.memsize      # 0 = default; hw.memsize is bytes
sudo sysctl iogpu.wired_limit_mb=54000      # until the next reboot; leaves about 10 GB for macOS on 64 GB
```

Daystrom was found at `0`. A note suggested making it permanent with `/etc/sysctl.d/99-mlx.conf`; that file does
not exist here and macOS does not read that directory, so do not rely on it. A boot-time LaunchDaemon sets it
(**written from the macOS documentation, not yet booted on this machine**: reboot once and re-run the first command
to confirm):

```bash
sudo tee /Library/LaunchDaemons/io.gamov.iogpu-wired-limit.plist >/dev/null <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>io.gamov.iogpu-wired-limit</string>
  <key>ProgramArguments</key><array><string>/usr/sbin/sysctl</string><string>-w</string><string>iogpu.wired_limit_mb=54000</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
EOF
sudo launchctl bootstrap system /Library/LaunchDaemons/io.gamov.iogpu-wired-limit.plist
```

Close big apps before long sessions: a limit this high leaves the rest of macOS little room.

### Engines

One engine at a time (see the next section for why). Installs, as run here:

| Engine | Install | Notes |
|---|---|---|
| oMLX | The desktop app from github.com/jundot/omlx, not Homebrew | A menu-bar app that owns the server; models in `~/.omlx` |
| Splash | `brew install incoai/tap/splash` | Serves only Qwen3.x and Flint, not Qwen4 or Inkling; serve with `splash serve --model <repo> --port 8100` |
| MTPLX | `brew install youssofal/mtplx/mtplx` (a tap) | Native MTP speculative decoding; here it serves Inkling's MTP head on port 8001. 2.13.0 was used; 2.13.3 was available |
| rec | `curl -fsSL https://raw.githubusercontent.com/recursive-oss/rec/main/install.sh \| SHELL=/bin/sh bash`, then `rec update -y` and `rec pull` | Flint; `rec doctor` names the revision. 0.1.3 is the first release that runs Flint 1.1 |
| Junie Local | `/local` inside Junie | Ships its own engine and models under `~/.local/share/junie-local` |

`brew install hf` is not needed: `uvx --from huggingface_hub hf download <repo> [--include "dir/*"]` fetches
weights without installing anything.

### Which agent to start

`zsh_custom/local-models.zsh` holds the launchers, chosen from the
[suite results](https://gamov.io/agent-bench/bench-results/local-engines-suite):

| Command | Runs | Use it for |
|---|---|---|
| `inkling` | pi on Inkling 2 Mini oQ4e, oMLX | The default: passed every hidden test |
| `qwen4` | pi on Qwen4-35B-A3B oQ4e, oMLX | Shortest wait; check its diff, it missed hidden shop tests |
| `flint` | pi on Flint 1.1, rec (`flint.zsh`) | Small bounded fixes; slow when building an app |

`local-swap` prints swap in use (healthy was 6-9 GB) and `local-engines-stop [omlx|rec|mtplx]` stops every engine but
the one named. pi's default model (`~/.pi/agent/settings.json`, not tracked) and opencode's `model` are Inkling on oMLX.
`flint` does not stop other engines: run `local-engines-stop rec` first.

### Models live on the external volume

Weights are tens of GB each; the internal disk fills in a day. On Daystrom they sit on `/Volumes/StudioStack` and are
reached through symlinks, so the volume must be mounted before any engine starts:

```bash
ls -l ~/.local/share/rec/models ~/.local/share/junie-local/models   # both point into /Volumes/StudioStack/models
```

To move a directory: `rsync -a src/ /Volumes/StudioStack/models/<name>/`, compare with `rsync -anc --itemize-changes`
(empty output means identical; `diff -r` chokes on the self-referencing symlinks in `splash-cache`), then replace the
original with a symlink. macOS `rsync` is 2.6.9 and has no `--info`.

### Things that bit during overnight runs

- **A leftover engine is a memory leak.** A Splash engine kept its wired memory after its wrapper was killed, the next
  engine loaded on top, swap reached 29 of 30 GB and a whole repetition measured nothing. Before starting an engine:
  stop the old one, wait for the process to exit, then `pkill -9` what is left. Check with
  `sysctl vm.swapusage; memory_pressure | tail -1`. A run that ends with swap near its total is paging, not computing.
- **`open -a oMLX` does nothing while the menu-bar app is alive.** Killing only `omlx-server` leaves the app with no
  server, and the next `open -a` is a no-op. Quit the app (`osascript -e 'quit app "oMLX"'`, then `pkill -9 -f MacOS/oMLX`
  if it shows a dialog) before starting it again.
- **Deleted model data does not come back as free space** until Time Machine's local snapshots age out. Free space on
  the Data volume was 16 GB after deleting 60 GB of models. `tmutil thinlocalsnapshots / 60000000000 1` released it at
  once (macOS recreates the snapshots itself). See the snapshot section above.
- **Long runs:** wrap them in `caffeinate -ims`, and run any supervisor in a Rex block. Claude Code reaps its own
  background shells when the machine is short of memory, so a watchdog started from a Claude session can vanish exactly
  when it is needed.
- **`du` is aliased** here; use `/usr/bin/du -sk`.

---

## Backups

A configured destination, a finished backup, and a restorable file are three
separate checks:

```bash
tmutil destinationinfo          # a destination exists
tmutil latestbackup             # last finished backup; needs Full Disk Access
```

- Encrypt the destination (*System Settings → General → Time Machine*) and keep
  the password somewhere other than this machine, such as 1Password.
- Restore one file and compare its content. "Preparing" is not a backup.
- Exclude what can be downloaded again, such as model weights (step 5).
- Time Machine does not replace pushing: run the repo sweep above.
- If you ran `sudo tmutil disable` for a cleanup, run `sudo tmutil enable`.

---

## Disk hygiene

Nothing in this repo alerts on a full disk, so check by hand:

```bash
df -h /System/Volumes/Data
/usr/bin/du -xhd1 ~ 2>/dev/null | sort -rh | head -15
```

What filled Daystrom (99% full, late November 2026):

| Where | Cleanup |
|---|---|
| Agent round output: `~/.rex-team` (Rex team rounds), and `.herd/` inside repos left by herdr rounds before it was retired | Delete build intermediates and `.xcresult` bundles; keep reports you still need. `.herd/` has no further use |
| `~/Library/Developer/CoreSimulator/Devices` | `xcrun simctl delete unavailable`, then delete unused clones by ID |
| `~/Library/Developer/Xcode/DerivedData` | Safe to delete; it rebuilds |
| `~/.worktrees` | `git worktree remove`, after the checks below |
| `~/Downloads`, model caches | Judgment; look first |

For project build artifacts, `./clean_projects.sh` previews and `--apply` asks.

Age alone does not show that a worktree or scratch directory is abandoned. Check
for uncommitted and unpushed work, and for a running agent using it. Never sweep
a shared temp directory with one `rm -rf`.

If free space does not rise after a delete, local snapshots may be holding the
blocks: see [Time Machine local snapshots](#time-machine-local-snapshots-hide-your-free-space).

---

## Quick reference — the whole thing on a truly fresh Mac

```bash
xcode-select --install
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval "$(/opt/homebrew/bin/brew shellenv)"
brew install gh && gh auth login          # pick SSH
mkdir -p ~/projects && git clone https://github.com/gAmUssA/dotfiles.git ~/projects/dotfiles
cd ~/projects/dotfiles
# ds9 / daystrom only: the Brewfile branches on this name, so set it first
sudo scutil --set LocalHostName "ds9"     # or "daystrom"
brew bundle --file=Brewfile
sh linkall.sh
sh macos-defaults.sh && sh prefs-restore.sh
exec zsh
```

Then the parts no script can do, in this order:

1. **1Password** — sign in, enable the SSH agent (Settings → Developer).
2. **Rex** — install the app separately (step 2) and launch it only after
   `linkall.sh`. Enable Remote Control for menu jumps, then
   [set up agent recovery](#rex-agent-recovery).
3. **TCC grants** — Accessibility for Hammerspoon 2, Input
   Monitoring for both Karabiner binaries. Nothing keyboard-related works until
   these are set. Point Hammerspoon 2's onboarding at `~/.config/Hammerspoon2`.
4. **Ilya Birman keyboard layout** — the custom bundle is restored by
   `prefs-restore.sh`; log out and back in, then verify both EN/RU sources.
5. **Always-on host only** (step 6) — Ethernet reservation, hostname,
   `tailscale up`, Remote Login, Screen Sharing, `pmset`, the FileVault
   decision, Rex over the tailnet, authorize the login key from the laptop, then
   walk the ready checklist.

And if you are migrating rather than starting clean, read the top of this file
first — `sudo tmutil disable`, and sweep for unpushed repos before erasing
anything.
