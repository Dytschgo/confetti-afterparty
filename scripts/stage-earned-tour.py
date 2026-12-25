"""Stage isolated, earned checkpoints beside the exact verified Windows candidate."""
import argparse
import hashlib
import json
from pathlib import Path

# Each checkpoint is retained by the test before play continues on another path.
VORTEX_CHECKPOINTS = {
    "Ocean-Flow": ("ocean-540", 2, 540, 0, 2),
    "Unload-First": ("ocean-before-sale", 2, 4860, None, 2),
    "Shockwave-III": ("ocean-shock-iii-ready", 2, None, 0, 2),
    "Crosswind": ("ocean-shock-iii", 2, None, 0, 3),
    "Neon-Arena": ("arena-start", 3, 0, 0, 3),
    "Encore": ("arena-encore", 3, 2880, 0, 3),
    "Arena-Unload": ("arena-before-sale", 3, 23040, None, 3),
    "Shockwave-IV": ("arena-shock-iv-ready", 3, None, 0, 3),
    "Vortex": ("arena-shock-iv", 3, None, 0, 4),
    "Orbital": ("orbital-start", 4, 0, 0, 4),
}
HARVEST_CHECKPOINTS = {
    "Orbital-Awake": ("orbital-awake", 4, 0, 88200, 4),
    "Orbital-Workshop": ("orbital-workshop", 4, 660, 0, 4),
    "Orbital-Perfect": ("orbital-perfect", 4, 12160, 0, 4),
    "Aurora": ("aurora-start", 5, 0, 0, 4),
}
EMBER_CHECKPOINTS = {
    "Aurora-Workshop": ("aurora-workshop", 5, 4800, 0, 4),
    "Aurora-Perfect": ("aurora-perfect", 5, 64560, 0, 4),
    "Ember": ("ember-start", 6, 64560, 0, 4),
    "Foundry-Bays": ("ember-start", 6, 64560, 0, 4),
    "Ember-Perfect": ("ember-perfect", 6, 120560, 0, 4),
    "Tidal": ("tidal-start", 7, 120560, 0, 4),
}


