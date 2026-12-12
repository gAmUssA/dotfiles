"""Add the checkout branch to Codex's per-machine TOML without reformatting it."""

import json
import re
import sys
import tempfile
import tomllib
from pathlib import Path

DEFAULT_ITEMS = ["model-with-reasoning", "current-dir", "thread-name"]


def add_branch(text: str) -> str:
    settings = tomllib.loads(text)
    tui = settings.setdefault("tui", {})
    if not isinstance(tui, dict):
        raise ValueError("expected a [tui] table")
    items = tui.get("status_line", DEFAULT_ITEMS)
    if not isinstance(items, list) or not all(isinstance(item, str) for item in items):
        raise ValueError("expected a status_line array of strings")
    if not items or "git-branch" in items:
        return text

    layout = ["git-branch", *items]
    header = re.search(r"(?m)^[ \t]*\[tui\][^\n]*\n?", text)
    if "status_line" in tui:
        start = header.end() if header else 0
        key = re.compile(r"(?m)^[ \t]*(?:tui\.)?status_line\s*=\s*\[").search(text, start)
        if not key:
            raise ValueError("cannot locate status_line safely")
        index = key.end()
        updated = text[:index] + '"git-branch",' + text[index:]
    else:
        line = f"status_line = {json.dumps(layout)}\n"
        if header:
            index = header.end()
            updated = text[:index].removesuffix("\n") + "\n" + line + text[index:]
        else:
            updated = text + ("\n" if text else "") + "[tui]\n" + line

    tui["status_line"] = layout
    if tomllib.loads(updated) != settings:
        raise ValueError("edit would change unrelated settings")
    return updated


def install(path: Path) -> None:
    path = path.expanduser().resolve()
    original = path.read_text(encoding="utf-8") if path.exists() else ""
    updated = add_branch(original)
    if updated == original:
        print(f"same    {path}")
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            output.write(updated.encode("utf-8"))
            output.flush()
            temporary.replace(path)
        finally:
            temporary.unlink(missing_ok=True)
    print(f"set     {path}")


if __name__ == "__main__":
    try:
        install(Path(sys.argv[1]))
    except (OSError, ValueError) as error:
        sys.exit(f"error: {sys.argv[1]}: {error}. Check [tui] or use /statusline in Codex.")
