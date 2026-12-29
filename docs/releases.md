# Versions and releases

GitHub holds everything needed to continue on another PC: the game, its assets, the Blender scripts, the tests and the finished builds. This PC builds; there is no separate build server.

| Branch | What it holds |
| --- | --- |
| `main` | The version players get. Only a tested beta that was played and approved. |
| `beta` | The version being tried out. |

Each finished build is on the [releases page](https://github.com/Dytschgo/confetti-afterparty/releases) as a zip: unpack it and start `ConfettiAfterparty.exe`. Betas are marked as pre-release.

## Build and test locally

While editing, run `python -B scripts/check.py changed`, then `python -B scripts/playtest.py` for a [local Windows build](../README.md#try-your-edits-on-windows). Never distribute the playtest EXE.

For a tested beta, commit your changes and start from a clean checkout with the editor and templates installed. Use your intended version below. **Keep `--dry-run` for a local ZIP. A plain `beta` build publishes to GitHub.**

```powershell
python scripts/test_check_all.py
python scripts/test_windows_package.py
pwsh -NoProfile -File scripts/test-focused-selection.ps1
python -B scripts/release.py beta 0.10.0-beta.1 --dry-run
```

The dry run reads local Git refs without fetching, pushing or creating a GitHub release. It checks for private text, builds from a fresh archive of the committed tree and prints the temporary directory. The editor uses an isolated profile with copies of the installed Windows templates.

The archive can reuse only verified asset imports from the local release cache when the Godot binaries and import inputs match. Godot still runs `--editor --import`. The build reruns the tests, export and packaged checks.

Betas default to the [smart full test](focused-tests.md#smart-full-test) with `check_all.py --full --no-retry`. The archive has no Git history, so it runs the clean baseline. Before export, the build checks `checks/summary.json` and `checks/coverage.json` against the expected cases. Each build uses fresh results and isolated saves.

For **every ordinary and long case**, use `python scripts/release.py beta 0.10.0-beta.1 --dry-run --exhaustive`. This runs `check_all.py --all --no-retry`. Neither mode accepts a short gate or a partial run.

Both modes default to three workers on Windows. The `--jobs` limit also applies to the four packaged startup checks. Use `--jobs 1` to run them one at a time. Import, tests, export and packaged checks share the [15% CPU hard cap](focused-tests.md#cpu-and-workers). Adjust it with `--cpu-percent`. Only the test runner is timed. An overrun alone does not block export.

The package checker inspects the Windows executable immediately after export. The runner starts the packaged campaign, factory, boss and maxed practice headlessly with Dummy audio, separate application data and explicit disposable save paths. It checks the console, engine logs, packaged scenes and the campaign's new save directory. The `--boss-maxed` route must reach the arena with twelve mastered skills, both aids, full reserve and a charged meter without creating a campaign profile. A logged engine error stops the build even when Godot exits successfully.

After those four starts, every tested build runs `python scripts/verify_windows_game.py "<path to ConfettiAfterparty.exe>"`. The check plays a new game on a byte-identical copy, buys skills, then uses Continue in a fresh process with the same temporary save. Both phases must pass before the ZIP is created. The release saves the playthrough output in `windows-game.txt` next to the test logs. Set `$env:CONFETTI_TEST_VERBOSE = '1'` before building to capture verbose case logs for [ObjectDB warning review](focused-tests.md).

The local ZIP contains `ConfettiAfterparty.exe`, `Play-Proprietor-Maxed.cmd`, `build.json` and the font notices under `licenses/`. The launcher runs the adjacent executable with `-- --boss-maxed`. The ZIP verifier rejects a missing or modified launcher. The metadata records the version, release commit, source revision, executable SHA-256, test status and route coverage. The temporary directory retains the logs and test results outside the ZIP. A build made with `--skip-tests "reason"` is marked untested and cannot use the tested ZIP shortcut.

### Force a fresh import

To bypass and refresh the release cache, replace the dry-run command above with this PowerShell block. It restores the previous setting after the build.

```powershell
$previousColdImport = $env:CONFETTI_COLD_IMPORT
try {
    $env:CONFETTI_COLD_IMPORT = '1'
    python -B scripts/release.py beta 0.10.0-beta.1 --dry-run
} finally {
    $env:CONFETTI_COLD_IMPORT = $previousColdImport
}
```

## Publish a version

1. To check the local ZIP again without publishing, run `python scripts/release.py beta 0.10.0-beta.1 --from-zip "<zip path>"`. Use `--exhaustive` on every `--from-zip` command if you built with it. The ZIP must match the requested suite, local checkout, release snapshot and cached remote parent. Keep the ZIP and snapshot until publication.
2. To publish that exact file on `beta`, append `--publish` to the previous command. This fetches the remote and stops if the beta parent advanced. A checkout without any cached remote parent can build offline but cannot reuse that ZIP for publication. The original one-step command `python scripts/release.py beta 0.10.0-beta.1` builds, tests and publishes directly.
3. Play and approve the beta before promotion. `python scripts/release.py promote 0.10.0-beta.1` publishes the same file as `0.10.0` on `main` without rebuilding it.

GitHub gets one commit per version. The day-to-day history stays on the working PC.

## Continue on a new PC

1. Install Git, Python 3.12, PowerShell 7 and GitHub CLI, and sign in with `gh auth login`.
2. `git clone https://github.com/Dytschgo/confetti-afterparty.git`
3. `pwsh -NoProfile -File scripts/setup_pc.ps1` downloads Godot 4.6.3 and its export templates and checks them.
4. Run `python scripts/check_all.py --import --only journey` for a quick check, then build as above. Publishing also needs an SSH key on the GitHub account.

Not on GitHub: saved games, screenshots and logs from playtests, and the keys for the voice and sound service. Only new recordings need those keys; every finished sound is in the repository. Blender 5.3.1 is only needed to change models.

## Later: Steam

Steam has the same two steps: a `beta` branch and the default branch, both fed by `steamcmd`. `release.py` is the place to add the upload, after the GitHub release. It needs a Steamworks app and a build account first.
