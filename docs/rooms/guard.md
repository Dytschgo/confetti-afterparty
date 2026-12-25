# Guard: nothing breaks
**Files:** `verify/`, `scripts/run_gates.ps1`, `scripts/check_all.py` (new), `docs/rooms/known-stale-tests.md`, `docs/rooms/guard-log.md` (new). In game code only the smallest fix for a break that you can prove, each in its own commit.
1. **One command.** `python scripts/check_all.py` runs every headless focused test in parallel with its own save folder, knows the options each needs (`progression_commentary_and_menus` needs `--collection-06`), and prints only what is new and broken. `--part 1/4` splits it. Each part ends in about a minute.
2. **Old tests.** For each test in the stale list: repair it if it still guards something real, otherwise delete it and say why. The list ends empty.
3. **The whole way through.** A headless run goes from a new game through all eleven halls, the Works and into the fight, with buying, selling, every delivery, every hall game opened and left, and a save and restart at every hall. It checks counts, money, doors and errors.
4. **Old saves.** Saves made by build `36dc407`, before and in the middle of each hall, open with nothing lost. Skill timers longer than the new maximum are cut, not refused. Make the fixtures with that commit, never from the real save.
5. **Leaks and crashes.** Ten changes of room in a row: memory, nodes and orphans stay level. Twenty quits from each pause menu end with code 0.
6. **Watch list.** Mouse left captured, script errors in logs, sounds that never stop, two voices at once.
After every round the coordinator sends the merged commit. Report each break with the steps, the commit that caused it and the owner.
