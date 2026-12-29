# Exercise the production case catalog and match rules without starting Godot.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/verify-focused.ps1" -List 6>$null
if ($Jobs -ne 1 -or $CpuPercent -ne 15 -or $Watch -or $WatchAudio) {
    throw 'Expected one headless worker with a 15% CPU budget by default.'
}

function Assert-FocusedSelection([string] $File, [string[]] $Expected, [string[]] $Excluded) {
    $found = Get-FocusedPathCases $File
    if ($found.Count -ge $Cases.Count) { throw "Unexpected full run for $File" }
    if ($found.Count -ne @($found | Select-Object -Unique).Count) { throw "Duplicate cases for $File" }
    foreach ($name in $Expected) {
        if ($found -notcontains $name) { throw "$File omitted $name" }
    }
    foreach ($name in $Excluded) {
        if ($found -contains $name) { throw "$File unexpectedly selected $name" }
    }
}

Assert-FocusedSelection 'game\scale\field.gd' @('tour-motion', 'roller-contact', 'express-profile', 'pulse-profile')
Assert-FocusedSelection 'verify/focused/pulse_profile.gd' @('express-profile', 'pulse-profile')
Assert-FocusedSelection 'ui/campaign_shop.gd' @('campaign-shop', 'impeller-return', 'campaign-money-fit')
Assert-FocusedSelection 'scripts/blender/parcel_pier.py' @('halls', 'mail-ship', 'port-counter', 'connected-detours')
Assert-FocusedSelection 'assets/scale/ocean.glb' @('halls', 'mail-ship', 'port-counter', 'connected-detours')
Assert-FocusedSelection 'scripts/blender/contract_halls.py' @('halls', 'press-sight', 'garden-pass', 'connected-detours')
Assert-FocusedSelection 'game/unload_sack.gd' @('tour-contracts','port-dispatch','rapid-confirmation')
Assert-FocusedSelection 'assets/audio/mail/puff.wav' @('mail-ship','connected-detours')
Assert-FocusedSelection 'game/campaign/supplies.gd' @('rapid-confirmation','wallet-cycles')
Assert-FocusedSelection 'verify/focused/journey_cycles.gd' @('wallet-cycles')
Assert-FocusedSelection 'game/sounds.gd' @('rapid-confirmation')
Assert-FocusedSelection 'verify/focused/uniform_sales.gd' @('full-belt', 'partial-service', 'uniform-sales', 'migrated-q', 'migrated-q-low')
Assert-FocusedSelection 'game/campaign/venue_link.gd' @('full-belt', 'partial-service', 'migrated-q-low')
Assert-FocusedSelection 'ui/ability_strip.gd' @('full-belt')
Assert-FocusedSelection 'verify/focused/boost_visits.gd' @('boost-visits')
Assert-FocusedSelection 'ui/ability_strip.gd' @('boost-visits', 'cast-feedback', 'skill-cleaning', 'skill-passives')
Assert-FocusedSelection 'ui/journey_overlay.gd' @('skill-cleaning')
foreach ($path in 'ui/passive_cues.gd', 'game/campaign/passive_bank.gd', 'assets/audio/passives/shock.wav.import',
        'scripts/audio/passives.py') {
    Assert-FocusedSelection $path @('skill-cleaning', 'skill-passives')
}
foreach ($part in 'scene', 'hud', 'audio') {
    Assert-FocusedSelection "game/factory/boss/boss_$part.gd" @('skill-passives')
    Assert-FocusedSelection "game/factory/valley/valley_$part.gd" @('beta-journey')
}
Assert-FocusedSelection 'game/campaign/venue_link.gd' @('boost-visits', 'connected-excursions')
Assert-FocusedSelection 'game/scale/orbital_passage.gd' @('connected-service-save')
Assert-FocusedSelection 'game/scale/tidal_passage.gd' @('connected-service-save')
Assert-FocusedSelection 'verify/focused/connected_service_save.gd' @('connected-service-save')
Assert-FocusedSelection 'verify/focused/connected_restart.gd' @('connected-restart','connected-service-save')
Assert-FocusedSelection 'verify/focused/held_rate.gd' @('held-rate')
Assert-FocusedSelection 'game/scale/grand_tour.gd' @('held-rate', 'boost-continuity', 'short-press')
Assert-FocusedSelection 'game/campaign/supplies.gd' @('held-rate', 'boost-continuity')
Assert-FocusedSelection 'game/main.gd' @('first-sale', 'hotel-access', 'furniture', 'hotel-aim', 'held-rate')
Assert-FocusedSelection 'game/paper_field.gd' @('piles', 'fan', 'core', 'foley', 'hotel-aim')
Assert-FocusedSelection 'verify/focused/hotel_aim.gd' @('hotel-aim')
Assert-FocusedSelection 'ui/loadout_page.gd' @('boss-build', 'ui')
Assert-FocusedSelection 'verify/focused/fight_kit_shots.gd' @('boss-build')
foreach ($path in 'game/campaign/journey.gd', 'game/campaign/skill_training.gd', 'game/campaign/profile_records.gd',
        'verify/fixtures/old_saves_36dc407.json.gz') {
    Assert-FocusedSelection $path @('beta-migration', 'beta-journey', 'works-reserve', 'finale-saves')
}
Assert-FocusedSelection 'ui/loadout_page.gd' @('beta-journey', 'finale-saves')
Assert-FocusedSelection 'game/sounds.gd' @('beta-journey', 'works-reserve', 'finale-saves')
Assert-FocusedSelection 'game/factory/valley/valley_scene.gd' @('beta-journey', 'works-reentry', 'works-reserve', 'finale-saves')
Assert-FocusedSelection 'game/factory/boss/proprietor_director.gd' @('boss-decisions', 'boss-replay', 'beta-journey', 'finale-saves')
Assert-FocusedSelection 'verify/fixtures/proprietor_trials.gd' @('boss-decisions', 'boss-fairness') @('boss-replay', 'boss-melee-duels')
Assert-FocusedSelection 'scripts/play_boss.py' @('boss-replay')
Assert-FocusedSelection 'verify/focused/boss_play.gd' @('boss-replay')
$meleeCounts = @{ mechanics = 90; duels = 17; gunners = 12 }
$meleeCases = @($meleeCounts.Keys | ForEach-Object { "boss-melee-$_" })
foreach ($path in 'game/factory/boss/boss_scene.gd', 'game/factory/boss/boss_melee.gd',
        'verify/focused/boss_melee.gd', 'verify/focused/fixture.gd') {
    Assert-FocusedSelection $path $meleeCases
}
if (Compare-Object $meleeCases (Expand-Cases @('boss-melee'))) { throw 'Incomplete boss-melee alias' }
foreach ($section in $meleeCounts.Keys) {
    $name = "boss-melee-$section"
    $spec = $Cases[$name]
    $dir = Join-Path $ProjectRoot "evidence/argument test/$name"
    $items = Get-FocusedArguments $name $spec $dir (Join-Path $dir 'out')
    if ($items[-4] -cne 'res://verify/focused/boss_melee.gd' -or $items[-3] -ne '--' -or
        $items[-2] -notlike '--save-dir=*' -or $items[-1] -cne "--section=$section") { throw "Wrong invocation for $name" }
    $line = "FOCUSED $name PASS: $($meleeCounts[$section]) checks, 0 failures"
    if (Test-CaseLog $name $spec "$line`n$line" 0 '') { throw "Rejected complete $name" }
    foreach ($bad in 'FOCUSED boss-melee PASS: 119 checks, 0 failures', "FOCUSED $name PASS: 1 checks, 0 failures",
            "FOCUSED other PASS: $($meleeCounts[$section]) checks, 0 failures") {
        if (-not (Test-CaseLog $name $spec $bad 0 '')) { throw "Accepted $bad for $name" }
        if (-not (Test-CaseLog $name $spec "$line`n$bad" 0 '')) { throw "Conflicting summaries passed for $name" }
    }
}
Assert-FocusedSelection 'ui/game_guide.gd' @('beta-ui', 'ui')
Assert-FocusedSelection 'ui\shift_subtitles.gd' @('beta-ui', 'shift-subtitles', 'shift-receipts', 'ui')
Assert-FocusedSelection 'verify/focused/shift_subtitles.gd' @('beta-ui', 'shift-subtitles')
Assert-FocusedSelection 'ui/shift_counts.gd' @('ui') @('beta-ui')
Assert-FocusedSelection 'verify/focused/gallery_voice.gd' @('gallery-voice') @('beta-ui')
foreach ($path in 'game/controls.gd', 'game/scale/grand_tour.tscn', 'game/scale/activities/express/scope.gd', 'ui/deco_scope.gd',
        'ui/show.gd', 'ui/shows/neon.gd', 'ui/shows/express.gd', 'ui/shows/orbit.gd', 'ui/campaign_menus.gd',
        'game/scale/activities/venue_arcade.gd', 'game/scale/activities/orbital_scope.gd', 'game/scale/tour_audio_director.gd',
        'game/narrator_voice.gd', 'verify/focused/controls.gd', 'verify/focused/game_guide.gd',
        'verify/focused/menu_gallery.gd', 'verify/focused/games_open_close.gd', 'verify/focused/arcade_gallery.gd') {
    Assert-FocusedSelection $path @('beta-ui')
}
foreach ($path in 'verify/focused/foundry_pace.gd', 'verify/focused/express_pace.gd', 'verify/focused/aurora_pace.gd',
        'verify/fixtures/staged_skills.gd', 'game/campaign/supplies.gd', 'game/campaign/skill_ring.gd') {
    Assert-FocusedSelection $path @('pace-loadouts')
}
Assert-FocusedSelection 'game/campaign/journey.gd' @('pace-loadouts', 'works-reentry')
Assert-FocusedSelection 'verify/fixtures/old_save_facts.gd' @('works-reentry', 'works-reserve', 'finale-saves')
Assert-FocusedSelection 'game/factory/valley/valley_paper.gd' @('works-reentry', 'works-reserve')
Assert-FocusedSelection 'game/campaign/foil.gd' @('works-reentry') @('works-reserve', 'finale-saves')
Assert-FocusedSelection 'ui/skill_point_notice.gd' @('skill-point-notice', 'finale-saves')
Assert-FocusedSelection 'game/campaign/item_wall.gd' @('item-wall', 'finale-saves')
foreach ($path in 'game/factory/factory_host.gd', 'game/factory/boss/boss_scene.gd', 'game/factory/boss/boss_book.gd', 'game/factory/boss/boss_hud.gd') {
    Assert-FocusedSelection $path @('finale-saves', 'works-reserve') @('works-reentry')
}
foreach ($path in 'game\campaign\one_task.gd', 'game/campaign/venue_link.gd', 'game/scale/grand_tour.gd',
        'game/scale/activities/venue_arcade.gd', 'game/scale/express_passage.gd', 'game/scale/deliveries/director.gd',
        'game/scale/deliveries/express_show.gd', 'game/scale/deliveries/tidal_show.gd', 'ui/hud.gd', 'ui/toast.gd', 'verify/focused/one_instruction.gd') {
    Assert-FocusedSelection $path @('one-instruction-rules') @('works-reserve', 'finale-saves')
}
$economy = @('economy-sp', 'economy-cash')
if (Compare-Object $economy (Expand-Cases @('economy'))) { throw 'Incomplete economy alias' }
foreach ($path in 'game/campaign.gd', 'game\campaign\journey.gd', 'game/ledger.gd', 'game/campaign/skill_training.gd',
        'game/campaign/supplies.gd', 'game/campaign/venue_identity.gd', 'game/campaign/activity_record.gd', 'game/campaign/foil.gd',
        'game/scale/activities/venue_arcade.gd', 'game/scale/activities/ocean/island.gd', 'game/scale/service_passage.gd',
        'game/scale/tour_gate.gd', 'game/campaign/tour_doors.gd', 'game/factory/factory_host.gd', 'game/factory/valley/valley_paper.gd',
        'game/factory/valley/valley_scene.gd', 'ui/campaign_shop.gd', 'scripts/economy.py', 'scripts/economy_capture.py',
        'scripts/test_economy.py', 'scripts/economy_chart.py', 'verify/fixtures/economy_shared.gd') {
    Assert-FocusedSelection $path $economy
}
foreach ($path in 'game/campaign/skill_ring.gd', 'game/campaign/item_wall.gd', 'ui/skill_tree.gd',
        'game/campaign/boss_build.gd', 'game/campaign/ability_belt.gd',
        'game/scale/activities/orbital_scope.gd', 'game/scale/express_passage.gd', 'game/scale/tidal_passage.gd',
        'verify/fixtures/economy_sp_arcade.gd', 'verify/focused/whole_game.gd') {
    Assert-FocusedSelection $path @('economy-sp') @('economy-cash')
}
foreach ($path in 'game/campaign/bag_ladder.gd', 'game/campaign/upgrade_trials.gd',
        'verify/fixtures/economy_cash_route.gd', 'verify/focused/collection_shopper.gd', 'verify/focused/collection_economy.gd') {
    Assert-FocusedSelection $path @('economy-cash') @('economy-sp')
}
Assert-FocusedSelection 'game/campaign/supplies.gd' @('collection-effects', 'collection-route', 'partial-service', 'uniform-sales', 'neon-encore')
Assert-FocusedSelection 'game/scale/tour.gd' @('neon-encore', 'economy-sp', 'economy-cash')
Assert-FocusedSelection 'game/scale/deliveries/neon_prize.gd' @('deliveries', 'deliveries-live', 'neon-encore') $economy
Assert-FocusedSelection 'game/scale/deliveries/tidal_show.gd' @('deliveries', 'deliveries-live') ($economy + 'neon-encore')
Assert-FocusedSelection 'verify/focused/deliveries_live.gd' @('deliveries-live', 'neon-encore')
Assert-FocusedSelection 'verify/focused/deliveries.gd' @('deliveries')
Assert-FocusedSelection 'game/sounds.gd' @('foley') $economy
Assert-FocusedSelection 'ui/shift_counts.gd' @('ui') $economy

