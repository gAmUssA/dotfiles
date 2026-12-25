"""Exercise launchers using synthetic credentials and substitute external programs."""
import json
import base64
import runpy
from unittest.mock import patch, MagicMock
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
PAIR = json.dumps({"criterion": "Save", "open": "Lost edit", "new": "Edit gone"})


class SecretsTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.home = Path(work.name)
        self.bin = self.home / "bin"
        self.bin.mkdir()
        self.keys = json.loads((ROOT / "op/profiles.json").read_text())
        self.env = {"HOME": str(self.home), "PATH": "/usr/bin:/bin", "UNRELATED": "unwanted"}
        self.env.update({k: "inherited" for group in self.keys.values() for k in group})
        self.log = self.home / "events"
        profiles = self.home / "op/profiles"
        profiles.mkdir(parents=True)
        shutil.copy(ROOT / "op/profiles.json", profiles.parent)
        shutil.copy(ROOT / "op/tavily.sh", profiles.parent)
        for name, keys in self.keys.items():
            (profiles / (name + ".refs")).write_text(
                "".join(f"{key}=op://Fixture/Test Item/credential\n" for key in keys))
        # Relocate only the fixed installation paths in this private copy.
        launcher = (ROOT / "bin/secrets").read_text()
        for old, replacement in [
            ("Path(pwd.getpwuid(os.getuid()).pw_dir)", "ROOT"),
            ('Path("/opt/homebrew/bin")', 'ROOT / "bin"'),
            ('"/usr/bin/osascript"', 'str(ROOT / "bin/dialog")'),
            ('"/usr/bin/security"', 'str(ROOT / "bin/security")'),
        ]:
            self.assertIn(old, launcher)
            launcher = launcher.replace(old, replacement)
        self.command = self.bin / "secrets"
        self.command.write_text(launcher)
        self.command.chmod(0o700)
        jq = shutil.which("jq")
        if not jq:
            self.fail("The launcher tests require jq")
        (self.bin / "jq").symlink_to(jq)
        self.fake("dialog", '''
cat >"$HOME/preview"
echo dialog >> "$HOME/events"
cat "$HOME/answer"
''')
        self.fake("op", '''
[[ $1 == run && $2 == --env-file ]]
if [[ " $* " == *" --no-masking "* ]]; then exit 12; fi
[[ -n "${SECRETS_KEEP:-}" || -z "${UNRELATED:-}" ]]
[[ -z "${OP_SESSION:-}${STRAY_REF:-}" ]]
if env | grep -q '=inherited$'; then exit 11; fi
name=$(basename "$3" .refs)
if [[ "$name" == tavily && "${5:-}" == /bin/bash ]]; then
  [[ $# == 6 && "$6" == "$HOME/op/tavily.sh" ]]
fi
echo "$name" >> "$HOME/events"
[[ ! -f "$HOME/deny" ]] || exit 17
shift
while [[ $1 == --env-file ]]; do
  name=$(basename "$2" .refs)
  while IFS='=' read -r var ref; do
    if [[ $ref == "op://Agents Unattended/"* ]]; then
      if [[ -f "$HOME/token" ]]; then [[ "$OP_SERVICE_ACCOUNT_TOKEN" == "$(cat "$HOME/token")" ]]; fi
    else
      [[ $ref == op://Fixture/* && -z "${OP_SERVICE_ACCOUNT_TOKEN:-}" ]]
    fi
    export "$var=fixture-$name"
  done <"$2"
  shift 2
done
[[ $1 == -- ]]
shift
exec "$@"
''')
        self.fake("security", '''
[[ "$*" == "find-generic-password -a $USER -s op-agents-unattended -w" ]]
echo keychain >>"$HOME/events"
[[ ! -f "$HOME/locked" ]] || exit 36
[[ -f "$HOME/token" ]] || exit 44
cat "$HOME/token"
''')
        self.fake("curl", '''
[[ -z "${TAVILY_API_KEY:-}" && "$*" != *fixture* ]]
read -r header
[[ "$header" == 'Authorization: Bearer fixture-tavily' ]]
[[ "$*" == *"--data-binary @/dev/fd/3 https://api.tavily.com/search" ]]
cat <&3 >"$HOME/request.json"
[[ ! -f "$HOME/offline" ]] || exit 22
echo '{"answer":"correct","results":[]}'
''')
        self.fake("npx", '''
[[ -z "${UNRELATED:-}${GOOGLE_AI_API_KEY:-}${TAVILY_API_KEY:-}" ]]
echo prepare >>"$HOME/events"
package=${3#--package=}
dir="$HOME/${package%@*}"
mkdir -p "$dir/build"
printf '{"name":"%s","version":"%s"}' "${package%@*}" "${package##*@}" > "$dir/package.json"
touch "$dir/build/server.js"
echo "$dir/build/server.js"
''')
        self.fake("node", '''
case "$1" in
  *nanobanana*) [[ "$GOOGLE_AI_API_KEY" == fixture-gemini && -z "${TAVILY_API_KEY:-}" ]] ;;
  *tavily*) [[ "$TAVILY_API_KEY" == fixture-tavily && -z "${GOOGLE_AI_API_KEY:-}" ]] ;;
  *) exit 1 ;;
esac
echo ready
''')
        skill = self.home / ".agents/skills/acr__gamussa__coding-policy__rex-teamlead"
        skill.mkdir(parents=True)
        (skill / "decision-advice.sh").write_text('''
set -eu
[[ $1 == --allow-hosted && $REX_DECISION_PROVIDER == jev ]]
[[ $TYPESAFE_API_KEY == fixture-jev && -z "${TAVILY_API_KEY:-}" ]]
jq -e '.open == "Lost edit"' >/dev/null
echo accepted
''')

    def fake(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/bash\nset -eu\n" + body)
        path.chmod(0o700)

    def launch(self, *args, data="", rc=0):
        p = subprocess.run([self.command, *args], input=data, text=True,
                           env=self.env, capture_output=True, timeout=10)
        self.assertEqual(p.returncode, rc, p.stderr)
        self.assertNotIn("fixture-", p.stdout + p.stderr)
        return p.stdout

    def test_inspection_is_offline(self):
        self.launch("list")
        self.assertIn("inherited", self.launch("status"))
        self.launch("doctor", rc=1)
        self.env = {"PATH": "/usr/bin:/bin"}
        self.launch("doctor")
        self.assertFalse(self.log.exists())

    def test_reject_shell_and_bad_arguments(self):
        for args in [("bash",), ("../jev",), ("gemini", "env"), ("tavily", "x", "-1"),
                     ("jev", "--allow-hosted"), ("tavily-mcp", "sh")]:
            self.launch("run", *args, rc=1)
        self.launch("run", "jev", data='{"raw":"log"}', rc=1)
        self.assertFalse(self.log.exists())

    def test_no_profile_expansion(self):
        path = self.home / "op/profiles/jev.refs"
        with path.open("a") as f:
            f.write("EXTRA=op://Fixture/Test/credential\n")
        self.launch("run", "jev", data=PAIR, rc=1)
        self.assertFalse(self.log.exists())

    def test_approval_happens_before_lookup(self):
        answer = self.home / "answer"
        answer.write_text("Cancel")
        self.launch("run", "jev", data=PAIR, rc=1)
        self.assertEqual(self.log.read_text(), "dialog\n")
        self.assertIn("Lost edit", (self.home / "preview").read_text())
        answer.write_text("Send once")
        self.assertEqual(self.launch("run", "jev", data=PAIR), "accepted\n")
        self.assertEqual(self.log.read_text(), "dialog\ndialog\njev\n")

    def test_image_preview_controls_vault_access(self):
        file = self.home / "redacted.png"
        png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        file.write_bytes(b"bad")
        self.launch("run", "jev-images", file, file, rc=1)
        self.assertFalse(self.log.exists())
        file.write_bytes(base64.b64decode(png))
        answer = self.home / "answer"
        answer.write_text("")
        self.launch("run", "jev-images", file, file, rc=1)
        self.assertEqual(self.log.read_text(), "dialog\n")
        self.assertEqual(json.loads((self.home / "preview").read_text()), [png, png])
        (self.home / "op/jev-images.py").write_text("""
import json,os,sys
assert os.environ["TYPESAFE_API_KEY"] == "fixture-jev"
assert "UNRELATED" not in os.environ
assert len(json.load(sys.stdin)) == 2
print("image comparison")
""")
        answer.write_text(json.dumps([png, png]))
        self.assertEqual(self.launch("run", "jev-images", file, file), "image comparison\n")
        self.assertEqual(self.log.read_text(), "dialog\ndialog\njev\n")

    def test_images_require_both_orders_and_never_redirect(self):
        compare = runpy.run_path(str(ROOT / "op/jev-images.py"))["compare"]
        for scores, expected in [([0.8, 1], "match"), ([0, 0.2], "different"), ([0.9, 0.1], "unclear")]:
            client = MagicMock()
            reply = client.getresponse.return_value
            reply.status = 200
            reply.read.side_effect = [json.dumps({"answers":{"match":{"type":"noul","noul":p}}}) for p in scores]
            with patch.dict(os.environ, {"TYPESAFE_API_KEY": "fixture"}, clear=True), patch(
                    "http.client.HTTPSConnection", return_value=client):
                self.assertEqual(compare(["first", "second"]), expected)
            self.assertEqual([json.loads(c.args[2])["assets"]["ui-first"]["data_base64"]
                              for c in client.request.call_args_list], ["first","second"])
        client.reset_mock()
        reply.status = 302
        with patch.dict(os.environ, {"TYPESAFE_API_KEY": "fixture"}, clear=True), patch(
                "http.client.HTTPSConnection", return_value=client), self.assertRaises(ValueError):
            compare(["first","second"])
        self.assertEqual(client.request.call_count, 1)

    def test_no_cached_fallback(self):
        (self.home / "deny").touch()
        self.launch("run", "tavily", "test", rc=17)
        self.assertEqual(self.log.read_text(), "tavily\n")

    def tavily_request(self, *args):
        self.assertIn("correct", self.launch("run", "tavily", *args))
        return json.loads((self.home / "request.json").read_text())

    def test_tavily(self):
        self.assertIn("--domain", self.launch("run", "tavily", "--help"))
        self.assertFalse(self.log.exists())
        self.assertEqual(self.tavily_request("test"), {
            "query": "test", "max_results": 5, "include_answer": True, "search_depth": "basic",
        })
        self.assertEqual(self.log.read_text(), "tavily\n")
        self.assertEqual(self.tavily_request("test", "20")["max_results"], 20)
        self.assertEqual(self.tavily_request("--", "-term")["query"], "-term")

    def test_tavily_search_failure(self):
        (self.home / "offline").touch()
        self.assertEqual(self.launch("run", "tavily", "x", "--exact", rc=4), "")
        self.assertEqual(self.log.read_text(), "tavily\n")

    def test_tavily_domains_and_exact_phrases(self):
        query = '"VibeKey Driver" macOS "Claude Code"'
        request = self.tavily_request(query, "1", "--domain", "Gamov.IO", "--exact",
                                      "--domain", "docs.github.com", "--domain", "gamov.io")
        self.assertEqual(request, {
            "query": query, "max_results": 1, "include_answer": True, "search_depth": "basic",
            "include_domains": ["gamov.io", "docs.github.com"], "exact_match": True,
        })
        exact = self.tavily_request("VibeKey Driver", "--exact")
        self.assertEqual(exact["query"], '"VibeKey Driver"')
        self.assertIs(exact["exact_match"], True)
        self.assertNotIn("include_domains", exact)
        query = 'Calliope "VS Code" $HOME \\ notes Καλλιόπη'
        scoped = self.tavily_request(query, "--domain", "ai-assisted.engineering")
        self.assertEqual(scoped["query"], query)
        self.assertEqual(scoped["include_domains"], ["ai-assisted.engineering"])
        self.assertNotIn("exact_match", scoped)

    def test_tavily_rejects_invalid_filters_before_lookup(self):
        invalid = [
            (), (" ",), ("x", "0"), ("x", "21"), ("x", "two"), ("x", "1", "2"),
            ("x", "--domain"), ("x", "--domain", "--exact"), ("x", "--other"), ("x", "--ex"),
            ('"open', "--exact"), ('a " " b', "--exact"), ('""', "--exact"),
        ]
        for domain in ("", "localhost", "127.0.0.1", "https://gamov.io", "gamov.io/projects", "x@gamov.io",
                       "gamov.io:443", "a b.com", "*.com", "x..io", "-a.io", "a-.io", "x.io\n",
                       "a" * 64 + ".io", ".".join(["x" * 63] * 4)):
            invalid.append(("x", "--domain", domain))
        for args in invalid:
            with self.subTest(args=args):
                self.launch("run", "tavily", *args, rc=1)
        self.assertFalse(self.log.exists())

    def test_tavily_domain_limit(self):
        flags = [arg for i in range(300) for arg in ("--domain", f"s{i}.example.org")]
        self.assertEqual(len(self.tavily_request("x", *flags)["include_domains"]), 300)
        self.launch("run", "tavily", "x", *flags, "--domain", "another.org", rc=1)
        self.assertEqual(self.log.read_text(), "tavily\n")

    def test_mcp(self):
        for action in ("gemini", "tavily-mcp"):
            self.assertEqual(self.launch("run", action), "ready\n")
        self.assertEqual(self.log.read_text(), "prepare\ngemini\nprepare\ntavily\n")

    def move(self, name):
        path = self.home / f"op/profiles/{name}.refs"
        path.write_text(path.read_text().replace("Fixture", "Agents Unattended"))

    def seen(self, selection, *command):
        """Return the variables a command receives, with values hidden from the output check."""
        out = self.home / "seen"
        self.launch("exec", selection, "--", *(command or ("/bin/bash", "-c")), f'env >"{out}"')
        return dict(line.split("=", 1) for line in out.read_text().splitlines() if "=" in line)

    def test_exec_loads_only_the_named_profiles(self):
        self.env.update(OP_SESSION="x", STRAY_REF="op://Fixture/Other/credential")
        env = self.seen("openai,exa")
        self.assertEqual((env["OPENAI_API_KEY"], env["EXA_API_KEY"]), ("fixture-openai", "fixture-exa"))
        self.assertNotIn("XAI_API_KEY", env)
        self.assertEqual(env["UNRELATED"], "unwanted")
        self.assertEqual(self.log.read_text(), "openai\n")

    def test_exec_keeps_only_named_keys_in_zsh(self):
        self.env["ZDOTDIR"] = str(ROOT)
        env = self.seen("openai", "/bin/zsh", "-c")
        self.assertEqual(env["OPENAI_API_KEY"], "fixture-openai")
        # A key the parent adds later is still removed.
        env = self.seen("openai", "/usr/bin/env", "XAI_API_KEY=stale", "/bin/zsh", "-c")
        self.assertIn("OPENAI_API_KEY", env)
        self.assertNotIn("XAI_API_KEY", env)

    def test_exec_uses_the_service_account_and_hides_its_token(self):
        self.move("openai")
        (self.home / "token").write_text("ops_" + "a" * 800)
        env = self.seen("openai,exa")
        self.assertEqual((env["OPENAI_API_KEY"], env["EXA_API_KEY"]), ("fixture-openai", "fixture-exa"))
        self.assertNotIn("OP_SERVICE_ACCOUNT_TOKEN", env)
        self.assertEqual(self.log.read_text(), "keychain\nopenai\nexa\n")
        self.move("tavily")
        self.assertIn("correct", self.launch("run", "tavily", "test"))

    def test_token_failures(self):
        self.move("openai")
        token = self.home / "token"
        token.write_text("ops_" + "a" * 124)
        self.launch("exec", "openai", "--", "true", rc=1)
        (self.home / "locked").touch()
        self.launch("exec", "openai", "--", "true", rc=1)
        self.assertEqual(self.log.read_text(), "keychain\nkeychain\n")
        (self.home / "locked").unlink()
        token.unlink()
        self.assertEqual(self.seen("openai")["OPENAI_API_KEY"], "fixture-openai")

    def test_exec_rejects_bad_requests_before_lookup(self):
        for args in [("exec",), ("exec", "openai"), ("exec", "openai", "--"), ("exec", "openai", "true"),
                     ("exec", "nope", "--", "true"), ("exec", "", "--", "true"),
                     ("exec", "../jev", "--", "true"), ("exec", "openai,jev", "--", "true"),
                     ("shell", "openai"), ("shell",)]:
            with self.subTest(args=args):
                self.launch(*args, rc=1)
        self.assertFalse(self.log.exists())

    def test_exec_returns_the_exit_status(self):
        self.launch("exec", "openai", "--", "/bin/bash", "-c", "exit 7", rc=7)

    def test_doctor_accepts_loaded_profiles(self):
        self.env = {"PATH": "/usr/bin:/bin", "OPENAI_API_KEY": "x", "SECRETS_KEEP": "OPENAI_API_KEY"}
        self.assertIn("openai: loaded", self.launch("doctor"))
        self.env["XAI_API_KEY"] = "x"
        self.launch("doctor", rc=1)

    def test_zsh_scrubs_inherited_credentials(self):
        self.env["ZDOTDIR"] = str(ROOT)
        for flags in ("-c", "-lc"):
            p = subprocess.run(["/bin/zsh", flags, "env"], capture_output=True,
                               text=True, check=True, env=self.env)
            for group in self.keys.values():
                for key in group:
                    self.assertNotIn(key + "=", p.stdout)
        self.assertFalse(self.log.exists())


if __name__ == "__main__":
    unittest.main()
