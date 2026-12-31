"""Publish a tagged SnapFlare build from a Mac. See make help for examples."""

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BUMP = "scripts/bump-version.sh"
BRANCH = "refs/heads/master"
IDENTITY = "SnapFlare Local Development"


def require(condition, message):
    if not condition:
        raise SystemExit("error: " + message)


def run(*args, capture=False, cwd=ROOT, timeout=120, **kwargs):
    result = subprocess.run(args, check=True, text=True, cwd=cwd, timeout=timeout,
                            stdout=subprocess.PIPE if capture else None, **kwargs)
    return result.stdout.strip() if capture else None


def output(*args):
    return run(*args, capture=True)


def git(*args):
    return output("git", *args)


def arguments():
    parser = argparse.ArgumentParser(prog="make release --", allow_abbrev=False)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("version", nargs="?", metavar="X.Y.Z")
    for arg in ("--major", "--minor", "--patch", "--build", "--resume"):
        mode.add_argument(arg, dest="mode", action="store_const", const=arg)
    parser.add_argument("--dry-run", action="store_true", help="preview without writes or network access")
    parser.add_argument("--draft", action="store_true", help="push and upload, but do not publish")
    args = parser.parse_args(sys.argv[1:] or os.environ.pop("RELEASE_ARGS", "").split())
    if args.version:
        require(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", args.version), "expected X.Y.Z")
    return args


def version_tag(plist):
    with plist.open("rb") as stream:
        info = plistlib.load(stream)
    return f"v{info['CFBundleShortVersionString']}+{info['CFBundleVersion']}"


def repository():
    url = git("remote", "get-url", "--push", "--all", "origin")
    require(url == git("remote", "get-url", "origin"), "origin fetch and push URLs must match")
    match = re.fullmatch(r"(?:git@github\.com:|https://github\.com/|ssh://git@github\.com/)"
                         r"([\w.-]+/[\w.-]+?)(?:\.git)?/?", url)
    require(match, "expected one GitHub push URL for origin")
    return match[1]


def remote_refs(tag):
    lines = git("ls-remote", "--refs", "origin", BRANCH, "refs/tags/" + tag)
    return {ref: sha for sha, ref in (line.split() for line in lines.splitlines())}


def lookup(repo, tag):
    # The list includes drafts for maintainers. A failed request must never mean "no release".
    pages = json.loads(output("gh", "api", "--paginate", "--slurp",
                              f"repos/{repo}/releases?per_page=100"))
    matches = [r for page in pages for r in page if r["tag_name"] == tag]
    require(len(matches) <= 1, f"multiple releases for {tag}")
    return matches[0] if matches else None


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def package(tag, commit, folder, image):
    # Build only the tagged tree. Nothing replaces the developer's .build/app.
    with tempfile.TemporaryDirectory(prefix="snapflare-release-") as tmp:
        src = Path(tmp) / "src"
        run("git", "clone", "--quiet", "--no-hardlinks", "--single-branch", "--branch", tag, ".", src)
        require(output("git", "-C", src, "rev-parse", "HEAD") == commit, "checkout differs from tag")
        env = dict(os.environ, CONFIG="release")
        for key in ("SNAPFLARE_DMG_APP", "SNAPFLARE_DMG_OUT_DIR", "MAKEFLAGS", "MFLAGS", "MAKEFILES"):
            env.pop(key, None)
        run("make", "dmg", cwd=src, env=env, timeout=1200)
        app = src / ".build/app/SnapFlare.app"
        plist = app / "Contents/Info.plist"
        require(version_tag(plist) == tag, "app version differs from tag")
        stamp = plistlib.loads(plist.read_bytes()).get("SnapFlareGitCommit")
        require(stamp == output("git", "-C", src, "rev-parse", "--short", "HEAD"),
                "release app has a missing or dirty Git revision")
        require(output("lipo", "-archs", app / "Contents/MacOS/SnapFlare") == "arm64",
                "the release package requires an Apple silicon build")
        run("codesign", "--verify", "--deep", "--strict", app)
        source = src / ".build/dmg" / image.name
        run("hdiutil", "verify", source)
        # A rebuild can yield different bytes. Keep the exact files for a later --resume.
        folder.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=folder.parent) as staging:
            staged = Path(staging) / image.name
            shutil.copyfile(source, staged)
            staged.with_suffix(".dmg.sha256").write_text(f"{sha256(staged)}  {image.name}\n")
            (Path(staging) / "commit").write_text(commit)
            Path(staging).rename(folder)


