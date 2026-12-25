# Versions and releases

GitHub holds everything needed to continue on another PC: the game, its assets, the Blender scripts, the tests and the finished builds. This PC builds; there is no separate build server.

| Branch | What it holds |
| --- | --- |
| `main` | The version players get. Only a tested beta that was played and approved. |
| `beta` | The version being tried out. |

Each finished build is on the [releases page](https://github.com/Dytschgo/confetti-afterparty/releases) as a zip: unpack it and start `ConfettiAfterparty.exe`. Betas are marked as pre-release.

## Make a version

1. `python scripts/release.py beta 0.10.0-beta.1` takes the current commit, checks it for private text, builds it in a clean checkout, runs all tests, starts the finished game three ways and publishes it on `beta`. Add `--dry-run` to publish nothing.
2. Play it.
3. `python scripts/release.py promote 0.10.0-beta.1` publishes that same file as `0.10.0` on `main`. It is not built again, so what was tested is what players get.

GitHub gets one commit per version. The day-to-day history stays on the working PC.

## Continue on a new PC

1. Install Git, Python 3.12, PowerShell 7 and GitHub CLI, and sign in with `gh auth login`.
2. `git clone https://github.com/Dytschgo/confetti-afterparty.git`
3. `pwsh -NoProfile -File scripts/setup_pc.ps1` downloads Godot 4.6.3 and its export templates and checks them.
4. `python scripts/check_all.py`, then build as above. Publishing also needs an SSH key on the GitHub account.

Not on GitHub: saved games, screenshots and logs from playtests, and the keys for the voice and sound service. Only new recordings need those keys; every finished sound is in the repository. Blender 5.3.1 is only needed to change models.

## Later: Steam

Steam has the same two steps: a `beta` branch and the default branch, both fed by `steamcmd`. `release.py` is the place to add the upload, after the GitHub release. It needs a Steamworks app and a build account first.
