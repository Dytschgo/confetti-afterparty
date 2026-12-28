"""Offline checks for public beta snapshots and previously tested ZIPs."""
import os
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import release


class LocalSaves(unittest.TestCase):
    nonce = "0123456789abcdef01234567"
    token = "1234-" + nonce
    prior = "prior-1-" + "a" * 64 + "-" + "b" * 64
    folder = "custom saves/collection06-v3/campaigns/00000001/"
    writer = folder + ".writer-" + token
    local = [
        "journey-0.save", folder + "journey-1.save.writing-0123456789ab",
        "hotel/shift-1.save", "hotel/shift-0.save.writing",
        "grand-tour-v1/tour-0.save", "grand-tour-v1/tour-1.save.writing",
        folder + f".journey-conflict-{nonce}/{prior}",
        folder + f".journey-publish/{token}/{prior}",
        folder + f".journey-publish-{token}/{token}/{prior}",
        writer, writer + ".reap", writer + ".reap-" + nonce,
    ]
    public = [
        "verify/fixtures/old_saves_36dc407.json.gz", "game/campaign/journey.gd",
        "verify/focused/concurrent_save.gd", "docs/journey-0.save.md", "other.save",
        "docs/.journey-publish-notes/readme.md", "docs/.journey-conflict-guide/readme.md",
        ".writer-2026-notes.md", writer + ".md", "docs/prior-1-notes",
    ]

    def test_git_ignores_only_local_artifacts(self):
        with tempfile.TemporaryDirectory() as repo, patch.dict(
            os.environ, GIT_DIR=str(Path(repo) / "hook.git"), GIT_WORK_TREE=repo
        ):
            # A hook's Git environment can redirect even "git init" outside cwd.
            env = {k: v for k, v in os.environ.items() if not k.upper().startswith("GIT_")}
            release.run("git", "init", "-q", "--template=", cwd=repo, env=env)
            self.assertTrue((Path(repo) / ".git/HEAD").is_file())
            self.assertFalse((Path(repo) / "hook.git").exists())
            (Path(repo) / ".gitignore").write_bytes((release.ROOT / ".gitignore").read_bytes())
            ignored = release.run("git", "-c", "core.excludesFile=", "check-ignore", "--no-index",
                                  "--", *self.local, *self.public, cwd=repo, env=env)
            self.assertCountEqual(ignored.splitlines(), self.local)

    def test_committed_saves_stop_preflight_before_content_checks(self):
        for path in self.local + ["custom saves/JOURNEY-1.SAVE", self.writer.upper()]:
            with self.subTest(path=path), patch.object(release, "run", return_value=f"main.gd\0{path}\0") as run:
                with self.assertRaisesRegex(SystemExit, "local save") as stop:
                    release.private_text()
                run.assert_called_once_with("git", "ls-tree", "-rz", "--name-only", "HEAD")
                self.assertNotIn(path, str(stop.exception))

    def test_source_and_archived_fixtures_pass_preflight(self):
        def command(*args, **kwargs):
            return "\0".join(self.public) + "\0" if args[1] == "ls-tree" else ""

        with patch.object(release, "run", side_effect=command), patch.object(release.os, "environ", {}):
            release.private_text()


class BetaRelease(unittest.TestCase):
    pack = Path("tested build.zip").resolve()
    version = "0.10.0-beta.42"
    commit = "a" * 40

    def from_zip(self, *, publish, dry_run=False):
        args = SimpleNamespace(version=self.version, from_zip=self.pack, publish=publish,
                               dry_run=dry_run, skip_tests=None, notes=None, exhaustive=False)

        def command(*args):
            return "origin/main\norigin/beta" if args[:2] == ("git", "for-each-ref") else ""

        with (
            patch.object(release, "run", side_effect=command) as run,
            patch.object(release, "private_text") as private,
            patch.object(release, "tested_zip", return_value=(self.commit, "B" * 64)) as verify,
            patch.object(release, "build", side_effect=AssertionError("unexpected rebuild")),
            patch.object(release, "step"),
        ):
            release.beta(args)
        private.assert_called_once_with()
        verify.assert_called_once_with(self.pack, self.version, "origin/beta", exhaustive=False)
        return [call.args for call in run.call_args_list]

    def test_verification_without_publish_stays_local(self):
        for dry_run in (False, True):
            with self.subTest(dry_run=dry_run):
                commands = self.from_zip(publish=False, dry_run=dry_run)
                self.assertEqual([cmd[:2] for cmd in commands], [("git", "status"), ("git", "for-each-ref")])

    def test_publish_targets_beta_and_uses_the_verified_snapshot_and_zip(self):
        status, fetch, refs, push, create = self.from_zip(publish=True)
        self.assertEqual(status, ("git", "status", "--porcelain"))
        self.assertEqual(fetch, ("git", "fetch", "origin"))
        self.assertEqual(refs[:2], ("git", "for-each-ref"))
        tag = "v" + self.version
        self.assertEqual(push, ("git", "push", "--atomic", release.PUSH,
                                self.commit + ":refs/heads/beta", self.commit + ":refs/tags/" + tag))
        self.assertEqual(create[:7], ("gh", "release", "create", tag, self.pack, "-R", release.REPO))
        self.assertIn("--verify-tag", create)
        self.assertIn("--prerelease", create)
        self.assertEqual(create.count("--target"), 1)
        self.assertEqual(create[create.index("--target") + 1], "beta")
        self.assertNotIn("--latest", create)


if __name__ == "__main__":
    unittest.main()
