#!/usr/bin/env bash
# Run reconcile-check.sh against a throwaway HOME. The expected targets come
# from this checkout's linkall.sh, copied into the sandbox repo. git is
# stubbed and brew is absent, so the only drift a case can produce is its
# own; every other target is "missing", which is not drift.
#
# The Codex hooks cases build ~/.codex in the sandbox with synthetic hashes.
# moshi-hook is a stub on PATH only when a case asks for it.
#
# Each case runs under /bin/bash (3.2, what `env bash` finds before Homebrew is
# on PATH) and under the bash running this test.
set -euo pipefail

main() (
  local repo sandbox fake_home status shell
  repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
  sandbox=$(mktemp -d "${TMPDIR:-/tmp}/reconcile-check-test.XXXXXX")
  sandbox=$(cd -- "$sandbox" && pwd -P)
  trap 'rm -rf -- "$sandbox"' EXIT

  mkdir -p "$sandbox/bin"
  cat >"$sandbox/bin/git" <<'STUB'
#!/bin/sh
# Clean, in-sync checkout on main.
case "$1" in
  rev-parse) echo main ;;
  rev-list) echo 0 ;;
esac
exit 0
STUB
  chmod +x "$sandbox/bin/git"

  # moshi-hook is "installed" only for cases that put this directory on PATH.
  mkdir -p "$sandbox/moshi-bin"
  printf '#!/bin/sh\nexit 0\n' >"$sandbox/moshi-bin/moshi-hook"
  chmod +x "$sandbox/moshi-bin/moshi-hook"

  # /usr/bin without jq, for the case where the check cannot read the file.
  mkdir -p "$sandbox/nojq-bin"
  local tool
  for tool in awk grep head readlink sed tr wc; do
    ln -s "/usr/bin/$tool" "$sandbox/nojq-bin/$tool"
  done

  fresh_home() {
    fake_home="$sandbox/home-$1"
    rm -rf -- "$fake_home"
    mkdir -p "$fake_home/projects/dotfiles/rex" "$fake_home/.config"
    cp "$repo/linkall.sh" "$fake_home/projects/dotfiles/linkall.sh"
  }

  local path_extra="" path_tools="/usr/bin"
  run_check() {
    if HOME="$fake_home" CODEX_HOME="" PATH="$sandbox/bin$path_extra:$path_tools:/bin" \
      "$shell" "$repo/reconcile-check.sh" >"$sandbox/out" 2>&1; then
      status=0
    else
      status=$?
    fi
  }

  fail() {
    printf 'FAIL (%s): %s\n' "$shell" "$*" >&2
    cat "$sandbox/out" >&2
    exit 1
  }

  # grep exits 1 on no match and 2 on error; only the first means "absent",
  # or an unreadable output file would pass every `if has ...; then fail` case.
  has() {
    local rc=0
    grep -qF -- "$1" "$sandbox/out" || rc=$?
    case "$rc" in
      0 | 1) return "$rc" ;;
      *) fail "grep exited $rc reading reconcile-check.sh's output" ;;
    esac
  }

  # codex_home rex|norex: a ~/.codex, with or without Rex's state directory.
  codex_home() {
    mkdir -p "$fake_home/.codex"
    if [[ "$1" == rex ]]; then
      mkdir -p "$fake_home/Library/Application Support/rex"
    fi
  }

  # The live layout: moshi first in SessionStart, Rex second.
  both_hooks() {
    cat >"$fake_home/.codex/hooks.json" <<'JSON'
{"hooks": {
  "SessionStart": [
    {"hooks": [{"type": "command", "command": "'/opt/homebrew/opt/moshi-hook/bin/moshi-hook' codex-hook"}]},
    {"hooks": [{"type": "command", "command": "/bin/sh -c 'rex __internal session-start --agent codex 2>/dev/null || true'"}]}
  ],
  "UserPromptSubmit": [
    {"hooks": [{"type": "command", "command": "'/opt/homebrew/opt/moshi-hook/bin/moshi-hook' codex-hook"}]}
  ]
}}
JSON
  }

  moshi_only() {
    cat >"$fake_home/.codex/hooks.json" <<'JSON'
{"hooks": {"SessionStart": [
  {"hooks": [{"type": "command", "command": "'/opt/homebrew/opt/moshi-hook/bin/moshi-hook' codex-hook"}]}
]}}
JSON
  }

  # state FILE SLOT LINE...: append one [hooks.state] table to config.toml.
  state() {
    local file=$1 slot=$2
    shift 2
    {
      printf '[hooks.state."%s:%s"]\n' "$file" "$slot"
      printf '%s\n' "$@"
      printf '\n'
    } >>"$fake_home/.codex/config.toml"
  }

  codex_cases() {
    local hooks hash='trusted_hash = "sha256:0000"'
    path_extra=":$sandbox/moshi-bin"

    # Accepted: both hooks present; `enabled = true` ahead of the hash, and a
    # table with no `enabled` line at all, both mean on.
    fresh_home codex-on
    codex_home rex
    hooks="$fake_home/.codex/hooks.json"
    both_hooks
    state "$hooks" session_start:0:0 "$hash"
    state "$hooks" session_start:1:0 'enabled = true' "$hash"
    run_check
    [[ "$status" -eq 0 ]] || fail "codex on: expected exit 0, got $status"
    has 'ok        Rex hook at session_start:1:0' || fail "codex on: Rex hook not ok"
    has 'ok        moshi hook at session_start:0:0' || fail "codex on: moshi hook not ok"
    has 'ok        moshi hook at user_prompt_submit:0:0' || fail "codex on: event not snake_cased"
    if has 'stale'; then fail "codex on: a stale slot reported"; fi

    # Rejected: the Rex hook sits in a slot marked off — what removing the
    # herdr entries did here. The line comes after the hash in one, before in
    # the other.
    fresh_home codex-off-after
    codex_home rex
    hooks="$fake_home/.codex/hooks.json"
    both_hooks
    state "$hooks" session_start:1:0 "$hash" 'enabled = false'
    run_check
    [[ "$status" -eq 1 ]] || fail "codex off (after hash): expected exit 1, got $status"
    has 'DISABLED  Rex hook at session_start:1:0' || fail "codex off (after hash): not reported"
    has 'ok        moshi hook at session_start:0:0' || fail "codex off (after hash): moshi blamed too"

    fresh_home codex-off-before
    codex_home rex
    hooks="$fake_home/.codex/hooks.json"
    both_hooks
    state "$hooks" session_start:1:0 'enabled = false' "$hash"
    run_check
    [[ "$status" -eq 1 ]] || fail "codex off (before hash): expected exit 1, got $status"
    has 'DISABLED  Rex hook at session_start:1:0' || fail "codex off (before hash): not reported"

    # Accepted: the same slot switched off for a DIFFERENT hooks file.
    fresh_home codex-other-file
    codex_home rex
    both_hooks
    state "$fake_home/project/.codex/hooks.json" session_start:1:0 "$hash" 'enabled = false'
    run_check
    [[ "$status" -eq 0 ]] || fail "codex other file: expected exit 0, got $status"
    if has 'DISABLED'; then fail "codex other file: another file's state applied"; fi

    # Accepted, but reported: `enabled = false` left on a slot with no hook.
    fresh_home codex-stale
    codex_home rex
    hooks="$fake_home/.codex/hooks.json"
    both_hooks
    state "$hooks" stop:1:0 "$hash" 'enabled = false'
    run_check
    [[ "$status" -eq 0 ]] || fail "codex stale: expected exit 0, got $status"
    has 'stale     enabled = false kept for empty slot stop:1:0' || fail "codex stale: not reported"

    # Rejected: Rex is installed and its hook is gone.
    fresh_home codex-missing
    codex_home rex
    moshi_only
    run_check
    [[ "$status" -eq 1 ]] || fail "codex missing: expected exit 1, got $status"
    has 'MISSING   Rex hook' || fail "codex missing: not reported"

    # Rejected: Codex is set up and has no hooks file at all.
    fresh_home codex-nofile
    codex_home rex
    run_check
    [[ "$status" -eq 1 ]] || fail "codex no file: expected exit 1, got $status"
    has 'MISSING   Rex hook' || fail "codex no file: Rex not reported"
    has 'MISSING   moshi hook' || fail "codex no file: moshi not reported"

    # Accepted: the same file on a machine without Rex.
    fresh_home codex-norex
    codex_home norex
    moshi_only
    run_check
    [[ "$status" -eq 0 ]] || fail "codex no rex: expected exit 0, got $status"
    if has 'Rex hook'; then fail "codex no rex: Rex hook expected without Rex"; fi

    # Accepted: neither tool installed, so no hook is expected.
    path_extra=""
    fresh_home codex-notools
    codex_home norex
    run_check
    [[ "$status" -eq 0 ]] || fail "codex no tools: expected exit 0, got $status"
    has 'no hooks expected' || fail "codex no tools: not stated"
    path_extra=":$sandbox/moshi-bin"

    # Rejected: a hooks file jq cannot parse is unknown, not fine.
    fresh_home codex-badjson
    codex_home rex
    printf '{"hooks": {\n' >"$fake_home/.codex/hooks.json"
    run_check
    [[ "$status" -eq 1 ]] || fail "codex bad json: expected exit 1, got $status"
    has 'UNREADABLE  ~/.codex/hooks.json' || fail "codex bad json: not reported"
    if has 'MISSING'; then fail "codex bad json: reported as missing hooks"; fi

    # Rejected: without jq the hooks cannot be read.
    fresh_home codex-nojq
    codex_home rex
    both_hooks
    path_tools="$sandbox/nojq-bin"
    run_check
    path_tools="/usr/bin"
    [[ "$status" -eq 1 ]] || fail "codex no jq: expected exit 1, got $status"
    has 'jq not on PATH' || fail "codex no jq: not reported"

    path_extra=""
  }

  recovery_cases() {
    fresh_home recovery
    codex_home rex
    both_hooks
    mkdir -p "$sandbox/recovery-bin"
    path_extra=":$sandbox/recovery-bin"
    for tool in rex rex-agent-restore; do
      printf '#!/bin/sh\nexit 89\n' >"$sandbox/recovery-bin/$tool"
      chmod +x "$sandbox/recovery-bin/$tool"
    done
    cat >"$sandbox/recovery-bin/uv" <<'UV'
#!/bin/sh
case "$*" in
  "run --no-project --no-python-downloads --python >=3.11 rex/scripts/recovery.py") ;;
  *) exit 90 ;;