def release_notes(image, build, checksum):
    return f"""**macOS 14+ · Apple silicon (arm64) · Build {build}**

Download **{image.name}** and drag SnapFlare into Applications. This build is self-signed and has not been notarized by Apple. macOS may block it on first launch. Verify the download and only proceed if you trust the source. See [Apple’s guide](https://support.apple.com/en-us/102445).

**适用于搭载 Apple 芯片的 Mac，系统要求 macOS 14 或更高版本。**

下载 **{image.name}**，打开后将 SnapFlare 拖到「应用程序」文件夹。此版本使用自签名证书，未经 Apple 公证，首次打开时可能被 macOS 拦截。请确认来源可信并核对下载文件后，再参考 [Apple 官方说明](https://support.apple.com/zh-cn/102445)操作。

### SHA-256

```sh
shasum -a 256 -c {image.name}.sha256
```

`{checksum}`
"""


def check_assets(release, files, partial=False):
    expected = {f.name: f for f in files}
    for asset in release["assets"]:
        path = expected.pop(asset["name"], None)
        require(path and asset["state"] == "uploaded" and asset["size"] == path.stat().st_size
                and asset.get("digest") == "sha256:" + sha256(path),
                f"unexpected or mismatched GitHub asset: {asset['name']}")
    require(partial or not expected, "missing release assets")
    return list(expected.values())


def verify_downloads(release, files):
    check_assets(release, files)
    with tempfile.TemporaryDirectory(prefix="snapflare-download-") as tmp:
        for asset in release["assets"]:
            dest = Path(tmp) / asset["name"]
            run("curl", "-q", "-fsSL", "--proto", "=https", "--retry", "3", "--max-time", "90",
                "-o", dest, asset["browser_download_url"], timeout=400)
            require("sha256:" + sha256(dest) == asset["digest"], f"download mismatch: {dest.name}")
    print("Verified both public downloads:", release["html_url"])


