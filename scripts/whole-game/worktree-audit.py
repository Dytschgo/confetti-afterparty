"""Recheck the retained worktree decisions against a descendant of C03."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import argparse
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
DRAFTS = {
    "t3/stage-crew-bag-meter": {"ui/hud.gd","ui/tests/ui_harness.gd","ui/bag_plate.gd"},
    "t3/natural-confetti-mound": {"game/buried/dense_pilot.gd","game/buried/dense_pilot_view.gd",
                                  "scripts/dense_pilot_audit.py","verify/focused/dense_pilot.gd"},
}


def git(*args, root=ROOT):
    return subprocess.check_output(["git","--no-optional-locks","-C",str(root),*args],
                                   encoding="utf8",timeout=90).strip("\r\n")


def inventory(base, preview):
    raw = git("worktree","list","--porcelain")
    old = (ROOT/"docs/worktree-reconciliation.md").read_text(encoding="utf8")
    prior = dict(re.findall(r"^\| ([^|]+?) \| [PW]/[^|]+ \| \x60([0-9a-f]{40})\x60 \|", old, re.M))
    ancestor = git("rev-parse","c22e3fa")
    if len(prior) != 69 or git("merge-base", ancestor, base) != ancestor:
        raise RuntimeError("Previous semantic audit missing or incompatible")

    def inspect(block):
        fields = dict(line.partition(" ")[::2] for line in block.splitlines())
        path = Path(fields["worktree"])
        branch = fields.get("branch","detached").removeprefix("refs/heads/")
        head = fields["HEAD"]
        dirty = git("status","--porcelain=v1","-uall",root=path).splitlines()
        changes = git("diff","--name-only","HEAD","--",root=path).splitlines()
        issues = []
        if branch=="master":
            decision = "integration base"
            if head != base:
                issues.append("master changed during snapshot")
        elif branch==preview:
            decision = "preview for consolidation"
            if dirty:
                issues.append("preview edits pending")
        elif prior.get(branch) != head:
            decision = "needs reconciliation"
            issues.append("new worktree or advanced history")
        else:
            decision = "exact prior head retained, see semantic audit"
            if dirty:
                if {line[3:] for line in dirty} == DRAFTS.get(branch):
                    decision += ", preserve alternative draft files"
                elif not changes and all(x.startswith(" M ") and x.endswith(".import") for x in dirty):
                    decision += ", unchanged import content"
                else:
                    issues.append("unreviewed side edits")
        return dict(branch=branch,path=str(path),head=head,dirty=dirty,changes=changes,issues=issues,decision=decision)

    with ThreadPoolExecutor(4) as pool:
        rows = list(pool.map(inspect,raw.split("\n\n")))
    missing = sorted(set(prior) - {r["branch"] for r in rows})
    if git("worktree","list","--porcelain") != raw:
        raise RuntimeError("Registration or head changed during audit")
    return dict(base=base,previous=ancestor,registered=len(rows),missing=missing,trees=rows,
                passed=not missing and not any(r["issues"] for r in rows))


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination",type=Path)
    parser.add_argument("--preview",default="t3/reef-preview-c04")
    args = parser.parse_args()
    info = inventory(git("rev-parse","master"),args.preview)
    with args.destination.open("x",encoding="utf8") as output:
        json.dump(info,output,indent=2)
    for row in info["trees"]:
        if row["dirty"] or row["issues"]:
            print(row["branch"],len(row["dirty"]),len(row["changes"]),row["issues"])
    print("Registered",info["registered"],"missing",info["missing"],"passed",info["passed"])
    raise SystemExit(0 if info["passed"] else 1)
