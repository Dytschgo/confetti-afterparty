# C07 private Midnight Express probe

Run from the repository root with the matching connected Windows export. The controller stages a disposable connected Journey in room 10 (zero-based, seed 5675), marks that room visited and equips Lobby Vac, free service flag, Motor XI, Big Sweep IV, Fast Motor IV and Roomy Bag IV. All other upgrades, prestige, discoveries, bonus abilities, cash and prior clears are absent. The first checkpoint and 100M layout use the game path. This staged shortcut does not establish campaign earnings or resumability.

* Collector boards with V. Standing, driving and driving with held left suction each dispatch 558 gameplay ticks at a simulated 60 Hz. The normal game decides when to pull. The observer budgets at most one overdue pull per draw. The independent reader reconstructs tick windows from wall intervals and replays the cooldown with residual carry. Expect 155 attempts at 60 ms nominal spacing (3 or 4 simulation ticks, including misses). Late draws can delay dispatch. Each preset must replay the same per-pulse pickups when run together.
* Foot schedules 93 direct alternate sweeps along the legacy camera path for comparison. This synthetic stress bypasses RMB eligibility and the new cadence. Paired replays the fixed control and sweep camera with the same train phases. Neither is evidence of held input.
* The original private desktop runner, executable digest, Dummy audio, cursor, foreground and timeout checks stay active. No installed package or player save is used. The live train needs at least three wraps in each sampled window. Private draw intervals do not prove presentation, quiet hardware, or performance on another adapter.

## Logic only

Run `python -B scripts/whole-game/connected-train.py --prepare-only` to check synthetic cadence and four negative controls and print a new evidence folder. Use the following in PowerShell with its absolute path as $folder and a Godot console executable as $godot. The isolated logic script never attaches the native observer or enters a draw loop.

```powershell
foreach ($file in 'collector_train.gd','foot.gd') {
    & $godot --headless --audio-driver Dummy --path . --check-only --script "$folder/$file" -- "--save-dir=$folder/check-$file"
}
& $godot --headless --audio-driver Dummy --path . --script "$folder/logic.gd" -- "--save-dir=$folder/unique"
```

## Native opt-in

Use only with the private timing slot clear. Each invocation prints a fresh evidence folder. Both presets run by default, sequentially. Optional --game-pacing keeps game pacing on collector or foot. Use --mode paired separately and inspect paired.json.

```powershell
$tool = 'scripts/whole-game/connected-train.py'
python -B $tool $exe --sha256 $digest --mode collector
python -B $tool $exe --sha256 $digest --mode foot
python -B $tool $exe --sha256 $digest --mode paired
python -B $tool --table --package $exe --output $freshSummary $collectorFolder $footFolder
```

The table accepts balanced C07 collector and foot runs plus optional balanced game-pacing repeats. It reuses the C06 table and receipt checks with a separate connected cadence reader, held count and protocol labels. Keep paired runs separate. The connected observer and wrapper hashes sit alongside each run. Load breakdown starts the Express stage before adding the game node because the connected scene builds immediately.
