"""Build, test and publish the game. This PC does the work, GitHub keeps the result.

  python scripts/release.py beta 0.10.0-beta.1     build and test HEAD, publish it on the beta branch
  python scripts/release.py beta 0.10.0-beta.1 --dry-run     the same, but nothing leaves this PC
  python scripts/release.py promote 0.10.0-beta.1  make that exact tested build the main version 0.10.0

Everything is built from a clean checkout of the commit, so a file that exists
only on this PC breaks the release here and not on the next PC.
GitHub gets one commit per release, without the local working history.
"""
import argparse, hashlib, json, os, re, shutil, subprocess, sys, tempfile, time, zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("CONFETTI_GODOT") or os.path.join(
    os.environ["LOCALAPPDATA"], "ConfettiBuildTools", "Godot_v4.6.3-stable_win64_console.exe")
REPO = "Dytschgo/confetti-afterparty"
PUSH = "git@github.com:%s.git" % REPO
NAME = "Confetti Afterparty"
MAIL = "confetti-afterparty@users.noreply.github.com"
VERSION = r"\d+\.\d+\.\d+"
SECRETS = r"gh[opsu]_[A-Za-z0-9]{30}|github_pat_|sk-[A-Za-z0-9_-]{24}|AKIA[0-9A-Z]{16}|AIza[0-9A-Za-z_-]{30}|BEGIN [A-Z ]*PRIVATE KEY"


