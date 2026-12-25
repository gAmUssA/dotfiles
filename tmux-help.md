# tmux cheat sheet — my config

**Prefix:** `Ctrl-Space`   ·   **Reload config:** `prefix + r`

## Panes (inside one window)
| Key | Action |
|---|---|
| `Ctrl + Alt + h j k l` *(no prefix)* | jump between panes (vim dirs) |
| `prefix + x` | zoom / unzoom (toggle fullscreen) |
| `prefix + \|` | split horizontally |
| `prefix + _` | split vertically |
| `prefix + Ctrl-h/j/l/u` | resize left/down/right/up (10 cells) |
| `prefix + *` | resize pane to 80 cols |
| `prefix + q` | flash pane numbers — press N to jump |
| `prefix + =` | toggle pane sync (type in all panes at once) |
| `prefix + Ctrl-A` | cycle through panes |
| `prefix + t` / `prefix + T` | rename pane / toggle pane-title bar |

## Windows (tabs)
| Key | Action |
|---|---|
| `Ctrl + Alt + p / n` *(no prefix)* | prev / next window |
| `prefix + prefix` (double Ctrl-Space) | toggle last window |
| `prefix + 1..9` | jump directly to window N |
| `prefix + n` / `prefix + p` | next / previous window |
| `prefix + w` | interactive window picker |
| `prefix + f` | find a window by text content |
| `prefix + ,` | rename current window |
| `prefix + &` | kill current window |

## Sessions
| Key | Action |
|---|---|
| `Ctrl + Alt + Shift + P / N` *(no prefix)* | prev / next session |
| `prefix + s` | native session picker |
| `prefix + o` | **Sesh** session picker with previews, pins and zoxide directories |
| `prefix + N` | new session |
| `prefix + $` | rename session |
| `prefix + d` | detach (session keeps running) |

## Popups
| Key | Action |
|---|---|
| `prefix + g` | toggle **lazygit** for this directory |
| `prefix + Enter` | toggle a **scratch shell** for this directory |
| `prefix + y` | toggle **Claude** for this directory |
| `prefix + u` | pick a URL from the pane and 2,000 lines of scrollback (`U` updates plugins) |
| `prefix + a` | **AI chat menu**: Inkling, Qwen4 or Flint through `ask` (pi, read-only tools, a conversation per model and directory), then the older Ollama models. Rex: `ctrl+space a` opens the same picker (fzf; Ollama chats there don't persist). |
| `prefix + ?` | this cheat sheet |

Repeat `g`, `Enter` or `y` with the prefix to hide a popup. The next press
from its original directory brings the same process back. Exit the program
to close it. Rex also has **Restore Minimized Pane** in its command palette.

## Copy / scroll / clear
| Key | Action |
|---|---|
| `prefix + [` | enter copy mode (vi keys, `q` to exit) |
| Mouse wheel | scroll history |
| `prefix + ]` | paste |
| `prefix + Ctrl-k` | clear pane AND history |

## Layouts
| Key | Action |
|---|---|
| `prefix + @` | even-horizontal |
| `prefix + !` | even-vertical |
| `prefix + l` / `prefix + L` | next / prev layout *(remapped from "last window")* |
| `prefix + )` / `prefix + (` | swap pane down / up *(remapped from sessions)* |

## Tab bar reading guide
- ` ·` gray → agent idle
- ` ✶` yellow → agent thinking (spinner animates)
- ` ⏸` red → agent waiting for your input
- ` ✓` green → agent turn finished
- No robot = no agent detected in that window
- `*` = current window  ·  `-` = last  ·  `Z` = zoomed  ·  `!` = bell (attention)

## Shell aliases & commands
| Command | What it does |
|---|---|
| `s` | fuzzy session picker (sesh + fzf) — works inside and outside tmux |
| `cdev [dir]` | spawn project tmux session (claude + shell + tests windows) |
| `yolo` | `claude --dangerously-skip-permissions` |
| `z <dir>` | zoxide jump |

## Gotchas worth remembering
- No binding uses **Alt** any more. Alt chords were swallowed by tmux before
  the pane's program saw them, which made `Alt+↑` unreachable in codex; the
  whole Alt family now belongs to whatever runs in the pane. Everything
  prefix-free sits on **Ctrl+Alt**, the one modifier family terminals and
  desktops leave alone. Rex uses the same pane chords.
- `prefix + l` is **next layout**, NOT "last window". Use `prefix + prefix` to toggle, or `prefix + p` for previous.
- `prefix + (` / `prefix + )` swap **panes**, not sessions. Use Ctrl+Alt+Shift+P/N for sessions.
- Powerline chevrons require IosevkaTermNF or another Nerd Font.

## Notifications & persistence
- Clicking the macOS Claude banner routes to the **specific tmux pane** that fired it (not just "iTerm activated"). The hook captures `$TMUX_PANE` and `$ITERM_SESSION_ID` and uses both to route inside tmux first, then focus the iTerm window/tab/pane.
- After a Mac reboot, opening iTerm auto-launches tmux and restores all sessions/windows/layouts/cwds (`@continuum-boot 'on'`). **Running processes don't auto-resume** — panes come back as fresh shells at the right cwd.
- Continuum saves state every 5 minutes. Manual save/restore: `prefix + Ctrl-s` / `prefix + Ctrl-r`.
