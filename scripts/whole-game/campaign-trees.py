"""Read-only local C07 consolidation check. See campaign-trees.md."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
BASE = "ed822b2cfc1b5a7e2260988618e9898d282feca1"
CAMPAIGN = "c07/one-campaign"
# Minimum inventory, not approval. Every side commit must also be reconciled below.
SIDE = {"t3/" + n for n in """
lobby-trophy-display lobby-interaction-design-options port-mail-ship room-pace-recorder-graph
gallery-voice-adapter camera-neutral-paper-scan sunrise-gallery-reveal passage-door-system hotel-room-design
""".split()}
REQUIRED = {"c07/" + n for n in """
bell-sound campaign-audit campaign-machines campaign-media checkout-bell connected-gallery-proof
connected-motor connected-sight connected-train-qa front-desk hotel-access impeller-return
journey-cycles journey-upgrade live-mix milestones one-campaign opus-desk perks-observer press-sight
room-stats shift-counts shift-receipts-qa ship-replay subtitle-foot tour-access tree-proof
""".split()}
IMPORTS = {"t3/consolidate-metallic-ui", "t3/buried-paper-instancing-prototype"}
# SHA256 of the uncommitted alternatives themselves, including their exact checkout EOLs.
DRAFTS = {
    "t3/stage-crew-bag-meter": {
        " M ui/hud.gd": "0dc1e4edce2a5c1df8db4dc84cb137fc7756238a60289e20dfa6f5ddb042f717",
        " M ui/tests/ui_harness.gd": "52ff3bb396e9b1d6dbcaa553cbe4df3910c23db76c21bb57a8e0645771adccd6",
        "?? ui/bag_plate.gd": "d940b271cd23e7c591a7900dc381be78389057237c78674b28a184cb04be4e07",
    },
    "t3/natural-confetti-mound": {
        " M game/buried/dense_pilot.gd": "0f02e5d6871a883e410d76ec08c7042128de1d81a0936fcc588f2aa9ff8e2efb",
        " M game/buried/dense_pilot_view.gd": "8797ad8aca4285b501f0dc4dbde06dc5ed43c8a39be180feab4a8620b296b9ac",
        " M scripts/dense_pilot_audit.py": "76915ec6db78b6b13019d9856c1a032dc73dc580afedaa090070ec2f287d9d34",
        " M verify/focused/dense_pilot.gd": "185d1ad6afaf881f2ed3c319de98b3fc2d75828b03912166a249ea5f0171d325",
    },
}
PAIR = ("b1fd74af823927a6883eff23e99baf4919a3305c", "03c81bf94f13a97074bc9a3c6f4169c7cbe9eaad")
COMBINED = "8afd630d7076fb2d3ca719483a4d6b9fdf7816c0"


def raw(*args, root=ROOT):
    return subprocess.check_output(["git", "--no-optional-locks", "--no-replace-objects", "-C", str(root),
                                    *args], timeout=90)


def git(*args, **kwargs):
    return raw(*args, **kwargs).decode().rstrip("\r\n")


def snapshot():
    return git("worktree", "list", "--porcelain", "-z"), git(
        "for-each-ref", "--format=%(objectname) %(refname:strip=2)", "refs/heads")


def status(row):
    where, name = Path(row["path"]), row["branch"]
    dirty = git("status", "--porcelain=v1", "-z", "-uall", "--no-renames", root=where)
    entries = dirty.rstrip("\0").split("\0") if dirty else []
    state = {"entries": entries}
    if name in DRAFTS:
        observed = {item: sha256((where / item[3:]).read_bytes()).hexdigest()
                    for item in entries if item in DRAFTS[name]}
        state["draft_sha256"] = observed
        if observed == DRAFTS[name] and len(entries) == len(observed):
            return state | {"status": "retained alternative, excluded"}
    elif not entries:
        return state | {"status": "clean"}
    elif (name in IMPORTS and all(e.startswith(" M ") and e.endswith(".import") for e in entries)
          and not raw("-c", "core.safecrlf=false", "diff", "--no-ext-diff", "--no-textconv", "--raw", "HEAD", "--", root=where)
          and not raw("diff", "--cached", "--raw", "HEAD", "--", root=where)):
        return state | {"status": "import normalization only"}
    return state | {"status": "unreviewed"}


DIFF = ("--full-index", "--binary", "--no-renames", "--no-ext-diff", "--no-textconv",
        "--no-color", "--diff-algorithm=myers", "--unified=3")


def patches(*revs):
    # Preserve whitespace, filenames, modes and binary data. Strip blob IDs and hunk offsets only.
    stream = raw("log", "--no-merges", "--format=%x00%H", *DIFF, *revs)
    result = {}
    for segment in stream.split(b"\0")[1:]:
        commit, patch = segment[:40].decode(), segment[40:].strip(b"\n")
        if patch:
            patch = re.sub(rb"^index [0-9a-f]{40}\.\.[0-9a-f]{40}(?: [0-7]+)?\n", b"", patch, flags=re.M)
            patch = re.sub(rb"^@@ -[0-9,]+ \+[0-9,]+ @@", b"@@", patch, flags=re.M)
            result[commit] = sha256(patch).hexdigest()
    return result


def prove(heads, target):
    outside = git("rev-list", "--parents", *heads, "--not", target).splitlines()
    if not outside:
        return {}
    accepted = {digest: sha for sha, digest in patches(BASE + ".." + target).items()}
    proposed = patches(*heads, "--not", target)
    gallery = (git("rev-parse", PAIR[1] + "^1^1") == PAIR[0]
               and git("merge-base", COMBINED, target) == COMBINED
               and raw("diff", *DIFF, PAIR[1] + "^1^2", PAIR[1]) == raw("diff", *DIFF, COMBINED + "^", COMBINED))
    proof = {}
    for line in outside:
        sha, *parents = line.split()
        digest = proposed.get(sha)
        if digest in accepted:
            proof[sha] = dict(method="patch", integrated=accepted[digest], sha256=digest)
        elif sha in PAIR and gallery and PAIR[1] in proposed:
            proof[sha] = dict(method="gallery pair exact net diff", integrated=COMBINED)
        elif len(parents) == 2 and not raw("diff-tree", "--no-commit-id", "-r", "-c", sha):
            proof[sha] = dict(method="merge without separate file contributions", parents=parents)
        else:
            proof[sha] = dict(method="unmatched")
    return proof


def audit(target, expected):
    initial = snapshot()
    listed, branches = initial
    refs = {name: sha for sha, name in (line.split(" ", 1) for line in branches.splitlines())}
    candidate = refs[target]
    errors = []
    if (not re.fullmatch("[0-9a-f]{7,40}", expected) or git("rev-parse", "--verify", expected + "^{commit}") != candidate
            or git("merge-base", BASE, candidate) != BASE or refs[CAMPAIGN] != candidate
            or refs["master"] != (BASE if target == CAMPAIGN else candidate)):
        errors.append("expected revision, C06 ancestry or preview/master boundary mismatch")
    old = git("show", BASE + ":docs/worktree-reconciliation.md")
    prior = dict(re.findall(r"^\| ([^|]+?) \| [PW]/[^|]+ \| \x60([0-9a-f]{40})\x60 \|", old, re.M))
    if len(prior) != 69 or prior.pop("master", "") != git("rev-parse", "c22e3fa"):
        raise RuntimeError("Missing C03 inventory")
    mounted = {}
    for block in listed.rstrip("\0").split("\0\0"):
        tree = dict(k.partition(" ")[::2] for k in block.split("\0"))
        name = tree.get("branch", "").removeprefix("refs/heads/")
        if not name or name in mounted or refs.get(name) != tree["HEAD"] or "prunable" in tree:
            raise RuntimeError(f"Unexpected or changed worktree {tree}")
        mounted[name] = tree["worktree"]
    missing = (set(prior) | SIDE | {"master", CAMPAIGN, "t3/orbital-c06"}) - mounted.keys()
    if missing or REQUIRED - refs.keys():
        errors.append(f"missing worktrees {sorted(missing)}, missing branches {sorted(REQUIRED - refs.keys())}")
    descendants = set(git("for-each-ref", "--contains", BASE, "--format=%(refname:strip=2)", "refs/heads").splitlines())
    rows = []
    for name in sorted(set(mounted) | descendants | {n for n in refs if n.startswith("c07/")}):
        head = refs[name]
        row = dict(branch=name, head=head, path=mounted.get(name), issues=[])
        if name in {"master", CAMPAIGN}:
            row["decision"] = "integration boundary"
        elif name in prior:
            row["decision"] = "retained C03 history"
            if head != prior[name]:
                row["issues"].append("retained head changed")
        elif name in SIDE or name == "t3/orbital-c06" or name.startswith("c07/"):
            if name != "t3/orbital-c06" and name not in descendants:
                row["issues"].append("outside campaign ancestry")
            row["outside"] = git("rev-list", head, "--not", candidate).splitlines()
            row["decision"] = "side history" if row["outside"] else "ancestor"
        else:
            row["decision"] = "unknown"
            row["issues"].append("unexpected worktree")
        rows.append(row)
    proofs = prove(sorted({r["head"] for r in rows if r.get("outside")}), candidate)
    trees = [r for r in rows if r["path"]]
    with ThreadPoolExecutor(4) as pool:
        for row, observation in zip(trees, pool.map(status, trees)):
            row.update(observation)
            if observation["status"] == "unreviewed":
                row["issues"].append("unexpected edits or missing/altered draft")
        for row, second in zip(trees, pool.map(status, trees)):
            if any(row[k] != value for k, value in second.items()):
                row["issues"].append("worktree changed during check")
    for row in rows:
        for sha in row.get("outside", []):
            if proofs[sha]["method"] == "unmatched":
                row["issues"].append("unmatched commit " + sha)
        if row["issues"]:
            errors.append(row["branch"] + ": " + ", ".join(row["issues"]))
    if snapshot() != initial:
        errors.append("registration or local branch changed during check")
    return dict(target=target, expected=expected, candidate=candidate, baseline=BASE, registered=len(mounted),
                unmounted_c07=sum(not r["path"] and r["branch"].startswith("c07/") for r in rows), rows=rows, proofs=proofs, errors=errors, passed=not errors)


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    cli.add_argument("--target", choices=(CAMPAIGN, "master"), required=True)
    cli.add_argument("--expect", required=True)
    args = cli.parse_args()
    report = audit(args.target, args.expect)
    with args.output.open("x", encoding="utf8") as out:
        json.dump(report, out, ensure_ascii=False, indent=2)
    print("Registered", report["registered"], "unmounted C07", report["unmounted_c07"], "passed", report["passed"])
    for error in report["errors"]:
        print(error)
    raise SystemExit(0 if report["passed"] else 1)
