# Local campaign worktree check

Run from the repository containing the reviewed tool. Supply the **independently recorded candidate commit**, not a fresh read of a moving branch. Replace the placeholder in PowerShell. The output parent must exist. Choose a new ignored path for each attempt.

```powershell
$reviewed = '<candidate commit>'
python -B scripts/whole-game/campaign-trees.py evidence/c07-preview-trees.json --target c07/one-campaign --expect $reviewed
# Only after an independently authorized local fast-forward
python -B scripts/whole-game/campaign-trees.py evidence/c07-master-trees.json --target master --expect $reviewed
```

Preview requires master at frozen C06 ed822b2. The second invocation requires master and c07/one-campaign at the same reviewed commit. Both check C06 ancestry. Run after integrating this tool and finishing parallel edits. Any unmatched side work, even the unintegrated tool commit, blocks acceptance. Require exit 0 and a new report with passed true. A Git or inventory error can stop the command before a report is created.

- The report includes every registered tree, unmounted local c07/ branch and other local branch descending from C06. It checks the registered paths and local refs again at the end and samples Git status twice with optional locks disabled. Ignore caches, ignored files and private evidence. It never cleans, stages, checks out or deletes anything.
- The 68 C03 side heads must match the semantic inventory in the frozen C06 copy of docs/worktree-reconciliation.md. The two separate unaccepted bag and mound drafts remain excluded. Check their exact file states and byte fingerprints in place. Only unstaged import files in the two previously reported import trees can have normalization noise, with empty Git content and index diffs. New or altered drafts require human review.
- Side history outside the target is examined once per commit. The proofs map links source hashes to matching commits since C06. A patch fingerprint retains paths, modes, whitespace, context, additions, deletions and binary payloads. Only blob index metadata and hunk positions are normalized. A two-parent merge may contribute no file differing from both parents. Its parents are still checked. For b1fd74a plus 03c81bf the intervening merge brought ed3eab0 into the hotel branch. Compare the complete net diff from that merged-in parent through 03c81bf byte for byte with 8afd630 in the target history.
- A history match proves inclusion at that point, not that later changes preserve behavior. Existing tests and review still apply. Unmounted pre-C06 aliases outside c07/ are outside scope. This is a local point-in-time history and Git status check, not an atomic lock or integrity check of ignored, skip-worktree or assume-unchanged files.