def check_funding(saves, names, total, sold, capacity, price):
    """The last pull can vary. Verify the three consecutive saves as one transaction."""
    before, ready, fitted = (saves[name] for name in names)
    held = before["bin"]
    removed = before["removed"]
    gear = before["upgrades"]
    if (not 0 < held <= capacity or removed - held != sold or before["field"]["live"] != total - removed
            or before["tip_tenths"] != 0 or gear["tips"] != 2 or before["cash"] >= price):
        raise ValueError(f"Unexpected funding state in {names[0]}")
    # Tip Jar II pays 12 tenths per completed thousand, carrying the remainder.
    paid, remainder = divmod((removed // 1000 - sold // 1000) * 12, 10)
    balance = before["cash"] + paid
    if balance < price or ready != dict(before, seq=before["seq"]+1, bin=0, cash=balance, tip_tenths=remainder):
        raise ValueError(f"Unexpected deposit in {names[1]}")
    if fitted != dict(ready, seq=ready["seq"]+1, cash=balance-price, upgrades=dict(gear, shock=gear["shock"]+1)):
        raise ValueError(f"Unexpected purchase in {names[2]}")


def check_mastery(save, checkpoint):
    if checkpoint == "aurora-workshop":
        expected = (25600000, 31, [0, 3, 2])
        gear = {"wide": 3, "speed": 4, "bag": 4, "tips": 3, "empty": 3, "shock": 4}
    else:
        complete = checkpoint.endswith("-perfect")
        stage = save["stage"]
        earned = stage + int(complete)
        taken = {5: 100000000, 6: 40000000}[stage] if complete else 0
        expected = (taken, (1 << earned) - 1, [earned - 5, 3, 2])
        gear = dict.fromkeys(("wide", "speed", "bag", "tips", "empty", "shock"), 4)
    if ((save["removed"], save["medals"], save["elite"]) != expected
            or save["rank"] != 5 or save["skills"] != [2, 2, 1] or save["motor"] != 4
            or save["upgrades"] != gear or bool(save["field"]) != bool(save["removed"])):
        raise ValueError(f"Unexpected progression at {checkpoint}")


def read_save(path):
    digest, body = path.read_bytes().splitlines()
    if hashlib.sha256(body).hexdigest().encode() != digest:
        raise ValueError(f"Bad checksum in {path}")
    save = json.loads(body)
    if path.name != f"tour-{save['seq'] % 2}.save":
        raise ValueError(f"Unexpected save slot in {path}")
    return save


def checked_route(tests, revision, route):
    suite = json.loads((tests / "summary.json").read_text())
    if (suite["revision"] != revision or suite["working_tree_dirty"] or suite["status"] != "pass"
            or not any(c["case"] == route and c["status"] == "pass" for c in suite["cases"])):
        raise ValueError(f"Need a matching clean and passing {route} rehearsal in {tests}")
    return tests / route / "save" / route


def stage(build, tests, harvest_tests=None, ember_tests=None):
    verified = json.loads((build / "verification.json").read_text())
    exe = build / "candidate" / "ConfettiAfterparty.exe"
    digest = hashlib.sha256(exe.read_bytes()).hexdigest().upper()
    if (verified["working_tree_dirty"] or verified["package_startup_headless"] != "pass"
            or verified["sha256"].upper() != digest):
        raise ValueError("Need a matching clean export")
    vortex = checked_route(tests, verified["revision"], "vortex-route")
    harvest = checked_route(harvest_tests or tests, verified["revision"], "harvest-route")
    routes = [(vortex, VORTEX_CHECKPOINTS), (harvest, HARVEST_CHECKPOINTS)]
    if ember_tests or (tests / "ember-route").is_dir():
        ember = checked_route(ember_tests or tests, verified["revision"], "ember-route")
        routes.append((ember, EMBER_CHECKPOINTS))
    jobs = []
    for folder, checkpoints in routes:
        for name, (checkpoint, room, cash, bag, tier) in checkpoints.items():
            source = folder / checkpoint
            save, path = max(((read_save(p), p) for p in source.glob("tour-*.save")),
                             key=lambda pair: pair[0]["seq"])
            if (save["stage"] != room or save["upgrades"]["shock"] != tier
                    or (cash is not None and save["cash"] != cash) or (bag is not None and save["bin"] != bag)):
                raise ValueError(f"Unexpected checkpoint in {source}")
            if checkpoint == "orbital-perfect" and (save["removed"] != 60000000 or save["medals"] != 31):
                raise ValueError("Orbital must be a perfect clear")
            if checkpoint == "aurora-start" and (save["rank"] != 5 or save["skills"] != [2, 2, 1]
                                                   or save["removed"] or save["field"] or save["motor"]):
                raise ValueError("Aurora must start fresh after the fifth prestige")
            if name in EMBER_CHECKPOINTS:
                check_mastery(save, checkpoint)
            target = build / ("earned-" + name)
            launcher = build / f"Play-{name}.cmd"
            if target.exists() or launcher.exists():
                raise FileExistsError(f"Keep the previous playtest at {target}")
            jobs.append((target, launcher, path, save))
    saves = {target.name.removeprefix("earned-"): save for target, _, _, save in jobs}
    check_funding(saves, ("Unload-First", "Shockwave-III", "Crosswind"), 10_000_000, 4_800_000, 1_200_000, 5400)
    check_funding(saves, ("Arena-Unload", "Shockwave-IV", "Vortex"), 30_000_000, 19_200_000, 2_400_000, 24000)
    for target, launcher, path, save in jobs:
        dest = target / "grand-tour-v1"
        dest.mkdir(parents=True)
        if target.name == "earned-Foundry-Bays":
            (dest / "foundry-bays.opt-in").touch(exist_ok=False)
        with (dest / path.name).open("xb") as output:
            output.write(path.read_bytes())
        if read_save(dest / path.name) != save:
            raise ValueError(f"Copy mismatch for {path}")
        with launcher.open("x", encoding="ascii", newline="\r\n") as cmd:
            cmd.write('@echo off\nstart "" "%~dp0candidate\\ConfettiAfterparty.exe" '
                      f'-- "--save-dir=%~dp0{target.name}"\n')
        print(launcher.name, "generation", save["seq"], "cash", save["cash"])


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("build", type=Path)
    args.add_argument("tests", type=Path)
    args.add_argument("harvest_tests", type=Path, nargs="?",
                      help="Separate focused folder if Harvest and Vortex ran in different suites")
    args.add_argument("--ember-tests", type=Path,
                      help="Separate focused folder for the earned Aurora, Ember and Tidal checkpoints")
    config = args.parse_args()
    stage(config.build, config.tests, config.harvest_tests, config.ember_tests)