def run(*args, cwd=ROOT, env=None, ok=(0,)):
    done = subprocess.run([str(a) for a in args], cwd=cwd, env=env, text=True, encoding="utf-8",
                          errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if done.returncode not in ok:
        sys.exit("STOPPED at: %s\n%s" % (" ".join(map(str, args))[:200], done.stdout[-3000:]))
    return done.stdout.strip()


def step(text):
    print("%s  %s" % (time.strftime("%H:%M:%S"), text), flush=True)


def private_text():
    """Nothing private may be in a public file."""
    words = [re.escape(w) for w in (os.environ.get("USERNAME", ""), run("git", "config", "user.email")) if len(w) > 3]
    found = run("git", "grep", "-lIiE", "|".join(words), "HEAD", ok=(0, 1)) if words else ""
    found += run("git", "grep", "-lIE", SECRETS, "HEAD", "--", ".", ":!scripts/release.py", ok=(0, 1))
    if found:
        sys.exit("STOPPED: private text in\n" + found)


def snapshot(version):
    run("git", "fetch", "origin")
    heads = run("git", "for-each-ref", "--format=%(refname:short)", "refs/remotes/origin").split()
    parent = "origin/beta" if "origin/beta" in heads else "origin/main"
    env = dict(os.environ, GIT_AUTHOR_NAME=NAME, GIT_AUTHOR_EMAIL=MAIL, GIT_COMMITTER_NAME=NAME, GIT_COMMITTER_EMAIL=MAIL)
    return run("git", "commit-tree", "HEAD^{tree}", "-p", parent, "-m", "%s %s" % (NAME, version), env=env)


def build(commit, version, tests):
    work = Path(tempfile.mkdtemp(prefix="confetti-release-"))
    source, out = work / "source", work / "out"
    out.mkdir()
    step("clean checkout in %s" % work)
    run("git", "worktree", "add", "--detach", source, commit)
    try:
        step("import")
        run(GODOT, "--headless", "--path", source, "--import")
        run("git", "checkout", "-q", "HEAD", "--", "default_bus_layout.tres", cwd=source)
        if tests:
            step("all tests")
            print(run(sys.executable, "scripts/check_all.py", "--jobs", "4", cwd=source)[-400:])
        step("export")
        exe = out / "ConfettiAfterparty.exe"
        run(GODOT, "--headless", "--path", source, "--export-release", "Windows Desktop", exe)
        if not exe.is_file() or exe.stat().st_size < 100_000_000:
            sys.exit("STOPPED: the export made no complete game")
        step("start the finished game three ways")
        profile = work / "profile"
        profile.mkdir()
        env = dict(os.environ, APPDATA=str(profile))
        for way in ([], ["--factory-playtest"], ["--boss-playtest"]):
            log = run(exe, "--headless", "--audio-driver", "Dummy", "--quit-after", "400", "--", *way, env=env)
            if "SCRIPT ERROR" in log:
                sys.exit("STOPPED: script error in the finished game\n" + log[-2000:])
        digest = hashlib.sha256(exe.read_bytes()).hexdigest().upper()
        (out / "build.json").write_text(json.dumps({"version": version, "commit": commit,
            "revision": run("git", "rev-parse", "HEAD"), "sha256": digest, "tested": tests}, indent=2))
        pack = work / ("ConfettiAfterparty-%s-windows.zip" % version)
        with zipfile.ZipFile(pack, "w", zipfile.ZIP_DEFLATED, compresslevel=3) as z:
            for f in (exe, out / "build.json"):
                z.write(f, "ConfettiAfterparty/" + f.name)
        return work, pack, digest
    finally:
        run("git", "worktree", "remove", "--force", source, ok=(0, 128, 255))
        run("git", "worktree", "prune")


def beta(a):
    if not re.fullmatch(VERSION + r"-beta\.\d+", a.version):
        sys.exit("A beta is named like 0.10.0-beta.1")
    if run("git", "status", "--porcelain"):
        sys.exit("STOPPED: commit your changes first")
    private_text()
    commit = snapshot(a.version)
    work, pack, digest = build(commit, a.version, not a.skip_tests)
    if a.dry_run:
        step("dry run, nothing published: %s" % pack)
        return
    step("publish")
    tag = "v" + a.version
    run("git", "push", "--atomic", PUSH, commit + ":refs/heads/beta", commit + ":refs/tags/" + tag)
    notes = a.notes or "Test version."
    notes += "\n\nSHA-256 of the game: `%s`\n\n%s" % (digest, "All automated tests passed on this exact version."
        if not a.skip_tests else "Automated tests were skipped for this build: " + a.skip_tests)
    run("gh", "release", "create", tag, pack, "-R", REPO, "--verify-tag", "--prerelease", "--title", "Beta " + a.version, "--notes", notes)
    shutil.rmtree(work)
    step("published https://github.com/%s/releases/tag/%s" % (REPO, tag))


def promote(a):
    """The main version is the very file that was tested as a beta, never a new build."""
    source, version = "v" + a.version, a.version.split("-")[0]
    run("git", "fetch", "origin")
    commit = run("gh", "api", "repos/%s/commits/%s" % (REPO, source), "--jq", ".sha")
    with tempfile.TemporaryDirectory(prefix="confetti-promote-") as folder:
        run("gh", "release", "download", source, "-R", REPO, "-D", folder)
        old = next(Path(folder).glob("*.zip"))
        with zipfile.ZipFile(old) as z:
            info = json.loads(z.read("ConfettiAfterparty/build.json"))
            digest = hashlib.sha256(z.read("ConfettiAfterparty/ConfettiAfterparty.exe")).hexdigest().upper()
        if digest != info["sha256"] or info["commit"] != commit:
            sys.exit("STOPPED: the download is not the build that was tested")
        if not info["tested"] and not a.untested:
            sys.exit("STOPPED: this beta skipped its tests. Add --untested \"reason\" to publish it anyway")
        pack = old.rename(old.with_name("ConfettiAfterparty-%s-windows.zip" % version))
        # A plain push: GitHub refuses it if main holds something this beta does not.
        run("git", "push", "--atomic", PUSH, commit + ":refs/heads/main", commit + ":refs/tags/v" + version)
        notes = (a.notes or "Main version.") + "\n\nSame file as %s. SHA-256 of the game: `%s`" % (source, digest)
        run("gh", "release", "create", "v" + version, pack, "-R", REPO, "--verify-tag", "--latest", "--title", "%s %s" % (NAME, version), "--notes", notes)
    step("published https://github.com/%s/releases/tag/v%s" % (REPO, version))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    s = p.add_subparsers(dest="what", required=True)
    b = s.add_parser("beta"); b.add_argument("version"); b.add_argument("--notes")
    b.add_argument("--dry-run", action="store_true"); b.add_argument("--skip-tests", metavar="REASON")
    m = s.add_parser("promote"); m.add_argument("version"); m.add_argument("--notes"); m.add_argument("--untested", metavar="REASON")
    a = p.parse_args()
    {"beta": beta, "promote": promote}[a.what](a)
