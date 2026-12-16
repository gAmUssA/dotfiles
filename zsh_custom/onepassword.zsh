# New shells never read the login Keychain or invoke 1Password.
# Only for retiring the old cache after migrating the Stream Deck printers.
opclear() {
  if [[ $# != 1 || ${1:-} != --remove-legacy-cache ]]; then
    print -u2 'After migrating Bambu access codes, use opclear --remove-legacy-cache'
    return 2
  fi
  /usr/bin/security delete-generic-password -s dotfiles-agent-secrets -a "$USER" >/dev/null
}
