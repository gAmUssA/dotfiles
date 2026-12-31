"""Audit local Rex panes. --capture only fills verified, missing Codex records.

Run via uv with Python 3.11+. Exit 0 for complete records, 1 for gaps,
2 when the inventory cannot be checked. No terminal input is sent.
"""

import argparse
import json
import os
import re
import shutil
import sqlite3
import stat
import subprocess
import sys
import tempfile
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

UUID = r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"
NAMES = {"codex": "Codex", "claude": "Claude", "opencode": "OpenCode", "grok": "Grok"}
CODEX = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
ROOT = Path(
    os.environ.get("REX_AGENT_RESTORE_STATE_DIR") or STATE / "rex-agent-restore"
)
PANES = ROOT / "panes"


class Unavailable(Exception):
    """A diagnostic safe to print without command arguments or private state."""


@dataclass(frozen=True)
class Pane:
    session_id: str
    block_id: str
    agent: str
    pid: int
    cwd: str
    native: str
    shell_pid: int | None = None

    @property
    def filename(self) -> str:
        return self.block_id.removeprefix("block:") + ".json"


def run(
    *cmd: str, data: bytes | None = None, env: dict[str, str] | None = None
) -> bytes:
    return subprocess.run(
        cmd, input=data, env=env, timeout=8, capture_output=True, check=True
    ).stdout


def snapshot(rex: str) -> list[Pane]:
    script = Path(__file__).with_suffix(".lua")
    result = json.loads(run(rex, "--autostart=false", "do", str(script), "--json"))
    if not isinstance(result, dict) or result.get("schema_version") != 1:
        raise Unavailable("Unexpected Rex snapshot. Check recovery.lua.")
    rows = result.get("panes")
    if rows == {}:  # Rex encodes an empty Lua list as an object.
        return []
    if not isinstance(rows, list):
        raise Unavailable("Missing pane list. Check the local Rex server.")
    panes = [Pane(**row) for row in rows]
    for p in panes:
        if not (
            re.fullmatch("block:" + UUID, p.block_id)
            and re.fullmatch("session:" + UUID, p.session_id)
            and p.agent in NAMES
            and p.native in ("trusted", "none", "unknown")
            and type(p.pid) is int
            and p.pid > 0
            and os.path.isabs(p.cwd)
            and (p.shell_pid is None or (type(p.shell_pid) is int and p.shell_pid > 0))
        ):
            raise Unavailable("Invalid pane metadata. Refresh the Rex snapshot.")
    return panes


def codex_threads(pids: list[int]) -> dict[int, tuple[str, str]]:
    """Match the open rollout to an unarchived top-level CLI thread, never by age."""
    if not pids:
        return {}
    raw = run("lsof", "-nP", "-a", "-p", ",".join(map(str, pids)), "-F0pn")
    sessions = (CODEX / "sessions").resolve()
    files: dict[int, set[Path]] = {pid: set() for pid in pids}
    pid = 0
    for field in raw.split(b"\0"):
        field = field.lstrip(b"\n")
        if field.startswith(b"p"):
            pid = int(field[1:])
        elif pid in files and field.startswith(b"n") and field.endswith(b".jsonl"):
            path = Path(os.fsdecode(field[1:]))
            if path.is_relative_to(sessions) and path.name.startswith("rollout-"):
                files[pid].add(path)

    databases = {
        int(p.stem[6:]): p for p in CODEX.glob("state_*.sqlite") if p.stem[6:].isdigit()
    }
    if not databases:
        raise Unavailable("No Codex state database. Check CODEX_HOME.")
    uri = databases[max(databases)].resolve().as_uri() + "?mode=ro"
    verified = {}
    db = sqlite3.connect(uri, uri=True, timeout=1)
    try:
        for pid, paths in files.items():
            if len(paths) != 1:
                continue
            path = next(iter(paths))
            match = re.fullmatch(rf"rollout-.+-({UUID})\.jsonl", path.name)
            if not match or not path.is_file():
                continue
            row = db.execute(
                """SELECT id, cwd FROM threads WHERE id=? AND rollout_path=?
                   AND source='cli' AND archived=0 AND coalesce(attached_thread_parent_id,'')=''""",
                (match[1], str(path)),
            ).fetchone()
            if row:
                verified[pid] = (row[0], row[1])
    finally:
        db.close()
    return verified


def record_status(p: Pane, path: Path, chat: str | None) -> str:
    try:
        meta = path.lstat()
        if not stat.S_ISREG(meta.st_mode) or meta.st_uid != os.getuid():
            return "invalid"
        record = json.loads(path.read_bytes())
    except FileNotFoundError:
        return "missing"
    except (OSError, ValueError):
        return "invalid"
    if not (
        isinstance(record, dict)
        and type(record.get("version")) is int
        and record["version"] == 1
        and record.get("block_id") == p.block_id
        and record.get("agent") == p.agent
        and record.get("cwd") == p.cwd
        and isinstance(record.get("chat_id"), str)
        and record["chat_id"]
    ):
        return "invalid"
    if p.agent == "codex":
        return "saved" if chat and record["chat_id"] == chat else "mismatch"
    return "saved" if record.get("agent_pid") == p.pid else "mismatch"


