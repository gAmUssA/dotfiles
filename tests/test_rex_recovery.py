"""Exercise the recovery CLI with isolated Rex, process and restore-tool boundaries."""

import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "rex/scripts/recovery.py"
CHAT = "00000000-0000-4000-8000-000000000001"
OTHER = "00000000-0000-4000-8000-000000000002"
BLOCK = "block:11111111-1111-4111-8111-111111111111"
SESSION = "session:22222222-2222-4222-8222-222222222222"


class Recovery(unittest.TestCase):
    def setUp(self):
        sandbox = tempfile.TemporaryDirectory()
        self.addCleanup(sandbox.cleanup)
        self.home = Path(sandbox.name).resolve()
        self.cwd = self.home / "Alice's project"
        self.cwd.mkdir()
        self.state = self.home / "custom state"
        self.state.mkdir(mode=0o700)
        self.panes = self.state / "panes"
        self.panes.mkdir(mode=0o700)
        self.record = self.panes / (BLOCK.removeprefix("block:") + ".json")
        self.codex = self.home / "codex"
        self.codex.mkdir()
        self.db = self.codex / "state_5.sqlite"
        self.pane = {
            "block_id": BLOCK,
            "session_id": SESSION,
            "pid": 123,
            "shell_pid": 12,
            "agent": "codex",
            "cwd": str(self.cwd),
            "native": "none",
        }
        self.snapshot = {"schema_version": 1, "panes": [self.pane]}
        self.env = {
            "HOME": str(self.home),
            "CODEX_HOME": str(self.codex),
            "REX_AGENT_RESTORE_STATE_DIR": str(self.state),
            "PATH": str(self.home) + os.pathsep + os.defpath,
        }
        self.program(
            "rex",
            """
assert '--autostart=false' in sys.argv
if 'whoami' in sys.argv:
    print(json.dumps(dict(endpoint="unix:///test",principal=dict(uid=os.getuid(),transport='unix'))))
else:
    assert 'do' in sys.argv and '--json' in sys.argv
    print((home / "snapshot").read_text())
""",
        )
        self.program(
            "lsof",
            """
print("p123",end="\\0\\n")
for f in (home/"codex/sessions").glob("*.jsonl"):
    print("n"+str(f),end="\\0\\n")
""",
        )
        self.program("ps", f"print('/opt/bin/codex resume {CHAT}')")
        self.program(
            "rex-agent-restore",
            """
assert sys.argv[1:] == ['hook','codex']
data = json.load(sys.stdin)
assert data["source"] == "resume" and data["hook_event_name"] == "SessionStart"
root = Path(os.environ['REX_AGENT_RESTORE_STATE_DIR'])
assert root != home / 'custom state'
panes = root / 'panes'
panes.mkdir(exist_ok=True)
block = os.environ["REX_BLOCK"]
result = dict(version=1,block_id=block,rex_session=os.environ["REX_SESSION"],agent='codex',
              agent_pid=0,chat_id=data['session_id'],cwd=data['cwd'],shell_token='')
(panes/(block.removeprefix("block:")+'.json')).write_text(json.dumps(result))
""",
        )
        self.sql(
            "CREATE TABLE threads(id TEXT, cwd TEXT, source TEXT, archived INT, attached_thread_parent_id TEXT, rollout_path TEXT)"
        )
        self.add_chat(CHAT)

    def program(self, name, code):
        path = self.home / name
        path.write_text(
            f"#!{sys.executable}\nimport json, os, sys\nfrom pathlib import Path\nhome=Path.home()\n"
            + code
            + "\n"
        )
        path.chmod(0o700)

    def sql(self, sql, args=()):
        db = sqlite3.connect(self.db)
        try:
            db.execute(sql, args)
            db.commit()
        finally:
            db.close()

    def add_chat(self, chat):
        path = self.codex / "sessions" / f"rollout-2026-12-01T09-00-00-{chat}.jsonl"
        path.parent.mkdir(exist_ok=True)
        path.touch()
        self.sql(
            "INSERT INTO threads VALUES (?,?,'cli',0,NULL,?)",
            (chat, str(self.cwd), str(path)),
        )

    def run_cli(self, *args, status=0):
        (self.home / "snapshot").write_text(json.dumps(self.snapshot))
        result = subprocess.run(
            [sys.executable, str(SCRIPT), *args],
            env=self.env,
            capture_output=True,
            text=True,
            check=False,
        )
        output = result.stdout + result.stderr
        self.assertEqual(result.returncode, status, output)
        for private in (CHAT, OTHER, BLOCK, str(self.home), "SECRET_TEXT"):
            self.assertNotIn(private, output)
        return output

    def test_capture_verifies_and_saves_the_old_open_thread_once(self):
        self.assertIn("Codex 0/1", self.run_cli(status=1))
        self.assertFalse(self.record.exists())
        self.assertIn("Codex 1/1", self.run_cli("--capture"))
        self.assertEqual(json.loads(self.record.read_text())["chat_id"], CHAT)
        self.assertEqual(self.record.stat().st_mode & 0o777, 0o600)
        before = self.record.stat().st_ino
        self.assertIn("Codex 1/1", self.run_cli("--capture"))
        self.assertEqual(self.record.stat().st_ino, before)

    def test_busy_or_ambiguous_sessions_are_skipped(self):
        self.add_chat(OTHER)
        self.run_cli("--capture", status=1)
        self.assertFalse(self.record.exists())

    def test_two_processes_in_one_project_match_their_own_files(self):
        self.add_chat(OTHER)
        second = "block:33333333-3333-4333-8333-333333333333"
        self.snapshot["panes"].append({**self.pane, "pid": 456, "block_id": second})
        self.program(
            "lsof",
            f"""
for pid,chat in [("456","{OTHER}"),("123","{CHAT}")]:
    if pid in sys.argv[sys.argv.index('-p')+1].split(','):
        print("p"+pid,end="\\0\\n")
        print("n"+str(next((home/"codex/sessions").glob("*"+chat+".jsonl"))),end="\\0\\n")
""",
        )
        self.program(
            "ps",
            f'print("codex resume " + ("{CHAT}" if "123" in sys.argv else "{OTHER}"))',
        )
        result = self.run_cli("--capture", "--json")
        self.assertEqual(json.loads(result), {"Codex": {"saved": 2}})
        for block, chat in [(BLOCK, CHAT), (second, OTHER)]:
            record = self.panes / (block.removeprefix("block:") + ".json")
            self.assertEqual(json.loads(record.read_text())["chat_id"], chat)

    def test_wrong_project_or_non_shell_parent_is_not_captured(self):
        self.pane.update(cwd="/another")
        self.run_cli("--capture", status=1)
        self.pane.update(cwd=str(self.cwd), shell_pid=None)
        self.run_cli("--capture", status=1)
        self.assertFalse(self.record.exists())

    def test_changed_rollout_aborts_publication(self):
        self.add_chat(OTHER)
        self.program(
            "lsof",
            f"""
chat = "{OTHER}" if (home/"switched").exists() else "{CHAT}"
print("p123",end="\\0\\n")
print("n"+str(next((home/"codex/sessions").glob("*"+chat+".jsonl"))),end="\\0\\n")
(home/"switched").touch()
""",
        )
        self.assertIn("changed", self.run_cli("--capture", status=1))
        self.assertFalse(self.record.exists())

    def test_remote_foreign_or_invalid_snapshot_cannot_write(self):
        for reply in [
            {"endpoint": "https://remote", "principal": {"uid": os.getuid()}},
            {
                "endpoint": "unix:///test",
                "principal": {"uid": os.getuid() + 1, "transport": "unix"},
            },
            {
                "endpoint": "unix:///test",
                "principal": {"uid": os.getuid(), "transport": "remote"},
            },
            {"endpoint": None},
        ]:
            self.program("rex", f"print({json.dumps(reply)!r})")
            self.run_cli("--capture", status=2)
        self.assertFalse(self.record.exists())

    def test_bad_block_and_unknown_schema_are_rejected(self):
        self.pane.update(block_id="block:../../elsewhere")
        self.run_cli("--capture", status=2)
        self.snapshot["schema_version"] = 2
        self.run_cli("--capture", status=2)
        self.assertFalse(self.record.exists())

    def test_missing_database_and_failed_process_query(self):
        self.program("lsof", "sys.exit(1)")
        self.run_cli("--capture", status=2)
        self.program("lsof", "sys.exit(0)")
        self.db.unlink()
        self.run_cli("--capture", status=2)
        self.assertFalse(self.record.exists())

    def test_missing_tool_is_a_gap_even_if_there_is_a_record(self):
        self.run_cli("--capture")
        (self.home / "rex-agent-restore").unlink()
        self.assertIn("helper missing", self.run_cli(status=1))

    def test_symlink_is_not_a_record(self):
        self.record.symlink_to(self.home / "outside")
        self.assertIn("invalid", self.run_cli("--capture", status=1))
        self.assertTrue(self.record.is_symlink())

    def test_missing_or_different_explicit_id_is_skipped(self):
        for args in ("--last", OTHER, CHAT + " --extra"):
            with self.subTest(args=args):
                self.program("ps", f"print('codex resume {args}')")
                self.run_cli("--capture", status=1)
                self.assertFalse(self.record.exists())

    def test_archived_attached_or_wrong_directory(self):
        for change in (
            "archived=1",
            "attached_thread_parent_id='parent'",
            "source='exec'",
            "cwd='/other'",
            "rollout_path='other'",
        ):
            with self.subTest(change=change):
                self.sql("DELETE FROM threads")
                self.add_chat(CHAT)
                self.sql("UPDATE threads SET " + change)
                self.run_cli("--capture", status=1)
                self.assertFalse(self.record.exists())

    def test_native_and_unknown_results_never_trigger_capture(self):
        self.pane.update(native="trusted")
        self.assertIn("Codex 1/1", self.run_cli("--capture"))
        self.pane.update(native="unknown")
        self.run_cli("--capture", status=1)
        self.assertFalse(self.record.exists())

    def test_bad_existing_record_is_preserved(self):
        for body in (
            "{SECRET_TEXT",
            "[]",
            json.dumps(
                {
                    "version": 1,
                    "block_id": BLOCK,
                    "agent": "codex",
                    "chat_id": OTHER,
                    "cwd": str(self.cwd),
                }
            ),
            json.dumps(
                {
                    "version": 2,
                    "block_id": BLOCK,
                    "agent": "codex",
                    "chat_id": CHAT,
                    "cwd": str(self.cwd),
                }
            ),
        ):
            self.record.write_text(body)
            self.run_cli("--capture", status=1)
            self.assertEqual(self.record.read_text(), body)

    def test_silent_hook_failure_is_reported(self):
        self.program("rex-agent-restore", "sys.exit(0)")
        self.run_cli("--capture", status=1)
        self.assertFalse(self.record.exists())

    def test_capture_does_not_adopt_callers_codex_session(self):
        self.env["CODEX_THREAD_ID"] = OTHER
        self.run_cli("--capture", status=2)
        self.assertFalse(self.record.exists())
        self.assertIn("Codex 0/1", self.run_cli(status=1))

    def test_restore_does_not_receive_callers_shell_or_provider_variables(self):
        self.env["REX_AGENT_RESTORE_SHELL_TOKEN"] = "other-shell"
        self.env["PROVIDER_SAMPLE"] = "SECRET_TEXT"
        with (self.home / "rex-agent-restore").open("a") as f:
            f.write("assert 'REX_AGENT_RESTORE_SHELL_TOKEN' not in os.environ\n")
            f.write("assert 'PROVIDER_SAMPLE' not in os.environ\n")
        self.run_cli("--capture")

    def test_failed_hook_redacts_output_and_preserves_state(self):
        self.program(
            "rex-agent-restore", "print('SECRET_TEXT',file=sys.stderr); sys.exit(1)"
        )
        self.run_cli("--capture", status=2)
        self.assertEqual(list(self.panes.iterdir()), [])

    def test_invalid_hook_output_is_not_installed(self):
        with (self.home / "rex-agent-restore").open("a") as f:
            f.write("next(panes.glob('*.json')).write_text('not json')\n")
        self.run_cli("--capture", status=1)
        self.assertFalse(self.record.exists())

    def test_unsafe_directory_is_refused(self):
        self.state.chmod(0o755)
        self.assertIn("unsafe state directory", self.run_cli("--capture", status=1))
        self.assertFalse(self.record.exists())

    def test_pane_changes_before_publish(self):
        with (self.home / "rex-agent-restore").open("a") as f:
            f.write(
                "s=home/'snapshot'\ns.write_text(s.read_text().replace('123', '456'))\n"
            )
        self.assertIn("changed", self.run_cli("--capture", status=1))
        self.assertFalse(self.record.exists())

    def test_competing_writer_wins(self):
        with (self.home / "rex-agent-restore").open("a") as f:
            f.write(f"Path({str(self.record)!r}).write_text('concurrent')\n")
        self.run_cli("--capture", status=1)
        self.assertEqual(self.record.read_text(), "concurrent")

    def test_grok_and_opencode_need_current_process(self):
        for kind in ("grok", "opencode"):
            with self.subTest(kind=kind):
                self.pane.update(agent=kind)
                rec = {
                    "version": 1,
                    "block_id": BLOCK,
                    "agent": kind,
                    "chat_id": CHAT,
                    "cwd": str(self.cwd),
                    "agent_pid": 123,
                }
                self.record.write_text(json.dumps(rec))
                self.assertIn("1/1", self.run_cli())
                rec.update(agent_pid=6)
                self.record.write_text(json.dumps(rec))
                self.run_cli(status=1)

    def test_absent_or_unavailable_snapshot(self):
        self.snapshot["panes"] = {}
        self.assertIn("No running", self.run_cli())
        self.program("rex", "print('SECRET_TEXT'); sys.exit(2)")
        self.run_cli(status=2)


if __name__ == "__main__":
    unittest.main()