def main():
    args = arguments()
    resume = args.mode == "--resume"
    bump = args.version or args.mode
    tag = version_tag(ROOT / "Resources/Info.plist") if resume else output(BUMP, bump, "--print-tag")
    require(re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+\+[0-9]+", tag), "invalid version tag")
    version, build = tag[1:].split("+")
    ref = "refs/tags/" + tag
    repo = repository()
    folder = ROOT / ".build/dmg" / tag
    image = folder / f"SnapFlare-{version}.dmg"
    checksum = image.with_suffix(".dmg.sha256")
    files = [image, checksum]
    print(f"{'Resume' if resume else 'Bump to'} {tag} → {repo} (origin/master)", flush=True)
    if resume:
        require(git("tag", "--points-at", "HEAD", "--list", tag) == tag
                and git("cat-file", "-t", ref) == "tag", f"HEAD must have annotated tag {tag}")
    else:
        require(not git("tag", "--list", tag) and not folder.exists(), f"{tag} exists locally")
    if args.dry_run:
        print(f"[dry-run] Build {image.relative_to(ROOT)} and SHA-256, push master + {tag}, "
              "upload and verify draft" + ("" if args.draft else ", publish Latest and verify downloads"))
        return

    # Keep the lock until the process exits, including the bump and the final download.
    lock = open(git("rev-parse", "--git-path", "snapflare-release.lock"), "a")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("Another release is already running.")
    require(git("symbolic-ref", "--short", "HEAD") == "master", "run on master")
    require(not git("status", "--porcelain"), "commit or set aside local changes first")
    base = git("rev-parse", "HEAD")
    info = json.loads(output("gh", "repo", "view", repo, "--json", "viewerPermission,visibility"))
    require(info["visibility"] == "PUBLIC" and info["viewerPermission"] in ("ADMIN", "MAINTAIN", "WRITE"),
            "check gh auth status and write access to the public repository")
    refs = remote_refs(tag)
    require(BRANCH in refs, "origin/master is missing")
    run("git", "merge-base", "--is-ancestor", refs[BRANCH], "HEAD")
    require(ref not in refs or (resume and refs[ref] == git("rev-parse", ref)), "remote tag conflict")
    release = lookup(repo, tag)
    require(not release or (resume and ref in refs and folder.exists()),
            "release already exists; refusing to replace it")
    if not folder.exists():
        require(shutil.which("uv"), "install uv first")
        identity = os.environ.get("SNAPFLARE_SIGN_IDENTITY", IDENTITY)
        require(identity != "-" and f'"{identity}"' in output("security", "find-identity", "-p", "codesigning"),
                "set up the local signing identity before releasing")
    if not resume:
        require(git("rev-parse", "HEAD") == base and not git("status", "--porcelain"),
                "local changes during preflight; start again")
        run(BUMP, bump)
    commit = git("rev-parse", "HEAD")
    require(git("rev-parse", ref + "^{commit}") == commit and not git("status", "--porcelain"),
            "tag must point at a clean HEAD")
    print("If interrupted, continue with make release -- --resume" + (" --draft" if args.draft else ""), flush=True)
    if not folder.exists():
        package(tag, commit, folder, image)
    require((folder / "commit").read_text() == commit, "cached build is from a different commit")
    digest = sha256(image)
    require(checksum.read_text() == f"{digest}  {image.name}\n", "cached DMG checksum mismatch")
    notes = release_notes(image, build, digest)
    if release and not release["draft"]:
        print("Already published. Checking downloads only.")
        return verify_downloads(release, files)

    require(git("rev-parse", "HEAD") == commit and git("rev-parse", ref + "^{commit}") == commit
            and repository() == repo, "HEAD, tag or origin changed during packaging")
    run("git", "push", "--atomic", "--no-follow-tags", "origin", f"{commit}:{BRANCH}", f"{ref}:{ref}")
    refs = remote_refs(tag)
    require(refs.get(BRANCH) == commit and refs.get(ref) == git("rev-parse", ref), "remote refs differ")
    if not release:
        run("gh", "release", "create", tag, "-R", repo, "--verify-tag", "--draft", "--title",
            f"SnapFlare {version}", "--notes", notes)
        release = lookup(repo, tag)
    require(release and release["draft"] and digest in release["body"], "unexpected draft or checksum")
    missing = check_assets(release, files, partial=True)
    if missing:
        run("gh", "release", "upload", tag, "-R", repo, *missing, timeout=300)
    draft = lookup(repo, tag)
    require(draft and draft["id"] == release["id"] and draft["draft"] and digest in draft["body"],
            "draft changed before publication")
    check_assets(draft, files)
    if args.draft:
        print("Verified draft:", draft["html_url"])
        return
    require(remote_refs(tag).get(ref) == git("rev-parse", ref), "remote tag changed during upload")
    run("gh", "release", "edit", tag, "-R", repo, "--draft=false", "--latest")
    latest = json.loads(output("gh", "api", f"repos/{repo}/releases/latest"))
    require(latest["id"] == draft["id"] and not latest["draft"], "check the published release on GitHub")
    verify_downloads(latest, files)


if __name__ == "__main__":
    os.environ.update(GH_HOST="github.com", GH_PROMPT_DISABLED="1", GIT_TERMINAL_PROMPT="0")
    try:
        main()
    except (OSError, subprocess.SubprocessError, ValueError, KeyError) as error:
        sys.exit(f"release failed: {error}")
