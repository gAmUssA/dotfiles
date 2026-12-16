---
name: tavily-search
description: Web search and content extraction via the Tavily API. Use whenever you need current/up-to-date information the model can't be sure of — latest release versions, documentation, news, facts, library APIs, or any web content. Uses the scoped Tavily launcher.
---

# Tavily Search

Search the web for current information. This skill is Pi's equivalent of an
MCP search server — a plain CLI tool you invoke with the `bash` tool.

Run `secrets run tavily "query"` from any checkout. The launcher requests only the Tavily profile from 1Password. If authorization fails, report the failure. Never request the raw key.

## Search

```
secrets run tavily "your query"          # top 5 results
secrets run tavily "your query" 10       # up to N results
```

The script prints a synthesized `ANSWER:` line followed by `RESULTS:` (each
with title, URL, and a content snippet). Prefer the authoritative source
(official docs, GitHub releases, vendor sites) over blogs/forums when results
disagree, and always cite the URL you used.
