"""Run with uv run --no-project python tests/restore.py; never installs apps."""
from pathlib import Path
import json
import os
import plistlib
import subprocess
import tarfile
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
TOOLS = ["curl", "brew", "git", "cargo", "nvim", "osacompile", "swiftc", "codesign", "launchctl", "swift", "defaults", "killall"]
MOCK = '''#!/usr/bin/env python3
import json, os, pathlib, shlex, sys
name = pathlib.Path(sys.argv[0]).name
args = sys.argv[1:]
with open(os.environ["RESTORE_LOG"], "a") as f:
    f.write(json.dumps([name, *args]) + "\\n")
if name == "brew" and args == ["shellenv"]:
    print("export PATH=" + shlex.quote(os.environ["PATH"]))
elif name == "git":
    if args[0] == "clone":
        dest = pathlib.Path(args[-1])
        (dest / ".git").mkdir(parents=True)
        (dest / ".git/origin").write_text(args[-2])
        installer = dest / "macos/finder-app/install.sh"
        installer.parent.mkdir(parents=True)
        installer.write_text("#!/bin/sh\\nexit 0\\n")
    elif "init" in args:
        (pathlib.Path(args[1]) / ".git").mkdir()
    elif "add" in args and "origin" in args:
        (pathlib.Path(args[1]) / ".git/origin").write_text(args[-1])
    elif "status" in args and os.environ.get("RESTORE_DIRTY") == "1":
        print(" M init.lua")
    elif "get-url" in args:
        print((pathlib.Path(args[1]) / ".git/origin").read_text())
    elif args[:4] == ["config", "--global", "--get-all", "include.path"]:
        f = pathlib.Path.home() / ".gitconfig.includes"
        if not f.exists(): sys.exit(1)
        print(f.read_text().strip())
    elif args[:4] == ["config", "--global", "--add", "include.path"]:
        with (pathlib.Path.home() / ".gitconfig.includes").open("a") as f:
            f.write(args[-1] + "\\n")
elif name == "swiftc":
    dest = pathlib.Path(args[args.index("-o") + 1])
    dest.write_text("mock executable")
elif name == "launchctl" and args[0] == "bootout":
    sys.exit(1)
elif name == "curl":
    if os.environ.get("RESTORE_DOWNLOAD_FAIL") == "1": sys.exit(1)
    if args[-1] != "https://codeload.github.com/RohanAdwankar/dotfiles/tar.gz/refs/heads/work":
        sys.exit("Unexpected network request")
    sys.stdout.buffer.write(pathlib.Path(os.environ["RESTORE_ARCHIVE"]).read_bytes())
'''


