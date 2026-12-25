"""Stage untouched Express or Winter Garden from a verified two-preset private replay."""
import argparse
import hashlib
import json
from pathlib import Path


def check(record, reason):
    if not record:
        raise ValueError(reason)


def main(proof, route="collector"):
    garden = route == "garden"
    target = "Winter-Garden" if garden else "Collector"
    report = json.loads((proof / "summary.json").read_text())
    package = Path(report["package"]).resolve(strict=True)
    build = package.parents[1]
    check(package.parent.name == "candidate" and build.name.startswith("verify-"), "expected a staged candidate")
    info = json.loads((build / "verification.json").read_text(encoding="utf-8-sig"))
    digest = hashlib.sha256(package.read_bytes()).hexdigest().upper()
    check(not info["working_tree_dirty"] and info["sha256"] == report["sha256"] == digest, "candidate changed")
    seeds = []
    for preset in ("normal", "low"):
        case = report["runs"][preset + "/" + route]
        check(case["sha256"] == digest and case["private_desktop"] and case["clip_same"]
              and not case["exit"] and not case["dropped"] and case["route"] == route and case["shots"] in ((8,) if garden else (6,10)), "replay incomplete")
        folder = proof / preset / route
        raw = (folder / ("initial" if garden else "isolated/stage-8") / "tour-1.save").read_bytes()
        signature, body = raw.splitlines()
        check(signature.decode() == hashlib.sha256(body).hexdigest(), "checkpoint checksum")
        data = json.loads(body)
        check(data["seq"] == 1 and (data["stage"], data["rank"], data["motor"]) == ((1, 0, 0) if garden else (8, 5, 4))
              and not data["removed"] and not data["bin"] and not data["field"], "expected untouched " + target)
        seeds.append(raw)
    check(seeds[0] == seeds[1], "presets did not start from the same state")
    profile = build / ("practice-" + target.lower())
    launcher = build / ("Play-" + target + ".cmd")
    check(not profile.exists() and not launcher.exists(), "never replace an existing playtest")
    folder = profile / "grand-tour-v1"
    folder.mkdir(parents=True)
    (folder / "tour-1.save").write_bytes(seeds[0])
    launcher.write_text('@echo off\nstart "" "%~dp0candidate\\ConfettiAfterparty.exe" -- "--save-dir=%~dp0' + profile.name + '"\n', encoding="ascii")
    print(launcher)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("proof", type=Path)
    parser.add_argument("--route", choices=("garden", "collector"), default="collector")
    args = parser.parse_args()
    main(args.proof, args.route)
