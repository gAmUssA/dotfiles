# /// script
# requires-python = ">=3.11"
# dependencies = ["tomlkit==0.13.3"]
# ///
"""Install published machine guidance and register native Codex hooks once."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import tomllib

import tomlkit

PACKAGE = "github:gamussa/coding-policy"
PREFIX = "acr__gamussa__coding-policy__"
COMMAND = 'bash "$HOME/projects/dotfiles/agents/policy-hook.sh" '
HANDLERS = {"SessionStart": {"session-start.sh": "start"},
            "Stop": {"stop-handoff-hygiene.sh": "handoff", "rex-team-stop.sh": "rex"}}


def configure(text):
    config = tomlkit.parse(text)
    if "hooks" not in config:
        config["hooks"] = tomlkit.table()
    for event, handlers in HANDLERS.items():
        hooks = config["hooks"]
        if event not in hooks:
            hooks[event] = tomlkit.aot()
        pending = set(handlers.values())
        for group in hooks[event]:
            for hook in group.get("hooks", []):
                command = hook.get("command", "")
                if "/.tessl/plugins/gamussa/coding-policy" in command:
                    for filename, action in handlers.items():
                        if filename in command or (event == "SessionStart" and "tessl hook run" in command):
                            command = COMMAND + action
                            hook["command"] = command
                            break
                for action in handlers.values():
                    if command == COMMAND + action:
                        pending.discard(action)
        if pending:
            entry = tomlkit.table()
            entry["hooks"] = [{"type": "command", "command": COMMAND + action}
                              for action in handlers.values() if action in pending]
            hooks[event].append(entry)
    result = tomlkit.dumps(config)
    tomllib.loads(result)
    return result


def replace(path, text, backup):
    if path.is_symlink():
        raise SystemExit(f"Review the symlink at {path} before changing its target.")
    if path.exists():
        if path.read_text() == text:
            return
        shutil.copy2(path, backup / path.parent.name / path.name)
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as tmp:
        tmp.write(text)
    os.replace(tmp.name, path)


def link_skills(home, root, backup):
    planned = []
    for agent in (".agents", ".codex", ".claude", ".cursor", ".copilot", ".vscode"):
        dest = home / agent / "skills"
        source = root / (agent if agent in (".claude", ".cursor") else ".codex") / "skills"
        skills = sorted(source.glob(PREFIX + "*"))
        if not skills or not (source / (PREFIX + "rex-teamlead") / "SKILL.md").is_file():
            raise SystemExit(f"Missing realized policy skills under {source}")
        for skill in skills:
            target = dest / skill.name
            if target.is_symlink() and target.resolve() == skill.resolve():
                continue
            if target.exists() or target.is_symlink():
                raise SystemExit(f"Refusing to replace an independent install at {target}")
            planned.append((target, skill))
    for target, skill in planned:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.symlink_to(skill, target_is_directory=True)
    for old in home.glob(".*/skills/tessl__*"):
        if old.is_symlink() and old.resolve().parent == (home / ".tessl/plugins/gamussa/coding-policy/skills").resolve():
            dest = backup / old.parent.parent.name
            dest.mkdir(exist_ok=True)
            (dest / old.name).symlink_to(old.resolve(), target_is_directory=True)
            old.unlink()


def main():
    home = Path.home()
    root = home / ".local/share/coding-policy/acr"
    for script in ("session-start.sh", "stop-handoff-hygiene.sh", "rex-team-stop.sh"):
        if not (home / "projects/coding-policy/hooks" / script).is_file():
            raise SystemExit("Restore ~/projects/coding-policy before enabling hooks.")
    if not (home / "projects/dotfiles/agents/policy-hook.sh").is_file():
        raise SystemExit("Restore ~/projects/dotfiles before enabling hooks.")
    root.mkdir(parents=True, exist_ok=True)
    if not (root / ".git").exists():
        subprocess.run(["git", "init", "-q"], cwd=root, check=True)
    if not (root / "CLAUDE.md").exists():
        (root / "CLAUDE.md").write_text("@AGENTS.md\n")
    subprocess.run(["acr", "install", PACKAGE, "--non-interactive", "--freshness", "none",
                    "--agent", "codex", "--agent", "claude-code", "--agent", "copilot",
                    "--agent", "cursor"], cwd=root, check=True)
    subprocess.run(["acr", "check"], cwd=root, check=True)
    state = home / ".local/state/coding-policy"
    state.mkdir(mode=0o700, parents=True, exist_ok=True)
    backup = Path(tempfile.mkdtemp(dir=state, prefix="before-acr-"))
    config = home / ".codex/config.toml"
    updated = configure(config.read_text() if config.exists() else "")
    link_skills(home, root, backup)
    for subdir, name in ((".codex", "AGENTS.md"), (".claude", "CLAUDE.md"),
                         (".copilot", "copilot-instructions.md")):
        (backup / subdir).mkdir(exist_ok=True)
        path = home / subdir / name
        previous = path.read_text() if path.exists() else ""
        notice = "Read [coding policy](../.local/share/coding-policy/acr/AGENTS.md) when the project has no ACR policy."
        if subdir == ".claude":
            notice = "@../.local/share/coding-policy/acr/CLAUDE.md"
        lines = [line for line in previous.splitlines()
                 if line.strip() != "# Agent Rules <!-- tessl-managed -->" and
                 not line.startswith("@../.tessl/RULES.md")]
        if notice not in lines:
            lines.extend(["", notice])
        replace(path, "\n".join(lines).strip() + "\n", backup)
    replace(config, updated, backup)
    print(f"Installed policy. Backups: {backup}. Review new commands in Codex /hooks.")


if __name__ == "__main__":
    main()