$hotelModes = @('connected-route', 'connected-route-collection')
foreach ($path in 'verify/focused/connected_route.gd', 'verify/focused/hotel_complete.gd', 'game/main.gd', 'ui/campaign_shop.gd') {
    Assert-FocusedSelection $path $hotelModes
}
foreach ($path in 'game/campaign/lobby_show.gd', 'game/campaign/club_show.gd', 'game/ledger.gd', 'game/campaign/supplies.gd') {
    Assert-FocusedSelection $path @('connected-route-collection', 'economy-cash')
}
foreach ($name in $hotelModes) {
    $spec = $Cases[$name]
    $dir = Join-Path $ProjectRoot "evidence/argument test/$name"
    $items = Get-FocusedArguments $name $spec $dir (Join-Path $dir 'out')
    $expected = @('res://verify/focused/connected_route.gd', '--', "--save-dir=$((Join-Path $dir 'save') -replace '\\', '/')")
    if ($name -eq 'connected-route-collection') { $expected += '--collection-06' }
    $actual = $items[($items.IndexOf('--script') + 1)..($items.Count - 1)]
    if (($actual -join '|') -cne ($expected -join '|') -or $items -notcontains '--fixed-fps' -or
        $items[$items.IndexOf('--fixed-fps') + 1] -ne '60') { throw "Wrong invocation for $name" }
    $line = "FOCUSED $name PASS: New Game, Ballroom door report"
    $other = $hotelModes -ne $name
    $wrong = "FOCUSED $other PASS: New Game, Ballroom door report"
    if (Test-CaseLog $name $spec "$line`n$line" 0 '') { throw "Rejected complete $name" }
    foreach ($bad in $wrong, "$wrong`n$line", "FOCUSED $name PASS") {
        if (-not (Test-CaseLog $name $spec $bad 0 '')) { throw "Accepted wrong hotel mode or summary for $name" }
    }
}
$fixedCases = @('boss-replay', 'pace-loadouts', 'works-reentry', 'works-reserve', 'finale-saves', 'one-instruction-rules', 'neon-encore') + $economy
$fixtureCases = @('beta-migration', 'beta-journey', 'beta-ui') + $fixedCases
Assert-FocusedSelection 'verify/focused/fixture.gd' $fixtureCases
Assert-FocusedSelection 'verify/focused/room_pace.gd' @('room-pace') $fixtureCases
foreach ($name in $fixtureCases) {
    $file = "verify/focused/$($name.Replace('-', '_')).gd"
    Assert-FocusedSelection $file @($name) ($fixtureCases -ne $name)
    if (-not (Test-Path -LiteralPath (Join-Path $ProjectRoot $file) -PathType Leaf)) { throw "Missing $file" }
    $spec = $Cases[$name]
    if ($spec.Script -cne "res://$file" -or $spec.NoSave -or $spec.Extra) { throw "Unexpected invocation for $name" }
    if ($spec.Marker -cne "FOCUSED $name PASS") { throw "Unexpected marker for $name" }
    $line = "FOCUSED $name PASS: 3 checks, 0 failures"
    if (Test-CaseLog $name $spec $line 0 '') { throw "Wrong marker for $name" }
    if (-not (Test-CaseLog $name $spec 'PASS: one assertion' 0 '')) { throw "Incomplete $name passed" }
    if ($name -in $economy -and -not (Test-CaseLog $name $spec "FOCUSED unrelated PASS: 3 checks, 0 failures`n$line" 0 '')) {
        throw "Conflicting summary for $name passed"
    }
}
$previousVerbose = $env:CONFETTI_TEST_VERBOSE
try {
    foreach ($flag in '0', '1') {
        $env:CONFETTI_TEST_VERBOSE = $flag
        foreach ($name in $fixtureCases) {
            $dir = Join-Path $ProjectRoot "evidence/argument test/$name"
            $items = Get-FocusedArguments $name $Cases[$name] $dir (Join-Path $dir 'out')
            $save = "--save-dir=$((Join-Path $dir 'save') -replace '\\', '/')"
            if ($items[-4] -ne '--script' -or $items[-3] -ne $Cases[$name].Script -or
                $items[-2] -ne '--' -or $items[-1] -ne $save) { throw "Wrong script or user arguments for $name" }
            if (($items -contains '--verbose') -ne ($flag -eq '1')) { throw "Wrong verbosity for $name" }
            if ($items[0] -ne '--headless' -or $items[1] -ne '--audio-driver' -or $items[2] -cne 'Dummy') {
                throw "Expected headless Dummy audio for $name"
            }
            if (($items -contains '--fixed-fps') -ne ($name -in $fixedCases)) { throw "Wrong timing for $name" }
            if ($name -in $fixedCases -and $items[$items.IndexOf('--fixed-fps') + 1] -ne '60') {
                throw "$name needs 60 fixed frames per second"
            }
        }
    }
} finally {
    $env:CONFETTI_TEST_VERBOSE = $previousVerbose
}
$warning = 'WARNING: ObjectDB instances leaked at exit (run with --verbose for details).'
$text = "FOCUSED boss-replay PASS: 3 checks, 0 failures" + [Environment]::NewLine + $warning
if (Test-CaseLog 'boss-replay' $Cases['boss-replay'] $text 0 '') { throw 'ObjectDB warning misclassified as error' }
if (-not (Test-CaseLog 'boss-replay' $Cases['boss-replay'] $text 1 '')) { throw 'Warning suppressed nonzero exit' }
$bad = $text + [Environment]::NewLine + 'ERROR: ObjectDB reported an invalid object'
if (-not (Test-CaseLog 'boss-replay' $Cases['boss-replay'] $bad 0 '')) { throw 'Warning suppressed runtime error' }
$warnings = @(Get-FocusedWarnings ($text + [Environment]::NewLine + $warning))
if ($warnings.Count -ne 1 -or $warnings[0] -ne $warning) { throw 'ObjectDB warning missing or repeated' }
foreach ($path in 'ui/art/afterglow.png', 'ui/ui_art.gd', 'verify/focused/ui_art.gd') {
    Assert-FocusedSelection $path @('boost-art', 'ui-art', 'skill-training', 'skill-passives', 'skill-tree-shop', 'campaign-menus', 'campaign-shop', 'boss-build')
}
$passLine = 'FOCUSED ui_fit PASS: 2 checks, 0 failures'
if (Test-CaseLog 'ui' $Cases.ui $passLine 0 '') { throw 'Valid UI summary rejected' }
foreach ($bad in 'PASS: first assertion', 'FOCUSED ui_fit PASS: 0 checks, 0 failures',
        'FOCUSED ui_fit PASS: 1 checks, 1 failures', 'FOCUSED journey PASS: 2 checks, 0 failures') {
    if (-not (Test-CaseLog 'ui' $Cases.ui $bad 0 '')) { throw "Accepted a false pass: $bad" }
}
foreach ($bad in '  ERROR: missing resource', 'Parse Error: invalid script', 'USER SCRIPT ERROR: invalid access', 'Failed to load resource') {
    if (-not (Test-CaseLog 'ui' $Cases.ui ($passLine + [Environment]::NewLine + $bad) 0 '')) { throw "Ignored $bad" }
}
foreach ($path in @('project.godot', 'main.tscn', 'game/unclassified.gd', 'scripts/verify-focused.ps1')) {
    if ((Get-FocusedPathCases $path).Count -ne $Cases.Count) { throw "Expected the full suite for $path" }
}
if ((Get-FocusedPathCases 'docs/focused-tests.md').Count) { throw 'Unexpected checks for notes' }
foreach ($rule in $ChangeMap) {
    $null = [regex]::new($rule[0])
    $null = Expand-Cases ($rule | Select-Object -Skip 1)
}
Write-Host "Focused selection passed with $($ChangeMap.Count) rules and $($Cases.Count) checks."