class RestoreTests(unittest.TestCase):
    def test_shell_works_without_development_folders(self):
        with tempfile.TemporaryDirectory(prefix="portable shell ") as tmp:
            home = Path(tmp)
            binaries = home / ".local/bin"
            binaries.mkdir(parents=True)
            for command in ["git", "newts", "cargo-init-rohan", "cargo"]:
                executable = binaries / command
                executable.write_text('#!/bin/sh\nprintf "%s" "' + command + ':"\nprintf " <%s>" "$@"\nprintf "\\n"\n')
                executable.chmod(0o755)
            commands = home / "commands.zsh"
            commands.write_text('dotfiles status\nn\ncargo init "project with spaces"\ncargo build --locked\n')
            result = subprocess.run(["zsh", "-dfc", 'source "$1"; source "$2"', "restore-test", str(ROOT / ".zshrc"), str(commands)], env={**os.environ, "HOME": str(home)}, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(result.stdout.splitlines(), [
                f"git: <-C> <{ROOT}> <status>", "newts: <>",
                "cargo-init-rohan: <project with spaces>",
                "cargo: <build> <--locked>",
            ])
            self.assertEqual(result.stderr, "")
            python = subprocess.run(["zsh", "-dfc", 'source "$1"; python3 -c "import sys; print(sys.executable)"', "restore-test", str(ROOT / ".zshrc")], env={**os.environ, "HOME": str(home)}, capture_output=True, text=True, check=True)
            self.assertTrue(python.stdout.strip().startswith("/opt/homebrew/"), python.stdout)

    def test_clean_restore_and_rerun_preserve_state(self):
        with tempfile.TemporaryDirectory(prefix="restore tests ") as tmp:
            base = Path(tmp)
            home = base / "new home & settings"
            home.mkdir()
            (home / ".zshrc").write_text("original shell\n")
            mock = base / "commands"
            mock.mkdir()
            for name in TOOLS:
                f = mock / name
                f.write_text(MOCK)
                f.chmod(0o755)
            log = base / "calls.jsonl"
            env = {**os.environ, "HOME": str(home), "PATH": str(mock) + ":" + os.environ["PATH"], "RESTORE_LOG": str(log)}
            for _ in range(2):
                result = subprocess.run(["bash", str(ROOT / "macos.sh")], cwd=base, env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertEqual((home / ".zshrc").resolve(), ROOT / ".zshrc")
            self.assertEqual((home / ".zshrc.before-restore").read_text(), "original shell\n")
            self.assertEqual((home / ".local/bin/wmux").read_bytes(), (ROOT / "bin/arm64/wmux").read_bytes())
            agent = plistlib.loads((home / "Library/LaunchAgents/local.thumbwheel-desktops.plist").read_bytes())
            self.assertEqual(agent["ProgramArguments"][2], str(home / "Applications/Thumbwheel Desktops.app"))
            calls = [json.loads(line) for line in log.read_text().splitlines()]
            self.assertEqual(sum(c[:2] == ["git", "clone"] for c in calls), 2)
            self.assertEqual(sum(c[:3] == ["brew", "bundle", "install"] for c in calls), 4)
            self.assertEqual(sum(c[:2] == ["launchctl", "bootstrap"] for c in calls), 2)
            self.assertEqual((home / ".gitconfig.includes").read_text().splitlines(), [str(ROOT / "gitconfig")])
            nvim = next(c for c in calls if c[0] == "nvim")
            self.assertIn(str(home / ".config/nvim/init.lua"), nvim)
            self.assertIn(str(ROOT / "restore-nvim.lua"), nvim)
            # A subsequent restore must not discard new source changes.
            env["RESTORE_DIRTY"] = "1"
            count = len(calls)
            r = subprocess.run(["bash", str(ROOT / "macos.sh")], cwd=base, env=env, capture_output=True, text=True)
            self.assertNotEqual(r.returncode, 0)
            self.assertIn("Preserving local changes", r.stderr)
            later = [json.loads(line) for line in log.read_text().splitlines()][count:]
            self.assertFalse(any("checkout" in call for call in later))

    def test_preference_merge_and_typed_values(self):
        domain = "local.dotfiles.restore-test"
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "any-host").mkdir()
            (root / "current-host").mkdir()
            values = {"flag": True, "number": 7, "array": ["alpha", "beta"], "nested": {"color": "blue"}}
            (root / "any-host" / (domain + ".plist")).write_bytes(plistlib.dumps(values))
            subprocess.run(["defaults", "write", domain, "keep", "untouched"], check=True)
            try:
                for _ in range(2):
                    subprocess.run(["swift", str(ROOT / "restore-preferences.swift"), str(root)], check=True, capture_output=True)
                result = subprocess.run(["defaults", "export", domain, "-"], check=True, capture_output=True)
                self.assertEqual(plistlib.loads(result.stdout), {**values, "keep": "untouched"})
            finally:
                subprocess.run(["defaults", "delete", domain], check=True)

    def test_standalone_script_downloads_restore_payload(self):
        with tempfile.TemporaryDirectory(prefix="standalone restore ") as tmp:
            base = Path(tmp)
            home = base / "home"
            home.mkdir()
            script = base / "macos.sh"
            script.write_bytes((ROOT / "macos.sh").read_bytes())
            archive = base / "dotfiles.tar.gz"
            with tarfile.open(archive, "w:gz") as tar:
                files = subprocess.run(["git", "-C", str(ROOT), "ls-files", "--cached", "--others", "--exclude-standard", "-z"], capture_output=True, check=True).stdout
                for name in files.split(b"\0"):
                    if name:
                        path = Path(os.fsdecode(name))
                        tar.add(ROOT / path, arcname="dotfiles/" + str(path), recursive=False)
            mock = base / "commands"
            mock.mkdir()
            for name in TOOLS:
                f = mock / name
                f.write_text(MOCK)
                f.chmod(0o755)
            env = {**os.environ, "HOME": str(home), "PATH": str(mock) + ":" + os.environ["PATH"], "RESTORE_LOG": str(base / "calls"), "RESTORE_ARCHIVE": str(archive)}
            failed = subprocess.run(["bash", str(script)], cwd=base, env={**env, "RESTORE_DOWNLOAD_FAIL": "1"}, capture_output=True, text=True)
            self.assertNotEqual(failed.returncode, 0)
            self.assertFalse((home / "dotfiles").exists())
            for _ in range(2):
                result = subprocess.run(["bash", str(script)], cwd=base, env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertTrue((home / ".zshrc").samefile(home / "dotfiles/.zshrc"))
            self.assertTrue((home / "dotfiles/.git").is_dir())
            self.assertEqual((home / ".local/bin/wmux").read_bytes(), (ROOT / "bin/arm64/wmux").read_bytes())

    def test_snapshot_contains_no_work_endpoints(self):
        for path in [ROOT / ".zshrc", *list((ROOT / "preferences").rglob("*.plist"))]:
            text = path.read_text().lower()
            for private in ["nvidia.com", "gitlab-master", "/users/radwankar", "bridge/.env", "xoxb-", "xoxp-"]:
                self.assertNotIn(private, text, str(path))
        for path in (ROOT / "preferences").rglob("*.plist"):
            self.assertIsInstance(plistlib.loads(path.read_bytes()), dict)


if __name__ == "__main__":
    unittest.main()
