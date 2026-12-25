# Drop keys inherited from older terminals and persistent Rex/tmux servers.
# Keep in sync with op/profiles.json. Never contact a secret store at startup.
# `secrets exec` and `secrets shell` name the keys they loaded in SECRETS_KEEP.
for __key in GOOGLE_AI_API_KEY CONFLUENT_CLOUD_API_KEY CONFLUENT_CLOUD_API_SECRET \
  TAVILY_API_KEY ANTHROPIC_API_KEY OPENAI_API_KEY XAI_API_KEY EXA_API_KEY \
  TYPESAFE_API_KEY NEBIUS_API_KEY FIREWORKS_API_KEY OPENROUTER_API_KEY \
  BAMBU_X2D_ACCESS_CODE BAMBU_A1MINI_ACCESS_CODE; do
  [[ " ${SECRETS_KEEP:-} " == *" $__key "* ]] || unset "$__key"
done
unset __key

# Read by every zsh, including non-interactive SSH exec sessions (which skip
# .zshrc). Keeps Homebrew tools — notably mosh-server for incoming mosh
# connections — on PATH when there's no login shell to run path_helper.
#
# ~/.local/bin is here for the same reason: curl-installed tools land there
# (claude, osewa), and a remote `ssh -T` exec session never reads .zshrc. The
# .zshrc copy of this line only covers interactive shells. `typeset -U path`
# in .zshrc dedupes the overlap.
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"

# mosh-server refuses to start without a UTF-8 locale; SSH exec sessions have
# none unless the client forwards LANG. Fall back without clobbering a
# client-supplied value.
: "${LANG:=en_US.UTF-8}"
export LANG

# Per-machine OpenCode overrides (e.g. a default model only this machine
# serves, like oMLX on Daystrom). opencode.json is tracked and shared, so a
# machine-specific default would break every other machine; OpenCode merges
# OPENCODE_CONFIG on top of it instead. The file is untracked and optional.
[[ -r ~/.config/opencode/opencode.local.json ]] && export OPENCODE_CONFIG=~/.config/opencode/opencode.local.json
