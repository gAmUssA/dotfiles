
# Kiro CLI pre block. Keep at the top of this file.
# Disabled: Kiro's figterm wrapper re-sourced the shell and leaked harmony
# channel tokens as "(eval):201: unmatched '" at startup. Rarely used — re-enable
# by uncommenting both this and the post block at the bottom.
# [[ -f "${HOME}/Library/Application Support/kiro-cli/shell/zshrc.pre.zsh" ]] && builtin source "${HOME}/Library/Application Support/kiro-cli/shell/zshrc.pre.zsh"

# OPENSPEC:START
# OpenSpec shell completions configuration
# NOTE: compinit is intentionally NOT called here — it runs once later in this
# file, after all fpath additions (zinit plugins, .zfunc, brew site-functions).
# If OpenSpec's installer re-adds `compinit` here, delete it again.
fpath=("$HOME/.zsh/completions" $fpath)
# OPENSPEC:END

# profile zsh startup
# zmodload zsh/zprof

# Rex Agent Restore runs at the first prompt, while instant prompt still
# redirects stdin to /dev/null and captures the application's output.
_rex_restore_dir=${REX_AGENT_RESTORE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/rex-agent-restore}
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" &&
      ( -z ${REX_BLOCK:-} || ! -f "$_rex_restore_dir/panes/${REX_BLOCK#block:}.json" ) ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi
unset _rex_restore_dir

# NOTE: do NOT export TERM here — the terminal sets it (Ghostty: xterm-ghostty)
# and tmux owns it inside sessions (tmux-256color). Forcing xterm-256color broke
# .tmux.conf's xterm-ghostty terminal-overrides and capability detection in tmux.

# Keep PATH/fpath entries unique even when .zshrc is re-sourced (exec zsh, reload!)
typeset -U path PATH fpath FPATH

export LANG=en_US.UTF-8

export EDITOR='micro'

# history
export HISTFILE=~/.zsh_history # Where it gets saved
export HISTSIZE=10000
export SAVEHIST=10000
# Note: HISTCONTROL is a bash variable; zsh uses hist_ignore_space / hist_ignore_dups below.
setopt append_history # Don't overwrite, append!
setopt inc_append_history # Write after each command (save entries as soon as entered)
setopt hist_expire_dups_first # Expire duplicate entries first when trimming history.
setopt hist_fcntl_lock # use OS file locking
setopt hist_ignore_all_dups # Delete old recorded entry if new entry is a duplicate.
setopt hist_lex_words # better word splitting, but more CPU heavy
setopt hist_reduce_blanks # Remove superfluous blanks before recording entry.
setopt hist_save_no_dups # Don't write duplicate entries in the history file.
setopt share_history # share history between multiple shells
setopt hist_ignore_space # Don't record an entry starting with a space.
setopt auto_cd # cd by typing directory name if it's not a command
#setopt correct_all # autocorrect commands
setopt auto_list # automatically list choices on ambiguous completion
setopt auto_menu # automatically use menu completion
setopt always_to_end # move cursor to end if word had one match

# Brew
export BREW_HOME=/opt/homebrew
export PATH="$BREW_HOME/bin:$BREW_HOME/sbin:$PATH"

# GNU make
export PATH="/opt/homebrew/opt/make/libexec/gnubin:$PATH"

# (Removed DISABLE_UPDATE_PROMPT — Oh-My-Zsh var, no effect under zinit)

# Base16 Shell
BASE16_SHELL="$HOME/.config/base16-shell/"
[ -n "$PS1" ] && \
    [ -s "$BASE16_SHELL/profile_helper.sh" ] && \
        eval "$("$BASE16_SHELL/profile_helper.sh")"

# dircolors: cache the eval output; regenerate only if ~/.dircolors changes
if [[ -e ~/.dircolors ]]; then
    __dc_cache="${XDG_CACHE_HOME:-$HOME/.cache}/dircolors.zsh"
    if [[ ! -s $__dc_cache || ~/.dircolors -nt $__dc_cache ]]; then
        mkdir -p "${__dc_cache:h}"
        gdircolors -b ~/.dircolors > "$__dc_cache"
    fi
    source "$__dc_cache"
    unset __dc_cache
