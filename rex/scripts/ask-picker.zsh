#!/bin/zsh -li
# Local-model picker for Rex's `ctrl+space a` popup, in place of tmux's
# `prefix + a` display-menu. Runs in a floating pane; it closes when the chat ends.
#
# oMLX and Flint go through `ask` (zsh_custom/local-models.zsh), which keeps a
# conversation per model. Ollama entries run `ollama run` directly: tmux's
# ai-popup.sh is tied to tmux sessions, so these don't persist between popups.
#
# -li loads .zshrc, which defines `ask`. Escape or ctrl+c in fzf exits 0.
# Test hooks: ASK_PICKER_CHOICE skips fzf; ASK_PICKER_DRY_RUN=1 prints the command.

# No set -u: .zshrc hooks (chruby_auto) read unset variables and flood the pane.

menu() {
  print -r -- $'ask inkling\tInkling 2 Mini, oMLX (default, local)'
  print -r -- $'ask qwen4\tQwen4-35B-A3B, oMLX (quickest)'
  print -r -- $'ask flint\tFlint 1.1, rec'
  print -r -- $'ollama gemma4:26b\tgemma4:26b (3/3, 58 tok/s)'
  print -r -- $'ollama qwen3-coder:30b\tqwen3-coder:30b (3/3, fastest 74 tok/s)'
  print -r -- $'ollama gpt-oss:20b\tgpt-oss:20b (3/3, 128K ctx, reasoning)'
  print -r -- $'ollama gemma4:12b\tgemma4:12b (3/3, small 7.6 GB)'
}

if [[ -n ${ASK_PICKER_CHOICE:-} ]]; then
  choice=$ASK_PICKER_CHOICE
elif ! choice=$(menu | fzf --prompt=' AI chat ❯ ' --with-nth=2.. --delimiter=$'\t' \
    --no-sort --reverse --height=100%); then
  exit 0
fi

cmd=${choice%%$'\t'*}
kind=${cmd%% *} target=${cmd#* }
case $kind in
  ask|ollama) ;;
  *) print -u2 "ask-picker: unknown entry '$choice' — pick a line from the menu"; exit 2 ;;
esac

if [[ ${ASK_PICKER_DRY_RUN:-} == 1 ]]; then
  print -r -- "$kind $target"
else
  if [[ $kind == ask ]]; then
    ask "$target"
  else
    ollama run "$target"
  fi
  rc=$?
  # The popup closes when this exits; hold it so a failure stays readable.
  if (( rc != 0 )); then
    print -u2 "\n$kind $target failed (exit $rc). Press any key to close."
    read -sk1
  fi
  exit $rc
fi
