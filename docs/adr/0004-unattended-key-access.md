# 0004. Give unattended agents scoped keys through a service account

## Status

Accepted

## Date

2026-12-25

## Context

The launcher offered five fixed actions for eleven key profiles. Other command
line tools and agents could not get a key. Desktop approval appears only on the
Mac's screen and lapses after ten idle minutes, so unattended agents stalled.

Options considered:

- Export every key in every shell. Any child process could read all of them,
  and `ANTHROPIC_API_KEY` can move Claude Code to API billing.
- 1Password Environments. A mounted `.env` still needs approval on screen.
  `op run --environment` accepts a service account but requires an Environment
  ID, a permanent identifier this public repo must not hold.
- A generic runner over the existing references, with a service account for
  one dedicated vault.

## Decision

Add `secrets exec PROFILES -- COMMAND` and `secrets shell PROFILES`. This
relaxes the earlier rule against passing arbitrary commands to the launcher.

Profiles in the `Agents Unattended` vault use a read-only service account whose
token is in the login Keychain. The launcher removes the token before the
command starts. Other vaults keep desktop approval. A Mac without the token
falls back to desktop approval and says so. Jev keeps approval of each request
and stays out of `exec` and out of the unattended vault.

`SECRETS_KEEP` names the loaded variables so `.zshenv` leaves them in place.

## Consequences

Agents can run any command with the keys they name, and that command can read
them. Any process running as the user can also read the Keychain token, so the
unattended vault is the real boundary. Keep it small and set provider spending
limits. Removing the token from the child prevents accidents, not a determined
process. Service accounts have request limits, so wrap long commands.
