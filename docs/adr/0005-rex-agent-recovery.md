# 0005. Match Rex recovery records to live agent panes

## Status

Accepted

## Date

2026-12-31

## Context

A restart restored the layout but left agents at empty shells.
Powerlevel10k's instant prompt temporarily redirects stdin to `/dev/null`
and stdout and stderr to a file. A first-prompt restore can run while those
redirections are active. Separately, a Codex thread can be older than the
process that resumed it. Picking a recent thread by directory is ambiguous
when two panes share a checkout.

## Decision

Keep [Rex native resume](https://www.superlogical.com/rex/docs/features/session-restore)
first. [Rex Agent Restore](https://github.com/pattont/RexAgentRestore#how-it-works)
owns its [pane records](https://github.com/pattont/RexAgentRestore/blob/v0.3.0/bin/rex-agent-restore#L253-L274)
and the restart command. Zsh skips instant prompt when that pane has a
record. The menu and reconciliation script check coverage without writing.

For explicit capture, verify the local Rex session and block, foreground PID,
open rollout, exact resume command and unarchived top-level thread. Have the
installed hook create its own record in private staging. Verify the record
and live pane again, then publish by hard link only if the target is absent.

## Consequences

Recovery works without a second daemon or a modified Homebrew installation.
The audit exposes counts only. Missing data, incompatible schemas and
ambiguous matches require inspection. Recheck the fixtures and an isolated
restart when upgrading the helper or Codex. A matching record alone cannot
guarantee that an agent will launch or resume a job.
