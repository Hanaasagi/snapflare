"""Exercise make release against disposable Git repositories and an offline GitHub stand-in."""

import os
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TAG = "v1.2.4+1"
DMG = "SnapFlare-1.2.4.dmg"


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.repo = self.root / "work"
        self.repo.mkdir()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.remote = self.root / "origin.git"
        env = {k: v for k, v in os.environ.items() if not k.startswith(("GIT_", "GH_", "SNAPFLARE_"))
               and k not in ("DRY", "MAKEFLAGS", "MAKEFILES", "MFLAGS", "RELEASE_ARGS")}
        self.env = dict(env, PATH=f"{self.bin}:{os.environ['PATH']}",
                        GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
                        GIT_AUTHOR_EMAIL="test@example.com", GIT_AUTHOR_NAME="Test",
                        GIT_COMMITTER_EMAIL="test@example.com", GIT_COMMITTER_NAME="Test",
                        BASE=str(self.root), REAL_GIT=shutil.which("git"))
        self.run_cmd("git", "init", "--bare", "-q", str(self.remote))
        self.git("init", "-qb", "master")
        self.git("remote", "add", "origin", str(self.remote))
        (self.repo / "Resources").mkdir()
        self.plist = self.repo / "Resources/Info.plist"
        self.plist.write_bytes(plistlib.dumps(dict(CFBundleShortVersionString="1.2.3", CFBundleVersion="7")))
        (self.repo / "scripts").mkdir()
        for name in ("Makefile", "scripts/bump-version.sh", "scripts/release.py", ".gitignore"):
            if (ROOT / name).exists():
                shutil.copy(ROOT / name, self.repo / name)
        # Keep all Git operations local. Only the URL reported to the preflight is synthetic.
        self.command("git", """
if [ "$1 ${2:-}" = "remote get-url" ]; then
    echo git@github.com:example/snapflare.git
else
    exec "$REAL_GIT" "$@"
fi
""")
        for tool in ("uv", "codesign", "hdiutil"):
            self.command(tool, "exit 0")
        self.command("security", """echo '1) ABC "SnapFlare Local Development"' """)
        self.command("lipo", "echo arm64")
        self.command("gh", 'exec python3 "$BASE/github.py" "$@"')
        (self.root / "github.py").write_text(GITHUB)
        self.command("curl", """
while [ "$1" != "-o" ]; do shift; done
cp "$BASE/$(basename "$3")" "$2"
if [ -e "$BASE/corrupt" ]; then echo changed >> "$2"; fi
""")
        self.command("build.sh", """
test "$CONFIG" = release
test -z "${SNAPFLARE_DMG_APP:-}"
test -z "${SNAPFLARE_DMG_OUT_DIR:-}"
test "$PWD" != "$BASE/work"
a=.build/app/SnapFlare.app/Contents
mkdir -p "$a/MacOS"
touch "$a/MacOS/SnapFlare"
cp Resources/Info.plist "$a/Info.plist"
/usr/libexec/PlistBuddy -c "Add :SnapFlareGitCommit string $(git rev-parse --short HEAD)" "$a/Info.plist"
""", self.repo / "scripts")
        self.command("make-dmg.sh", """
test ! -e "$BASE/build-fails"
mkdir -p .build/dmg
echo fake > .build/dmg/SnapFlare-1.2.4.dmg
""", self.repo / "scripts")
        self.git("add", "Makefile", ".gitignore", "scripts", "Resources")
        self.git("commit", "-qm", "initial")
        self.git("push", "-q", "origin", "master")
        self.initial = self.git("rev-parse", "HEAD")

    def command(self, name, body, folder=None):
        tool = (folder or self.bin) / name
        tool.write_text("#!/bin/sh\nset -eu\n" + body + "\n")
        tool.chmod(0o755)

    def run_cmd(self, *cmd, success=True):
        proc = subprocess.run(cmd, cwd=self.repo, env=self.env, text=True, timeout=30,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        self.assertEqual(proc.returncode == 0, success, proc.stdout)
        return proc.stdout.strip()

    def git(self, *args):
        return self.run_cmd("git", *args)

    def release(self, *args, **kw):
        return self.run_cmd("make", "release", "--", *args, **kw)

    def test_preview(self):
        for arg, tag in (("--patch", TAG), ("--minor", "v1.3.0+1"), ("--major", "v2.0.0+1"),
                         ("--build", "v1.2.3+8"), ("1.4.2", "v1.4.2+1")):
            self.assertIn(tag, self.release(arg, "--dry-run"))
        for args in ((), ("1.0.0", "--dry-run"), ("--patch", "--build"), ("--resume",)):
            self.release(*args, success=False)
        self.assertEqual(self.git("rev-parse", "HEAD"), self.initial)
        self.assertEqual(self.git("status", "--porcelain"), "")
        self.assertEqual(self.git("tag"), "")


    def test_draft_resume_and_verify(self):
        self.env.update(CONFIG="debug", SNAPFLARE_DMG_APP="wrong", SNAPFLARE_DMG_OUT_DIR="wrong")
        self.git("tag", "other")
        self.release("--patch", "--draft")
        self.assertTrue((self.root / "draft").exists())
        self.assertFalse((self.root / "published").exists())
        self.assertEqual(self.git("ls-remote", "--tags", "origin", "other"), "")
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", TAG + "^{commit}"))
        self.assertEqual(self.git("status", "--porcelain"), "")
        self.assertFalse((self.repo / ".build/app").exists())
        # A second build must not be needed. A mismatched remote asset blocks publication.
        (self.root / "build-fails").touch()
        remote_image = self.root / DMG
        remote_image.write_text("wrong")
        self.assertIn("mismatched", self.release("--resume", success=False))
        self.assertEqual(remote_image.read_text(), "wrong")
        self.assertFalse((self.root / "published").exists())
        remote_image.write_text("fake\n")
        self.assertIn("Verified both", self.release("--resume"))
        self.assertTrue((self.root / "published").exists())
        self.assertIn("Already published", self.release("--resume"))
        (self.root / "corrupt").touch()
        self.assertIn("download mismatch", self.release("--resume", success=False))

    def test_normal_release(self):
        self.assertIn("Verified both", self.release("--patch"))
        self.assertEqual(self.git("log", "-1", "--format=%s"), "chore(release): 1.2.4")
        self.assertEqual(self.git("cat-file", "-t", TAG), "tag")
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", "origin/master"))
        self.assertIn("未经 Apple 公证", (self.root / "draft").read_text())
        self.assertTrue((self.root / "published").exists())

    def test_resume_from_bump_and_reject_damaged_cache(self):
        self.run_cmd("make", "bump", "--", "--patch")
        self.release("--resume", "--draft")
        (self.repo / ".build/dmg" / TAG / DMG).write_bytes(b"bad")
        self.assertIn("checksum mismatch", self.release("--resume", success=False))
        self.assertFalse((self.root / "published").exists())

    def test_interrupted_upload(self):
        (self.root / "interrupt").touch()
        self.release("1.2.4", success=False)
        self.assertTrue((self.root / DMG).exists())
        self.assertFalse((self.root / "published").exists())
        self.assertIn("Verified both", self.release("--resume"))
        self.assertEqual(self.git("tag"), TAG)
        self.assertEqual(self.git("rev-list", "--count", "HEAD"), "2")

    def test_build_failure_does_not_push(self):
        (self.root / "build-fails").touch()
        self.release("--patch", success=False)
        self.assertEqual(self.git("rev-parse", "origin/master"), self.initial)
        self.assertFalse(self.git("ls-remote", "--tags", "origin"))
        self.assertFalse((self.root / "draft").exists())
        (self.root / "build-fails").unlink()
        self.assertIn("Verified both", self.release("--resume"))

    def test_dirty_tree_and_conflicting_tag(self):
        dirty = self.repo / "local"
        dirty.touch()
        self.assertIn("local changes", self.release("--patch", success=False))
        dirty.unlink()
        self.git("push", "origin", "HEAD:refs/tags/" + TAG)
        self.assertIn("remote tag conflict", self.release("--patch", success=False))
        self.assertEqual(self.git("rev-parse", "HEAD"), self.initial)
        self.assertEqual(self.git("tag"), "")


GITHUB = """
import hashlib, json, os, sys
from pathlib import Path

root = Path(os.environ["BASE"])
args = sys.argv[1:]
tag = "v1.2.4+1"
draft = root / "draft"
published = root / "published"
assets = [dict(name=f.name, size=f.stat().st_size, state="uploaded",
               digest="sha256:" + hashlib.sha256(f.read_bytes()).hexdigest(),
               browser_download_url="https://example.invalid/" + f.name)
          for f in root.glob("SnapFlare-*")]
release = dict(tag_name=tag, id=1, draft=not published.exists(), html_url="https://example.invalid",
               body=draft.read_text() if draft.exists() else "", assets=assets)
if args[:2] == ["repo", "view"]:
    print(json.dumps(dict(viewerPermission="ADMIN", visibility="PUBLIC")))
elif args[0] == "api":
    if args[-1].endswith("/latest"):
        assert published.exists()
        print(json.dumps(release))
    else:
        print(json.dumps([[release] if draft.exists() else []]))
else:
    assert args[0] == "release" and args[2] == tag and not published.exists()
    assert args[3:5] == ["-R", "example/snapflare"]
    if args[1] == "create":
        assert "--draft" in args and "--verify-tag" in args and not draft.exists()
        draft.write_text(args[args.index("--notes") + 1])
    elif args[1] == "upload":
        for path in map(Path, args[5:]):
            with (root / path.name).open("xb") as f:
                f.write(path.read_bytes())
            if (root / "interrupt").exists():
                (root / "interrupt").unlink()
                sys.exit(1)
    elif args[1] == "edit":
        assert "--draft=false" in args and "--latest" in args and len(assets) == 2
        published.touch()
    else:
        sys.exit(1)
"""


if __name__ == "__main__":
    unittest.main()
