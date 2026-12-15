# Local coding agents on the 64 GB Mac Studio, set up from the agent-bench suite
# results (gamov.io/agent-bench/bench-results/local-engines-suite).
#
#   inkling   pi on Inkling 2 Mini via oMLX: the default agent for unattended work
#   qwen4     pi on Qwen4-35B-A3B via oMLX: shortest wait, but read the diff
#   flint     pi on Flint 1.1 via rec (zsh_custom/flint.zsh): small bounded fixes
#
# One engine holds the GPU at a time. A second engine left running pushed swap
# to 20+ GB during the suite, so each launcher stops the engines it is not using.

OMLX_URL=http://localhost:8000
INKLING_MODEL=Inkling-2-Mini-oQ4e-mtp
QWEN4_MODEL=Qwen4-35B-A3B-oQ4e-mtp

# Stop every local engine except the one named (omlx|rec|mtplx; none stops all).
local-engines-stop() {
  local keep=${1:-none}
  if [[ $keep != mtplx ]]; then pkill -f "mtplx serve"; pkill -f "mtplx\.server"; fi
  if [[ $keep != rec ]] && command -v rec >/dev/null; then rec stop >/dev/null 2>&1; fi
  if [[ $keep != omlx ]]; then
    osascript -e 'quit app "oMLX"' >/dev/null 2>&1
    pkill -f omlx-server
  fi
  return 0
}

# Swap in use, in GB; warns above 12 (healthy runs sat at 6-9).
local-swap() {
  local used
  used=$(sysctl -n vm.swapusage | awk '{gsub("M","",$6); printf "%.1f", $6/1024}')
  echo "swap used: ${used} GB"
  (( used > 12 )) && echo "high: look for a leftover engine (pgrep -fl 'omlx-server|mtplx|rec-mlx')" >&2
  return 0
}

# Open the oMLX menu-bar app if its server is not up, and wait for it.
_omlx-up() {
  curl -sf "$OMLX_URL/v1/models" >/dev/null 2>&1 && return 0
  open -a oMLX || { echo "oMLX is not installed: get the desktop app from github.com/jundot/omlx" >&2; return 1; }
  local i
  for i in {1..60}; do
    curl -sf "$OMLX_URL/v1/models" >/dev/null 2>&1 && return 0
    sleep 1
  done
  echo "oMLX did not answer on $OMLX_URL in 60s" >&2
  return 1
}

_omlx-pi() {
  local model=$1; shift
  local-engines-stop omlx
  _omlx-up || return
  local-swap
  pi --provider omlx --model "$model" "$@"
}

inkling() { _omlx-pi "$INKLING_MODEL" "$@" }
qwen4() { _omlx-pi "$QWEN4_MODEL" "$@" }

# Quick questions in pi: read-only tools (it can open your files, never run or
# change anything), no context files or skills. The conversation continues per
# model and per directory (kept under ~/.local/state/pi-quick). Used by the Rex
# popup (ctrl+space a) and the tmux menu (prefix a). Stops other engines, like
# the launchers above.
#   ask [inkling|qwen4|flint]    default: inkling
ask() {
  local which=${1:-inkling} provider=omlx model dir
  case $which in
    inkling) model=$INKLING_MODEL ;;
    qwen4) model=$QWEN4_MODEL ;;
    flint) provider=rec model=flint ;;
    *) echo "usage: ask [inkling|qwen4|flint]" >&2; return 2 ;;
  esac
  if [[ $provider == rec ]]; then
    local-engines-stop rec
    flint-serve || return
  else
    local-engines-stop omlx
    _omlx-up || return
  fi
  dir=${XDG_STATE_HOME:-$HOME/.local/state}/pi-quick/$which
  mkdir -p "$dir"
  # --no-extensions keeps the popup quick; the shared status line is loaded back explicitly.
  pi --provider "$provider" --model "$model" --session-dir "$dir" -c \
    --tools read,grep,find,ls --no-context-files --no-skills --no-extensions --no-mcp \
    -e "$HOME/.pi/agent/extensions/statusline.ts"
}
