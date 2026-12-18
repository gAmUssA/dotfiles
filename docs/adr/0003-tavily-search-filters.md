# 0003. Validate Tavily filters in the scoped launcher

## Status

Accepted

## Date

2026-12-17

## Context

Searches for short project names can return unrelated repositories. The
existing launcher accepts a query and result count. Parsing additional
options in the shell consumer would defer validation until after vault
access and split request construction across two programs.

## Decision

Keep `secrets run tavily QUERY [COUNT]` and accept repeatable `--domain`
and optional `--exact`. Build a single [Tavily search request](https://docs.tavily.com/documentation/api-reference/endpoint/search)
in the launcher before calling 1Password. Send the JSON on standard
input to the fixed shell consumer. It supplies the authorization header
separately, calls the existing endpoint and formats the results.

## Consequences

Invalid filters stop before vault access. Existing callers keep the same
defaults and output. The internal shell consumer now expects JSON on
standard input. New search options need validation and offline request
tests in the launcher.
