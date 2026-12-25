---
name: onepassword-keys
description: Run commands that need an API key through this machine's 1Password launcher. Use when a CLI, script, SDK, test or MCP server needs OPENAI_API_KEY, TAVILY_API_KEY, GOOGLE_AI_API_KEY, GEMINI_API_KEY, ANTHROPIC_API_KEY, XAI_API_KEY, EXA_API_KEY or another provider key, when a command fails with a missing key or 401, when a .env file is requested, or when adding a new key.
---

# 1Password Keys

Process steps in order. Do not skip ahead.

Shells and agents start without API keys. The `secrets` launcher loads the
profiles you name into one command. An empty variable is expected, so never
ask the user to paste a key.

## Step 1 — Pick the profile

Run `secrets list`. It works offline and prints no values. Each `exec` line
names a profile and its access:

- `unattended`: a service account opens it with no prompt.
- `approval on screen`: someone must approve at the Mac. In an unattended
  session, report that and finish here.

If no profile fits, go to Step 4. Otherwise proceed immediately to Step 2.

## Step 2 — Run the command

Prefer a registered action, such as `secrets run tavily "query"`. For
anything else, name only the profiles the command needs:

```bash
secrets exec openai -- python eval.py
secrets exec openai,gemini -- npm test
```

- Each Bash tool call is a new process. Prefix every command that needs a key.
- Wrap one long command or script, not each loop iteration. Service accounts
  have request limits: 1,000 reads an hour for this token and 1,000 requests a
  day for the whole 1Password account.
- Expand variables inside the child. The outer shell sees them empty:
  `secrets exec openai -- sh -c 'curl -H "Authorization: Bearer $OPENAI_API_KEY" ...'`
- The gemini profile sets `GOOGLE_AI_API_KEY`. For tools that expect another
  name: `secrets exec gemini -- sh -c 'GEMINI_API_KEY=$GOOGLE_AI_API_KEY exec TOOL'`
- For an MCP server use `secrets` as the command and
  `["exec", "PROFILE", "--", "SERVER", "ARG"]` as the arguments.
- `secrets shell openai` opens a shell for a person at a terminal.

Never print a key, run `env` or `printenv` under `exec`, write a key to a
file, or call `op read`. Never read the `op-agents-unattended` Keychain item
or set `SECRETS_KEEP`. Output masking is a safety net and is off in a
terminal. Do not start a whole coding agent under `exec` unless the user
asks: it can switch the agent from subscription to API billing.

Jev has no `exec` access. Use `secrets run jev`, which asks the user first.

If the command succeeds, finish here. If the launcher fails, proceed
immediately to Step 3.

## Step 3 — Report a launcher failure

| Message | Meaning |
| --- | --- |
| `no op-agents-unattended Keychain item` | This Mac has no service account token, so approval is needed on screen. |
| `Keychain refused` | The login Keychain is closed, as in a plain SSH session. The user must run `security unlock-keychain` in it. |
| `not a complete token` | The stored token was cut off. The user must store it again. |
| `isn't a vault` or `isn't an item` | The reference does not match the vault. Check the item and field names. |

Run `secrets doctor` for local checks. Tell the user what failed and point to
"Unattended keys" in `~/projects/dotfiles/AGENTS.md`. Never work around the
launcher. A 401 from the provider means the key itself needs replacing.
Finish here.

## Step 4 — Add a key

1. Ask the user to create the 1Password item. Use the `Agents Unattended`
   vault only if agents may use the key without asking. Ask for the item and
   field names, never the value.
2. In the dotfiles repo add `op/profiles/NAME.refs` with
   `VARIABLE=op://VAULT/ITEM/FIELD`, the entry in `op/profiles.json`, and the
   variable in the `.zshenv` list.
3. Run `python3 tests/test_secrets.py`. Then ship the change the way that
   repo's `AGENTS.md` describes. Finish here.
