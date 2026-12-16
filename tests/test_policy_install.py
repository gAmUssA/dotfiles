# /// script
# requires-python = ">=3.11"
# dependencies = ["tomlkit==0.13.3"]
# ///
"""Offline checks for native policy registration and skill ownership."""
import json
from pathlib import Path
import runpy
import tempfile
import tomllib
import unittest

REPO = Path(__file__).resolve().parents[1]
api = runpy.run_path(str(REPO / "agents/policy-install.py"))


class PolicyInstall(unittest.TestCase):
    def test_repeat_preserves_existing_commands_and_state(self):
        fixture = """
[features]
hooks=true
[[hooks.Stop]]
[[hooks.Stop.hooks]]
type="command"
command="echo keep"
[[hooks.Stop.hooks]]
type="command"
command='bash "/test/.tessl/plugins/gamussa/coding-policy/hooks/rex-team-stop.sh"'
[[hooks.SessionStart]]
[[hooks.SessionStart.hooks]]
type="command"
command='tessl hook run --plugin-path="/test/.tessl/plugins/gamussa/coding-policy"'
[hooks.state.example]
value="untouched"
"""
        for old in ("", fixture):
            new = api["configure"](old)
            self.assertEqual(api["configure"](new), new)
            self.assertNotIn(".tessl", new)
            hooks = tomllib.loads(new)["hooks"]
            for event, size in (("Stop", 2), ("SessionStart", 1)):
                commands = [h["command"] for g in hooks[event] for h in g["hooks"]]
                self.assertEqual(sum("policy-hook.sh" in c for c in commands), size)
            if old:
                self.assertIn("echo keep", new)
                self.assertEqual(hooks["state"]["example"]["value"], "untouched")

    def test_only_retires_links_to_this_package(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            root = home / "fixture"
            dest = home / ".codex/skills"
            dest.mkdir(parents=True)
            old = dest / "tessl__rex-teamlead"
            old.symlink_to(home / ".tessl/plugins/gamussa/coding-policy/skills/rex-teamlead")
            other = dest / "tessl__other"
            other.symlink_to(home / "unrelated")
            for agent in (".codex", ".claude", ".cursor"):
                skill = root / agent / "skills" / (api["PREFIX"] + "rex-teamlead")
                skill.mkdir(parents=True)
                (skill / "SKILL.md").touch()
            backup = home / "backup"
            backup.mkdir()
            for _ in range(2):
                api["link_skills"](home, root, backup)
            self.assertFalse(old.is_symlink())
            self.assertTrue(other.is_symlink())
            self.assertTrue((backup / ".codex" / old.name).is_symlink())
            self.assertTrue((dest / (api["PREFIX"] + "rex-teamlead") / "SKILL.md").is_file())

    def test_native_claude_groups_keep_moshi_last(self):
        settings = json.loads((REPO / "claude/settings.json").read_text())
        for event, count in (("Stop", 2), ("SessionStart", 1)):
            commands = [h["command"] for g in settings["hooks"][event] for h in g["hooks"]]
            self.assertEqual(sum("policy-hook.sh" in c for c in commands), count)
            self.assertIn("moshi", commands[-1])


if __name__ == "__main__":
    unittest.main()