esac
case "$CHECK_RESULT" in
  0) echo 'Codex 2/2' ;;
  1) echo 'Codex 1/2 — 1 missing' ;;
esac
exit "$CHECK_RESULT"
UV
    chmod +x "$sandbox/recovery-bin/uv"
    export CHECK_RESULT=0
    run_check
    if [[ $status != 1 ]] || ! has 'MISSING   Rex Agent Restore hook'; then fail "missing capture hook"; fi
    local hooks="$fake_home/.codex/hooks.json"
    jq '.hooks.SessionStart += [{"hooks":[{"type":"command","command":"rex-agent-restore hook codex"}]}]' "$hooks" >"$hooks.new"
    mv "$hooks.new" "$hooks"
    run_check
    if [[ $status != 0 ]] || ! has 'Codex 2/2'; then fail "read-only recovery audit"; fi
    CHECK_RESULT=1
    run_check
    if [[ $status != 1 ]] || ! has 'Codex 1/2'; then fail "uncovered pane"; fi
    CHECK_RESULT=2
    run_check
    if [[ $status != 1 ]] || ! has 'Recovery check unavailable'; then fail "unknown coverage"; fi
    CHECK_RESULT=0
    state "$hooks" session_start:2:0 'enabled = false'
    run_check
    if [[ $status != 1 ]] || ! has 'DISABLED  Rex Agent Restore hook'; then fail "disabled capture hook"; fi
    rm "$sandbox/recovery-bin/rex"
    run_check
    has 'Recovery check unavailable outside Rex' || fail "missing CLI"
    unset CHECK_RESULT
    path_extra=""
  }

  cases() {
    # Paths print with a bare ~, never \~.
    fresh_home tilde
    run_check
    [[ "$status" -eq 0 ]] || fail "tilde: expected exit 0, got $status"
    has 'missing       ~/.config/cmux/settings.json' || fail "tilde: cmux target not listed as ~/..."
    if has '\~'; then fail "tilde: a path printed as \\~"; fi
    has 'no ~/.codex — Codex is not set up here' || fail "tilde: missing ~/.codex not stated"

    # Rejected: a real directory at ~/.config/rex — this machine's state today.
    fresh_home realdir
    mkdir -p "$fake_home/.config/rex/themes"
    printf 'rex.bind("cmd+k", "session.switch")\n' >"$fake_home/.config/rex/init.lua"
    run_check
    [[ "$status" -eq 1 ]] || fail "real dir: expected exit 1, got $status"
    has 'REAL DIRECTORY  ~/.config/rex' || fail "real dir: not reported"

    # Rejected: a link to somewhere other than the repo.
    fresh_home wrong
    ln -s "$sandbox/elsewhere" "$fake_home/.config/rex"
    run_check
    [[ "$status" -eq 1 ]] || fail "wrong link: expected exit 1, got $status"
    has 'WRONG TARGET  ~/.config/rex' || fail "wrong link: not reported"

    # Accepted: the link linkall.sh makes.
    fresh_home linked
    ln -s "$fake_home/projects/dotfiles/rex" "$fake_home/.config/rex"
    run_check
    [[ "$status" -eq 0 ]] || fail "linked: expected exit 0, got $status"
    if has 'config/rex'; then fail "linked: ~/.config/rex reported"; fi

    # Accepted: nothing there yet; linkall.sh will create it.
    fresh_home missing
    run_check
    [[ "$status" -eq 0 ]] || fail "missing: expected exit 0, got $status"
    has 'missing       ~/.config/rex' || fail "missing: not listed"

    codex_cases
    recovery_cases
  }

  for shell in /bin/bash "$BASH"; do
    cases
  done
  echo "ok: reconcile-check.sh (/bin/bash and $BASH)"
)

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  main "$@"
fi