fi

# tmux (let .tmux.conf own default-terminal; no TERM override needed)
alias tmux="tmux -u"

# chruby (guarded: skip cleanly on machines without it; (N) glob so an empty
# ~/.rbenv/versions doesn't abort startup with "no matches found")
if [[ -f "$BREW_HOME/opt/chruby/share/chruby/chruby.sh" ]]; then
    source "$BREW_HOME/opt/chruby/share/chruby/chruby.sh"
    source "$BREW_HOME/opt/chruby/share/chruby/auto.sh"
    RUBIES+=(~/.rbenv/versions/*(N))
fi

# Go development (Go detects GOROOT automatically since 1.10; don't pin it)
export GOPATH="${HOME}/.go"
export PATH="$PATH:${GOPATH}/bin"

test -d "${GOPATH}" || mkdir -p "${GOPATH}/src/github.com"

# ===== ZINIT INITIALIZATION =====
# Set the directory we want to store zinit and plugins
ZINIT_HOME="${XDG_DATA_HOME:-${HOME}/.local/share}/zinit/zinit.git"

# Download Zinit, if it's not there yet
if [ ! -d "$ZINIT_HOME" ]; then
   mkdir -p "$(dirname $ZINIT_HOME)"
   git clone https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
fi

# Source/Load zinit
source "${ZINIT_HOME}/zinit.zsh"

# ===== ESSENTIAL PLUGINS (loaded immediately) =====
# Theme - load first for instant prompt
zinit ice depth=1; zinit light romkatv/powerlevel10k

# Core functionality
zinit light "zsh-users/zsh-autosuggestions"
zinit light "zsh-users/zsh-syntax-highlighting"
zinit light "zsh-users/zsh-history-substring-search"

# Auto suggestions config
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_USE_ASYNC=true

# History substring search bindings
bindkey "^[[A" history-substring-search-up
bindkey "^[[B" history-substring-search-down

# ===== LAZY LOADED PLUGINS =====
# Oh-my-zsh plugins (from backup config)
# Note: kubectl, helm, docker, github completions are managed by install-completions.sh
zinit ice wait'1' lucid; zinit snippet OMZP::git
zinit ice wait'1' lucid; zinit snippet OMZP::git-extras
zinit ice wait'1' lucid; zinit snippet OMZP::rake
zinit ice wait'1' lucid; zinit snippet OMZP::gitignore
zinit ice wait'1' lucid; zinit snippet OMZP::docker-compose
zinit ice wait'1' lucid; zinit snippet OMZP::brew
zinit ice wait'1' lucid; zinit snippet OMZP::gem
zinit ice wait'1' lucid; zinit snippet OMZP::gradle

# Better npm completion
zinit ice wait'1' lucid; zinit light "lukechilds/zsh-better-npm-completion"

# Alias tips
zinit ice wait'1' lucid; zinit light "djui/alias-tips"

# thefuck — cached plain-alias mode (pipx-installed via linkall.sh).
# Instant mode was dropped: it cost ~1.5s per shell — ~700ms of Python spin-up
# for the eval, plus its script(1) wrapper spawning an inner zsh that sources
# .zshrc a second time. Plain `thefuck --alias` output is static per version,
# so cache it like dircolors; regenerate when the thefuck shim changes.
if command -v thefuck >/dev/null 2>&1; then
  __tf_cache="${XDG_CACHE_HOME:-$HOME/.cache}/thefuck-alias.zsh"
  if [[ ! -s $__tf_cache || "$(command -v thefuck)" -nt $__tf_cache ]]; then
    mkdir -p "${__tf_cache:h}"
    thefuck --alias > "$__tf_cache"
  fi
  source "$__tf_cache"
  unset __tf_cache

  # Esc Esc to correct the previous command. `thefuck --alias` only defines the
  # `fuck` function — it does NOT bind a key. This ZLE widget is the optional
  # double-escape shortcut from thefuck's README; without it, Esc Esc is a no-op.
  fuck-command-line() {
    local FUCK="$(THEFUCK_REQUIRE_CONFIRMATION=1 thefuck $(fc -ln -1 | tail -n 1) 2>/dev/null)"
    [[ -n $FUCK ]] && BUFFER="$FUCK" && zle end-of-line
  }
  zle -N fuck-command-line
  bindkey '\e\e' fuck-command-line
fi

# Load all *.zsh files in zsh_custom/ (aliases, setopts, java env, color_maven, etc.).
# Glob qualifier (N) makes the loop a no-op if no matches; the `*.zsh.bak` files
# are skipped automatically since they don't end in `.zsh`. Drop a new `*.zsh`
# in there and it gets picked up on next shell start.
for f in ~/projects/dotfiles/zsh_custom/*.zsh(N); do
  source "$f"
done
unset f

# fzf configuration
export FZF_DEFAULT_OPTS="
  --bind 'ctrl-f:page-down,ctrl-b:page-up,ctrl-o:execute(code {})+abort'
  --color fg:102,bg:233,hl:65,fg+:15,bg+:234,hl+:108
  --color info:108,prompt:109,spinner:108,pointer:168,marker:168
"

# Ctrl-R history, Ctrl-T files, Alt-C cd. `fzf --zsh` (fzf >= 0.48) prints the
# bindings itself; ~/.fzf.zsh only exists after fzf's separate install script,
# which a rebuilt machine never runs — so Ctrl-R silently stayed zsh's own.
command -v fzf >/dev/null && source <(fzf --zsh)

# ===== LAZY LOADED HEAVY SERVICES =====
# Lazy load GCP SDK. NOTE: per-shell laziness via unfunction — the old version
# used a persistent ~/.gcp_loaded marker file, which made this a permanent no-op
# after the first run ever (SDK path/completions never loaded in new shells).
gcloud() {
    unfunction gcloud
    local sdk="$BREW_HOME/Caskroom/google-cloud-sdk/latest/google-cloud-sdk"
    [[ -f "$sdk/path.zsh.inc" ]] && source "$sdk/path.zsh.inc"
    [[ -f "$sdk/completion.zsh.inc" ]] && source "$sdk/completion.zsh.inc"
    export USE_GKE_GCLOUD_AUTH_PLUGIN=True
    command gcloud "$@"
}

# SDKMAN: skip the 2.65s shell init by pointing PATH/JAVA_HOME at the `current`
# symlinks directly (which is what `sdk use` flips anyway). `sdk` command itself
# stays lazy — pays the init cost only when you actually run `sdk install/use/list`.
export SDKMAN_DIR="$HOME/.sdkman"
export JAVA_HOME="$SDKMAN_DIR/candidates/java/current"
export GRADLE_HOME="$SDKMAN_DIR/candidates/gradle/current"
# Maven and Kotlin come from SDKMAN too: the Homebrew formulae pull in a second JDK.
path=("$JAVA_HOME/bin" "$GRADLE_HOME/bin" "$SDKMAN_DIR/candidates/maven/current/bin" "$SDKMAN_DIR/candidates/kotlin/current/bin" $path)
unalias gradle 2>/dev/null  # OMZ gradle plugin may set an alias; we want the binary
sdk() {
    unset -f sdk
    [[ -s "$SDKMAN_DIR/bin/sdkman-init.sh" ]] && source "$SDKMAN_DIR/bin/sdkman-init.sh"
    sdk "$@"
}

# Lazy load NVM for faster startup
export NVM_DIR="$HOME/.nvm"
nvm() {
    unset -f nvm
    [ -s "/opt/homebrew/opt/nvm/nvm.sh" ] && \. "/opt/homebrew/opt/nvm/nvm.sh"
    [ -s "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm" ] && \. "/opt/homebrew/opt/nvm/etc/bash_completion.d/nvm"
    nvm "$@"
}

# Kubernetes functions
function get_cluster_short() {
  echo "$1" | cut -d . -f1
}

function get_namespace_upper() {
    echo "$1" | tr '[:lower:]' '[:upper:]'
}

KUBE_PS1_BINARY=kubectl
KUBE_PS1_SYMBOL_USE_IMG=true

export PATH="${PATH}:${HOME}/.krew/bin"

# Kubernetes toggle function
function kube-toggle() {
  if (( ${+POWERLEVEL9K_KUBECONTEXT_SHOW_ON_COMMAND} )); then
    unset POWERLEVEL9K_KUBECONTEXT_SHOW_ON_COMMAND
  else
    POWERLEVEL9K_KUBECONTEXT_SHOW_ON_COMMAND='kubectl|helm|kubens|kubectx|oc|istioctl|kogito|k9s|helmfile'
  fi
  p10k reload
  if zle; then
    zle push-input
    zle accept-line
  fi
}

unalias gm 2>/dev/null || true

# Completion paths — all fpath additions must happen BEFORE compinit
fpath+=~/.zfunc
fpath=($HOME/.zsh/gradle-completion $fpath)

# grok CLI (moved here from the installer-appended block at the bottom of the
# file, which added fpath AFTER compinit and ran a duplicate `compinit -C`)
export PATH="$HOME/.grok/bin:$PATH"
fpath=(~/.grok/completions/zsh $fpath)

# Brew completions (must be in fpath before compinit, not FPATH after)
fpath=(/opt/homebrew/share/zsh/site-functions $fpath)

export PATH=~/bin:$PATH

# Initialize completions (single authoritative call, after all fpath additions).
# Skip the full security/rebuild scan if .zcompdump was regenerated in the last 24h.
autoload -Uz compinit
# NOTE: the previous gate used [[ -n $HOME/.zcompdump(#qN.mh-24) ]], but (#q)
# needs EXTENDED_GLOB (never set here) — the word stayed a literal string, the
# test was always true, and the dump NEVER rebuilt (new completions silently
# missing until a manual rm). Array assignment applies glob qualifiers without
# extendedglob: rebuild at most once a day, -C fast path otherwise.
__zcd=(~/.zcompdump(N.mh-24))
if (( $#__zcd )); then
    compinit -C
else
    compinit
    # compinit leaves an unchanged dump's mtime alone — refresh it explicitly
    # or the daily gate would trigger a full scan every shell once it's >24h.
    touch "$HOME/.zcompdump"
fi
unset __zcd
# Byte-compile the dump so -C loads it faster; regen only when the dump changes.
if [[ ! -s "$HOME/.zcompdump.zwc" || "$HOME/.zcompdump" -nt "$HOME/.zcompdump.zwc" ]]; then
    zcompile "$HOME/.zcompdump" 2>/dev/null
fi

# Load additional completion functions
autoload -U +X bashcompinit && bashcompinit

# Additional completion options
setopt complete_in_word
setopt glob_complete



# Completion styling
# Reuse `ls` completion rules for the `lsd` alias (compdef needs compinit, above)
compdef lsd=ls

zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' menu select

# Directory completion
zstyle ':completion:*' special-dirs true
zstyle ':completion:*' squeeze-slashes true
zstyle ':completion:*:cd:*' tag-order local-directories directory-stack path-directories
zstyle ':completion:*:cd:*' group-order local-directories path-directories
zstyle ':completion:*:cd:*' accept-exact-dirs true

# Shell History integration
PATH="${PATH}:/Applications/ShellHistory.app/Contents/Helpers"
__shhist_session="${RANDOM}"
__shhist_host="$(hostname)"

__shhist_prompt() {
    local __exit_code="${?:-1}"
    { \history -D -t "%s" -1 | shhist insert --session ${TERM_SESSION_ID:-${__shhist_session}} --username ${LOGNAME} --hostname ${__shhist_host} --exit-code ${__exit_code} --shell zsh } &!
    return ${__exit_code}
}

# Guard against double-registration on re-source (e.g., `exec zsh` or `reload!`)
if (( ! ${precmd_functions[(Ie)__shhist_prompt]} )); then
    precmd_functions=(__shhist_prompt $precmd_functions)
fi

# AWS CLI v2 completion (requires bashcompinit, loaded above)
if command -v aws_completer >/dev/null 2>&1; then
    complete -C aws_completer aws
fi

# Quarkus CLI completion (picocli/bash-format, requires bashcompinit)
if [[ -f "$HOME/.zfunc/quarkus_completion.bash" ]]; then
    source "$HOME/.zfunc/quarkus_completion.bash"
fi

# Auto-install completions for CLI tools (runs at most once per 7 days)
__maybe_install_completions() {
    local installer=~/projects/dotfiles/install-completions.sh
    [[ -f $installer ]] || return 0

    local check_file="$HOME/.completion-last-check"
    local should_run=false

    if [[ ! -f $check_file ]]; then
        should_run=true
    else
        local last_check=$(cat "$check_file" 2>/dev/null || echo 0)
        local days=$(( ( $(date +%s) - last_check ) / 86400 ))
        (( days > 7 )) && should_run=true
    fi

    if $should_run; then
        # Disown so shell exit doesn't wait/HUP the background job
        ( "$installer" >/dev/null 2>&1; date +%s > "$check_file" ) &!
    fi
}
__maybe_install_completions
unset -f __maybe_install_completions

# Windsurf
export PATH="$HOME/.codeium/windsurf/bin:$PATH"


# direnv
eval "$(direnv hook zsh)"

# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

# end profiling
# zprof
complete -o nospace -C /opt/homebrew/bin/terraform terraform
export PATH="$HOME/projects/kafka/kwack-dist/bin:$PATH"

[[ "$TERM_PROGRAM" == "kiro" ]] && . "$(kiro --locate-shell-integration-path zsh)"

# To enable command-not-found
# Add the following lines to ~/.zshrc

HOMEBREW_COMMAND_NOT_FOUND_HANDLER="/opt/homebrew/Library/Homebrew/command-not-found/handler.sh"
if [ -f "$HOMEBREW_COMMAND_NOT_FOUND_HANDLER" ]; then
  source "$HOMEBREW_COMMAND_NOT_FOUND_HANDLER";
fi

[[ -f "$HOME/.cargo/env" ]] && . "$HOME/.cargo/env"
# uv
export PATH="$HOME/.local/bin:$PATH"
# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

# Machine-specific overrides (not tracked in git)
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local

# zoxide - MUST be last in .zshrc
export _ZO_DOCTOR=0
eval "$(zoxide init zsh --no-cmd)"
function z() { __zoxide_z "$@" }
function zz() { __zoxide_zi "$@" }
alias cd='z'
# NOTE: installers keep appending to the end of this file — delete their blocks.
# - grok (on every update): PATH + fpath + a duplicate compinit. Its contents
#   live in the completion-paths section above.
# - Antigravity CLI: PATH with a hardcoded /Users/<name>/.local/bin. .zshenv
#   already puts ~/.local/bin on PATH (and must, for non-interactive shells).


# Kiro CLI post block. Keep at the bottom of this file.
# Disabled (rarely used) — see the pre block note at the top to re-enable.
# [[ -f "${HOME}/Library/Application Support/kiro-cli/shell/zshrc.post.zsh" ]] && builtin source "${HOME}/Library/Application Support/kiro-cli/shell/zshrc.post.zsh"

# >>> railway initialize >>>
source "$HOME/.railway/env"
# <<< railway initialize <<<

# Composio CLI
export COMPOSIO_INSTALL_DIR="$HOME/.composio"
export PATH="$COMPOSIO_INSTALL_DIR:$PATH"

# Recursive CLI PATH
export PATH="$HOME/.local/bin:$PATH"
# oMLX: CLI shim path begin
case ":$PATH:" in
  *":$HOME/.omlx/bin:"*) ;;
  *) export PATH="$HOME/.omlx/bin:$PATH" ;;
esac
# oMLX: CLI shim path end

# >>> rex-agent-restore >>>
[[ -r '/opt/homebrew/share/rex-agent-restore/rex-agent-restore.zsh' ]] && source '/opt/homebrew/share/rex-agent-restore/rex-agent-restore.zsh'
# <<< rex-agent-restore <<<