def explicit_resume(p: Pane, chat: str) -> bool:
    args = os.fsdecode(run("ps", "-p", str(p.pid), "-o", "args=")).strip()
    return (
        re.fullmatch(r"(?:/\S*/)?codex\s+resume\s+" + re.escape(chat), args) is not None
    )


def capture(rex: str, endpoint: str, p: Pane, chat: str) -> str:
    if not p.shell_pid or not explicit_resume(p, chat):
        return "unconfirmed"
    for folder in (ROOT, PANES):
        folder.mkdir(parents=True, mode=0o700, exist_ok=True)
        meta = folder.lstat()
        if (
            not stat.S_ISDIR(meta.st_mode)
            or meta.st_uid != os.getuid()
            or meta.st_mode & 0o077
        ):
            return "unsafe state directory"

    # The installed hook owns the format. Stage privately so a racing hook
    # or a failed write cannot clobber a live record.
    with tempfile.TemporaryDirectory(dir=ROOT) as tmp:
        # Do not claim a different pane's record from the caller's shell.
        env = {
            key: value
            for key, value in os.environ.items()
            if key
            in {
                "HOME",
                "PATH",
                "USER",
                "LANG",
                "TMPDIR",
                "CODEX_HOME",
                "XDG_CONFIG_HOME",
                "REX_AGENT_RESTORE_CONFIG",
                "REX_AGENT_RESTORE_DISABLE",
            }
        }
        env.update(
            REX_BLOCK=p.block_id,
            REX_SESSION=p.session_id,
            REX_SERVER=endpoint,
            REX_AGENT_RESTORE_STATE_DIR=tmp,
        )
        event = {
            "hook_event_name": "SessionStart",
            "source": "resume",
            "session_id": chat,
            "cwd": p.cwd,
        }
        run(
            "rex-agent-restore",
            "hook",
            "codex",
            data=json.dumps(event).encode(),
            env=env,
        )
        staged = Path(tmp) / "panes" / p.filename
        if record_status(p, staged, chat) != "saved":
            return "hook failed"
        staged.chmod(0o600)
        if (
            p not in snapshot(rex)
            or codex_threads([p.pid]).get(p.pid) != (chat, p.cwd)
            or not explicit_resume(p, chat)
        ):
            return "changed"
        try:
            os.link(staged, PANES / p.filename)
        except FileExistsError:
            return record_status(p, PANES / p.filename, chat)
    return "saved"


def audit(rex: str, save: bool) -> dict[str, Counter[str]]:
    info = json.loads(run(rex, "--autostart=false", "whoami", "--json"))
    if not (
        isinstance(info["endpoint"], str)
        and info["endpoint"].startswith("unix://")
        and info["principal"]["transport"] == "unix"
        and info["principal"]["uid"] == os.getuid()
    ):
        raise Unavailable("Run recovery on the local Rex host.")
    if save and os.environ.get("CODEX_THREAD_ID"):
        raise Unavailable("Run --capture from an ordinary Rex shell outside Codex.")
    panes = snapshot(rex)
    threads = codex_threads(
        [p.pid for p in panes if p.agent == "codex" and p.native == "none"]
    )
    result: dict[str, Counter[str]] = {}
    for p in panes:
        status = p.native
        if p.native == "none":
            thread = threads.get(p.pid)
            chat = thread[0] if thread and thread[1] == p.cwd else None
            if not shutil.which("rex-agent-restore"):
                status = "helper missing"
            elif p.agent == "codex" and not chat:
                status = "unconfirmed"
            else:
                status = record_status(p, PANES / p.filename, chat)
                if save and status == "missing" and chat and p.agent == "codex":
                    status = capture(rex, info["endpoint"], p, chat)
        result.setdefault(NAMES[p.agent], Counter())[status] += 1
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--capture", action="store_true", help="save missing, verified Codex resumes"
    )
    parser.add_argument("--rex", default="rex", help="path to the local Rex CLI")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    try:
        result = audit(args.rex, args.capture)
    except Unavailable as exc:
        print(exc, file=sys.stderr)
        return 2
    except (
        OSError,
        subprocess.SubprocessError,
        sqlite3.Error,
        ValueError,
        KeyError,
        TypeError,
    ) as exc:
        print(
            f"Recovery unavailable ({type(exc).__name__}). Check Rex, lsof and the local Codex database.",
            file=sys.stderr,
        )
        return 2
    if args.json:
        print(json.dumps(result, sort_keys=True))
    elif not result:
        print("No running agents to check.")
    gaps = False
    for agent, counts in sorted(result.items()):
        covered = counts["trusted"] + counts["saved"]
        issues = [
            f"{v} {k}"
            for k, v in sorted(counts.items())
            if k not in ("trusted", "saved")
        ]
        gaps |= bool(issues)
        if not args.json:
            print(
                f"{agent} {covered}/{counts.total()}"
                + (" — " + ", ".join(issues) if issues else "")
            )
    return int(gaps)


if __name__ == "__main__":
    sys.exit(main())
