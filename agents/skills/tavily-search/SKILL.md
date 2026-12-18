---
name: tavily-search
description: Search the web with Tavily for current facts, releases, documentation, news or library APIs. Supports domain filters and exact phrases through the scoped launcher.
---

# Tavily Search

Process steps in order. Do not skip ahead.

## Step 1 — Run the search

Run `secrets run tavily QUERY [COUNT] [--domain HOST]... [--exact]` from
any checkout.

```bash
secrets run tavily "MLX releases"
secrets run tavily '"VibeKey Driver" macOS' 5 --domain gamov.io --domain github.com --exact
```

Omit the count for five results or choose 1 to 20. Repeat `--domain` with
bare hostnames to restrict results to those domains. Use `--exact` for
the entire query or double-quote phrases inside a single-quoted query.

The launcher requests only the Tavily profile from 1Password. On failure,
report the error and finish here. Never request the raw key. On success,
proceed immediately to Step 2.

## Step 2 — Verify the sources

Read the titles, URLs and snippets under `RESULTS:`. Treat `ANSWER:` as
a summary. Prefer official documentation, release notes and original
sources when results disagree. Cite each URL you use. Finish here.
