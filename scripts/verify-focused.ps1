<#
.SYNOPSIS
Runs focused Confetti Afterparty checks for just the features you changed.

.DESCRIPTION
Each case is a short, isolated, headless Godot process: no window, no audio device, no
cursor or focus changes. Cases run in parallel up to -Jobs, each with its own save and
output folder under evidence/focused-*/, a per-case timeout and an overall deadline.
Status lines stream as cases start and finish; logs and summary.json stay in the evidence
folder. The exit code is 0 only when every selected case passed.

-Watch adds one visible, self-closing smoke scene (the stage-fan sequence) that people
can watch. It is silent unless -WatchAudio is also given. See docs/focused-tests.md.

.EXAMPLE
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Case piles,fan
.EXAMPLE
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Changed
.EXAMPLE
pwsh -NoProfile -File ./scripts/verify-focused.ps1 -Watch -WatchAudio
#>
[CmdletBinding()]
param(
    [string[]] $Case,
    [switch] $Changed,
    [string] $Base,
    [switch] $List,
    [int] $Jobs = 1,
    [int] $TimeoutSeconds = 0,
    [int] $TotalTimeoutSeconds = 600,
    [switch] $SkipImport,
    [switch] $Watch,
    [switch] $WatchAudio,
    [string] $Godot,
    [ValidateRange(1, 100)] [int] $CpuPercent = 15
)

if (-not $List -and [Environment]::OSVersion.Platform -eq 'Win32NT' -and $env:CONFETTI_VERIFY_PID -ne "$PID") {
    & "$PSScriptRoot/verify-budget.ps1" $PSCommandPath $CpuPercent $PSBoundParameters
    exit $LASTEXITCODE
}

. "$PSScriptRoot/common.ps1"

# name: script, extra args, pass marker, timeout and what it covers.
$Cases = [ordered]@{
    'beta-migration' = @{ Script = 'res://verify/focused/beta_migration.gd'; Marker = 'FOCUSED beta-migration PASS'; Timeout = 100; About = 'Migrate old ranks, cooldowns and binding slots, then reconcile paid and earned skill points' }
    'beta-journey' = @{ Script = 'res://verify/focused/beta_journey.gd'; Marker = 'FOCUSED beta-journey PASS'; Timeout = 100; About = 'Resume a migrated Works save, refit the belt, retry the Proprietor and return to the Lobby' }
    'boss-replay' = @{ Script = 'res://verify/focused/boss_replay.gd'; Marker = 'FOCUSED boss-replay PASS'; Timeout = 100; About = 'Replay a recorded boss attempt and restart with the same seed and a control seed' }
    'beta-ui' = @{ Script = 'res://verify/focused/beta_ui.gd'; Marker = 'FOCUSED beta-ui PASS'; Timeout = 100; About = 'Switch between pad, pointer and keyboard in Pause and arcade games, and keep live captions clear of guides' }
    'pace-loadouts' = @{ Script = 'res://verify/focused/pace_loadouts.gd'; Marker = 'FOCUSED pace-loadouts PASS'; Timeout = 100; About = 'Check the Foundry, Express and Aurora equipment and skills before timing the walks' }
    'works-reentry' = @{ Script = 'res://verify/focused/works_reentry.gd'; Marker = 'FOCUSED works-reentry PASS'; Timeout = 100; About = 'Reopen the Works with the exact sweep count, ammo and next foil payout' }
    'works-reserve' = @{ Script = 'res://verify/focused/works_reserve.gd'; Marker = 'FOCUSED works-reserve PASS'; Timeout = 100; About = 'Keep retry ammo and new pickups through the detonator and the shortcut to the Proprietor' }
    'finale-saves' = @{ Script = 'res://verify/focused/finale_saves.gd'; Marker = 'FOCUSED finale-saves PASS'; Timeout = 100; About = 'Retry failed Works and Proprietor saves without duplicating skill points or losing the best win' }
    'one-instruction-rules' = @{ Script = 'res://verify/focused/one_instruction_rules.gd'; Marker = 'FOCUSED one-instruction-rules PASS'; Timeout = 100; About = 'Check that goals, delivery prompts and messages give one instruction at a time' }
    'deliveries' = @{ Script = 'res://verify/focused/deliveries.gd'; Marker = 'FOCUSED deliveries PASS'; Timeout = 100; About = 'Check held paper, landings and save restoration across all delivery waves' }
    'deliveries-live' = @{ Script = 'res://verify/focused/deliveries_live.gd'; Marker = 'FOCUSED deliveries-live PASS'; Timeout = 100; About = 'Trigger, finish and reload deliveries in live halls' }
    'neon-encore' = @{ Script = 'res://verify/focused/neon_encore.gd'; Marker = 'FOCUSED neon-encore PASS'; Timeout = 100; About = 'Check Neon encores, spotlight pay and arcade prizes' }
    'paper-finishes' = @{ Script = 'res://verify/focused/paper_finishes.gd'; Marker = 'FOCUSED paper-finishes PASS'; Timeout = 100; NoSave = $true; About = 'Campaign paper properties, timing at three rates, skills, deliveries, limits and restore' }
    'paper-play' = @{ Script = 'res://verify/focused/paper_play.gd'; Marker = 'FOCUSED paper-play PASS'; Timeout = 90; Out = $true; Extra = @('--room=4'); About = 'Ocean Terminal held input, pressure, actual pickup, sound, cue and flight retirement' }
    'paper-static' = @{ Script = 'res://verify/focused/paper_play.gd'; Marker = 'FOCUSED paper-play PASS'; Timeout = 90; Out = $true; Extra = @('--room=1'); About = 'After Hours charged group, held input, delivery, feedback and retirement' }
    'collection-effects' = @{ Script = 'res://verify/focused/collection_effects.gd'; Marker = 'FOCUSED collection-effects PASS'; Timeout = 65; About = 'All draft tiers, productive pulls, change retained across small sales and legacy limits' }
    'collection-shop' = @{ Script = 'res://verify/focused/collection_shop.gd'; Marker = 'FOCUSED collection-shop PASS'; Timeout = 60; About = 'Two Supplies pages, ink bounds, earned slots, current and next room loads, controls and effects' }
    'collection-route' = @{ Script = 'res://verify/focused/collection_route.gd'; Marker = 'FOCUSED collection-route PASS'; Timeout = 120; About = 'Earned opening transactions, service control, held sales, corrupt-slot recovery and restart' }
    'collection-unload' = @{ Script = 'res://verify/focused/collection_unload.gd'; Marker = 'FOCUSED collection-unload PASS'; Timeout = 90; Extra = @('--collection-06'); About = 'Ballroom counter progress, cancellation, paid chutes and instant Easy Empty VI' }
    'collection-floors' = @{ Script = 'res://verify/focused/collection_floors.gd'; Marker = 'FOCUSED collection-floors PASS'; Timeout = 120; About = 'Shared collision and placement, last booth scraps, preserved legacy layouts and room progress' }
    'map-neon' = @{ Script = 'res://verify/focused/map_neon.gd'; Marker = 'FOCUSED map-neon PASS'; Timeout = 120; NoSave = $true; About = 'Rebuilt neon map, local geometry and approach contracts' }
    'map-ocean' = @{ Script = 'res://verify/focused/map_ocean.gd'; Marker = 'FOCUSED map-ocean PASS'; Timeout = 120; NoSave = $true; About = 'Rebuilt ocean map, local geometry and approach contracts' }
    'map-foundry' = @{ Script = 'res://verify/focused/map_foundry.gd'; Marker = 'FOCUSED map-foundry PASS'; Timeout = 120; NoSave = $true; About = 'Rebuilt foundry map, local geometry and approach contracts' }
    'map-aurora' = @{ Script = 'res://verify/focused/map_aurora.gd'; Marker = 'FOCUSED map-aurora PASS'; Timeout = 120; NoSave = $true; About = 'Rebuilt aurora map, local geometry and approach contracts' }
    'collection-maps' = @{ Script = 'res://verify/focused/collection_maps.gd'; Marker = 'FOCUSED collection-maps PASS'; Timeout = 240; NoSave = $true; About = 'All mapped contours, real return approaches, station reach, consoles and exterior last IDs' }
    'map-orbital' = @{ Script = 'res://verify/focused/map_orbital.gd'; Marker = 'FOCUSED map-orbital PASS'; Timeout = 120; NoSave = $true; About = 'Rebuilt orbital map, local geometry and approach contracts' }
    'map-tidal' = @{ Script = 'res://verify/focused/map_tidal.gd'; Marker = 'FOCUSED map-tidal PASS'; Timeout = 120; NoSave = $true; About = 'Rebuilt tidal map, local geometry and approach contracts' }
    'map-express' = @{ Script = 'res://verify/focused/map_express.gd'; Marker = 'FOCUSED map-express PASS'; Timeout = 120; NoSave = $true; About = 'Rebuilt express map, local geometry and approach contracts' }
    'collection-activities' = @{ Script = 'res://verify/focused/collection_activities.gd'; Marker = 'FOCUSED collection-activities PASS'; Timeout = 65; NoSave = $true; About = 'Activity entry and exit, earned claims, inherited progress and ledger isolation' }
    'works-winter' = @{ Script = 'res://verify/focused/works_winter.gd'; Marker = 'FOCUSED works-winter PASS'; Timeout = 45; NoSave = $true; About = 'Prepared drinks, perk duration, both modes and reload' }
    'works-ocean' = @{ Script = 'res://verify/focused/works_ocean.gd'; Marker = 'FOCUSED works-ocean PASS'; Timeout = 60; NoSave = $true; About = 'Ocean Terminal luggage, crane and lighthouse course' }
    'works-orbital' = @{ Script = 'res://verify/focused/works_orbital.gd'; Marker = 'FOCUSED works-orbital PASS'; Timeout = 75; NoSave = $true; About = 'Orbital crystals, shutters and comet flight' }
    'skill-training' = @{ Script = 'res://verify/focused/skill_training.gd'; Marker = 'FOCUSED skill-training PASS'; Timeout = 90; About = 'SP receipts, ring training, resets, migration and checkpoint rollback' }
    'skill-cleaning' = @{ Script = 'res://verify/focused/skill_cleaning.gd'; Marker = 'FOCUSED skill-cleaning PASS'; Timeout = 90; Extra = @('--collection-06'); About = 'Smart pickups, Afterglow, live passive names and sounds in the hotel and halls' }
    'skill-passives' = @{ Script = 'res://verify/focused/skill_passives.gd'; Marker = 'FOCUSED skill-passives PASS'; Timeout = 90; NoSave = $true; About = 'Passive triggers, restore, boss feedback, cooldowns and retries' }
    'skill-tree-shop' = @{ Script = 'res://verify/focused/skill_tree_shop.gd'; Marker = 'FOCUSED skill-tree-shop PASS'; Timeout = 90; NoSave = $true; About = 'Training tree controls and layout' }
    'skill-point-notice' = @{ Script = 'res://verify/focused/skill_point_notice.gd'; Marker = 'FOCUSED skill-point-notice PASS'; Timeout = 45; NoSave = $true; About = 'Award receipt queue across rooms' }
    'collection-economy' = @{ Script = 'res://verify/focused/collection_economy.gd'; Marker = 'FOCUSED collection-economy PASS'; Timeout = 75; NoSave = $true; About = 'Full campaign upgrade and income simulation' }
    'economy-sp' = @{ Script = 'res://verify/focused/economy_sp.gd'; Marker = 'FOCUSED economy-sp PASS'; Timeout = 100; About = 'Reconcile earned skill points, first wins, collections and training costs' }
    'economy-cash' = @{ Script = 'res://verify/focused/economy_cash.gd'; Marker = 'FOCUSED economy-cash PASS'; Timeout = 100; About = 'Reconcile sales, foil, equipment purchases and Works balances across shopping routes' }
    'collection-pacing' = @{ Script = 'res://verify/focused/collection_pacing.gd'; Marker = 'FOCUSED collection-pacing PASS'; Timeout = 150; NoSave = $true; About = 'Compare collection, travel and unloading across all floors and the Works' }
    'boss-entry' = @{ Script = 'res://verify/focused/boss_entry.gd'; Marker = 'FOCUSED boss-entry PASS'; Timeout = 90; NoSave = $true; About = 'Staged build and music handoff' }
    'boss-build' = @{ Script = 'res://verify/focused/boss_build.gd'; Marker = 'FOCUSED boss-build PASS'; Timeout = 120; NoSave = $true; About = 'Campaign belt, boss skill effects, training previews and retries' }
    'boss-fairness' = @{ Script = 'res://verify/focused/boss_fairness.gd'; Marker = 'FOCUSED boss-fairness PASS'; Timeout = 120; NoSave = $true; About = 'Contact, plate damage, debug view and dialogue at three simulation rates' }
    'boss-decisions' = @{ Script = 'res://verify/focused/boss_decisions.gd'; Marker = 'FOCUSED boss-decisions PASS'; Timeout = 90; NoSave = $true; About = 'Proprietor attack choices, reactions, direction locks and breaks' }
    'boss-melee-mechanics' = @{ Script = 'res://verify/focused/boss_melee.gd'; Extra = @('--section=mechanics'); Marker = 'FOCUSED boss-melee-mechanics PASS'; Checks = 90; Timeout = 100; About = 'Swing, roll, switch, stamina, riposte and contact mechanics' }
    'boss-melee-duels' = @{ Script = 'res://verify/focused/boss_melee.gd'; Extra = @('--section=duels'); Marker = 'FOCUSED boss-melee-duels PASS'; Checks = 17; Timeout = 100; About = 'Five pairs of careful and careless blade duels' }
    'boss-melee-gunners' = @{ Script = 'res://verify/focused/boss_melee.gd'; Extra = @('--section=gunners'); Marker = 'FOCUSED boss-melee-gunners PASS'; Checks = 12; Timeout = 100; About = 'Six retreating gunners with different trigger and weapon choices' }
    'proprietor-motion' = @{ Script = 'res://verify/focused/proprietor_motion.gd'; Marker = 'FOCUSED proprietor-motion PASS'; Timeout = 90; NoSave = $true; About = 'Mask, weapon clearances and limb motion' }
    'cleaner-motion' = @{ Script = 'res://verify/focused/cleaner_motion.gd'; Marker = 'FOCUSED cleaner-motion PASS'; Timeout = 90; NoSave = $true; About = 'Foot planting, blade, shoulder and roll clearance' }
    'works-neon' = @{ Script = 'res://verify/focused/works_neon.gd'; Marker = 'FOCUSED works-neon PASS'; Timeout = 75; NoSave = $true; About = 'Neon Arena stage, kart and pinball' }
    'kart-audio' = @{ Script = 'res://verify/focused/kart_audio.gd'; Marker = 'FOCUSED kart-audio PASS'; Timeout = 30; NoSave = $true; About = 'Neon race revs, gear changes, tyre and rival audio' }
    'works-foundry' = @{ Script = 'res://verify/focused/works_foundry.gd'; Marker = 'FOCUSED works-foundry PASS'; Timeout = 60; NoSave = $true; About = 'Foundry glass channels, sun press and crane' }
    'works-tidal' = @{ Script = 'res://verify/focused/works_tidal.gd'; Marker = 'FOCUSED works-tidal PASS'; Timeout = 75; NoSave = $true; About = 'Tidal Observatory wildlife photos, pearl tank and submersible' }
    'works-express' = @{ Script = 'res://verify/focused/works_express.gd'; Marker = 'FOCUSED works-express PASS'; Timeout = 75; NoSave = $true; About = 'Midnight Express junction, suitcase and summit drive' }
    'curtain-call' = @{ Script = 'res://verify/focused/curtain_call.gd'; Marker = 'FOCUSED curtain-call PASS'; Timeout = 50; NoSave = $true; About = 'Rift Tear prop markers, timing, interruption, variants and silent animation' }
    'factory-valley' = @{ Script = 'res://verify/focused/factory_valley.gd'; Marker = 'FOCUSED factory-valley PASS'; Timeout = 90; NoSave = $true; About = 'Confetti Works open-world valley, 4 factories, dynamite, collector and blackout' }
    'factory-boss' = @{ Script = 'res://verify/focused/factory_boss.gd'; Marker = 'FOCUSED factory-boss PASS'; Timeout = 60; NoSave = $true; About = 'Proprietor boss fight, Curtain Call mount, attacks, phases and hand-off' }
    'factory-host' = @{ Script = 'res://verify/focused/factory_host.gd'; Marker = 'FOCUSED factory-host PASS'; Timeout = 90; About = 'End-to-end Confetti Works valley to blackout to Proprietor boss victory and Crown persistence' }
    'route-aurora-and-activities' = @{ Script = 'res://verify/focused/route_aurora_and_activities.gd'; Marker = 'FOCUSED route-aurora-and-activities PASS'; Timeout = 120; About = 'Aurora-last progression, v3 save isolation, migration, activity rewards and crown persistence' }
    'placement' = @{ Script = 'res://verify/focused/placement.gd'; Marker = 'FOCUSED placement PASS'; Timeout = 110; About = 'Versioned hotel spill, west counter and last-scrap proof at Sunrise booths' }
    'collection-legacy' = @{ Script = 'res://verify/focused/collection_legacy.gd'; Marker = 'FOCUSED collection-legacy PASS'; Timeout = 65; About = 'Old capacities and pending ink convert only after old validators pass' }
    'bag-ladder' = @{ Script = 'res://verify/focused/bag_ladder.gd'; Marker = 'FOCUSED bag-ladder PASS'; Timeout = 30; About = 'All purchased capacities, earned extras, retained storage and sale counts' }
    'dance-settling' = @{ Script = 'res://verify/focused/dance_settling.gd'; Marker = 'FOCUSED dance-settling PASS'; Timeout = 30
        About = 'one-to-one hotel hill settling, suction and saved appearance' }
    piles = @{ Script = 'res://verify/focused/piles.gd'; Marker = 'FOCUSED piles PASS'; Timeout = 90
        About = 'fixed 25x22 m floor at 1,380 and 50k pieces, top-down local vacuum peel, hand pick, partial save/reopen' }
    fan = @{ Script = 'res://verify/focused/fan.gd'; Marker = 'FOCUSED fan PASS'; Timeout = 120
        About = 'pile-to-lane move per seed, fan persistence, staged game scene: runway, fan, ducking, lane sweep, ending' }
    'buried-bank' = @{ Script = 'res://verify/focused/buried_bank.gd'; Marker = '"status":"pass"'; Timeout = 90; NoSave = $true
        About = 'V1 standing bank prototype: supported layers, aim bounds, chunk budget and repeatable cut' }
    'campaign-bank' = @{ Script = 'res://verify/focused/campaign_bank.gd'; Marker = '"status":"pass"'; Timeout = 90; NoSave = $true
        About = 'V2 recipe: original paper IDs, bank shape, fan preservation and coverage fixture' }
    'campaign-runtime' = @{ Script = 'res://verify/focused/campaign_runtime.gd'; Marker = 'FOCUSED campaign-runtime PASS'; Timeout = 90
        About = 'staged dance-floor scene: standing cut, station, graphics settings, old save and payout' }
    'packed-campaign' = @{ Script = 'res://verify/focused/packed_campaign.gd'; Marker = 'FOCUSED packed-campaign PASS'; Timeout = 60
        Extra = @('--packed-trial'); About = 'opt-in all-live venue, modeled cut, intake, fixed-point unload, fan lane and save isolation' }
    'packed-paper' = @{ Script = 'res://verify/focused/packed_paper_scale.gd'; Marker = 'PACKED_PAPER_SCALE pass'; Timeout = 60; NoSave = $true
        About = 'opt-in floor-matched packed paper sizes keep every ID, pose, style and flight of the staged default' }
    'dense-pilot' = @{ Script = 'res://verify/focused/dense_pilot.gd'; Marker = 'DENSE_PILOT pass'; Timeout = 60; NoSave = $true
        About = 'experimental dense FLOOR-paper pilot: repeatable seeds, stable addresses, size parity, ID-conserving cut and passage' }
    'scale-field' = @{ Script = 'res://verify/scale_field.gd'; Marker = 'SCALE FIELD PASS'; Timeout = 90; NoSave = $true; About = 'streamed scrap identities and geometry' }
    halls = @{ Script = 'res://verify/contract_halls.gd'; Marker = 'TOUR HALLS PASS'; Timeout = 60; NoSave = $true; About = 'all nine room envelopes, materials and deck clearance' }
    furniture = @{ Script = 'res://verify/architecture_movement.gd'; Marker = 'FOCUSED furniture PASS'; Timeout = 60; About = 'player collision and pickup accessibility' }
    architecture = @{ Script = 'res://verify/architecture_contacts.gd'; Marker = ', failures 0'; Timeout = 60; NoSave = $true; About = 'window rays, cup and table contacts' }
    'brush-edge' = @{ Script = 'res://verify/focused/brush_edge.gd'; Marker = 'FOCUSED brush-edge PASS'; Timeout = 60; About = 'Hold over cleared tile with live paper inside the nozzle' }
    'tour-route' = @{ Script = 'res://verify/focused/tour_route.gd'; Marker = 'STANDING ROUTE PASS'; Timeout = 60; NoSave = $true; About = 'player-height full clears using ordinary brush, walking and capacity limits' }
    'crew-wrist' = @{ Script = 'res://verify/focused/crew_wrist.gd'; Marker = 'CREW WRIST PASS'; Timeout = 30; NoSave = $true; About = 'pinch, follow-through and wrist attachment' }
    'boost-art' = @{ Script = 'res://verify/tour_boost_art.gd'; Marker = 'Boost art:'; Timeout = 30; NoSave = $true; About = 'tier sprites, motor lamps and animated tools' }
    'tour-motion' = @{ Script = 'res://verify/tour_motion.gd'; Marker = 'TOUR MOTION PASS'; Timeout = 45; NoSave = $true; About = 'live vacuum lift, lateral sweep, recoil and center clearance' }
    'tour-recovery' = @{ Script = 'res://verify/focused/tour_recovery.gd'; Marker = 'FOCUSED tour-recovery PASS'; Timeout = 30; About = 'Failed Tour saves, retry, exact reward and malformed generation recovery' }
    'sweep-save' = @{ Script = 'res://verify/focused/sweep_save.gd'; Marker = 'FOCUSED sweep-save PASS'; Timeout = 45; About = 'First pickup, 15-second save clock and forced deposits on foot and in the cab' }
    'tour-entry' = @{ Script = 'res://verify/focused/tour_entry.gd'; Marker = 'FOCUSED tour-entry PASS'; Timeout = 25; About = 'New Game, rear door, sweep, checkpoint and Resume Game' }
    'hotel-access' = @{ Script = 'res://verify/focused/hotel_access.gd'; Marker = 'FOCUSED hotel-access PASS'; Timeout = 60; About = 'All 1900 hotel pieces and recovered lone survivors clear without Find' }
    'milestones' = @{ Script = 'res://verify/focused/milestones.gd'; Marker = 'FOCUSED milestones PASS'; Timeout = 35; About = 'Lifetime pickups and older saves to past one billion' }
    'stride' = @{ Script = 'res://verify/focused/stride.gd'; Marker = 'FOCUSED stride PASS'; Timeout = 25; About = 'Purchased on-foot speed and stamina at multiple tick rates' }
    'tour-access' = @{ Script = 'res://verify/focused/tour_access.gd'; Marker = 'FOCUSED tour-access PASS'; Timeout = 90; About = 'Last paper in all nine venues without Find or payout duplication' }
    'passage-doors' = @{ Script = 'res://verify/focused/passage_doors.gd'; Marker = 'FOCUSED passage-doors PASS'; Timeout = 45; About = 'Named wall doors, progress, returns and gallery gate' }
    'ballroom-edge' = @{ Script = 'res://verify/focused/ballroom_edge.gd'; Marker = 'FOCUSED ballroom-edge PASS'; Timeout = 90; About = 'Sweep paper in both gallery openings and walk out along the glass' }
    'ballroom-edge-low' = @{ Script = 'res://verify/focused/ballroom_edge.gd'; Marker = 'FOCUSED ballroom-edge PASS'; Timeout = 90; Extra = @('--low'); About = 'Keep the Ballroom sweep on tile in Low graphics' }
    'portrait-hunt' = @{ Script = 'res://verify/focused/portrait_hunt.gd'; Marker = 'FOCUSED portrait-hunt PASS'; Timeout = 45; About = 'Uncover, carry, place and reload every portrait without steering' }
    'paper-light' = @{ Script = 'res://verify/focused/paper_light.gd'; Marker = 'FOCUSED paper-light PASS'; Timeout = 45; NoSave = $true; About = 'Only existing hotel paper catches the light during a final search' }
    'paper-scan' = @{ Script = 'res://verify/focused/paper_scan.gd'; Marker = 'FOCUSED paper-scan PASS'; Timeout = 45; About = 'Find at fixed aim in both hotel and nine Tour rooms' }
    'gallery-voice' = @{ Script = 'res://verify/focused/gallery_voice.gd'; Marker = 'FOCUSED gallery-voice PASS'; Timeout = 45; About = 'Portrait one-shot voice queue and caption fallback' }
    'room-pace' = @{ Script = 'res://verify/focused/room_pace.gd'; Marker = 'FOCUSED room-pace PASS'; Timeout = 45; About = 'Door graph timing and lifetime bins' }
    'mail-ship' = @{ Script = 'res://verify/focused/mail_ship.gd'; Marker = 'FOCUSED mail-ship PASS'; Timeout = 45; About = 'Optional Ocean Terminal shipment and persistent farewell' }
    'winter-press' = @{ Script = 'res://verify/focused/winter_press.gd'; Marker = 'FOCUSED winter-press PASS'; Timeout = 45; About = 'Lift the juice bar and use twelve productive boosted sweeps' }
    'shock-pull' = @{ Script = 'res://verify/focused/shock_pull.gd'; Marker = 'FOCUSED shock-pull PASS'; Timeout = 45; About = 'Eligible Shockwave pickup and local limits' }
    'item-wall' = @{ Script = 'res://verify/focused/item_wall.gd'; Marker = 'FOCUSED item-wall PASS'; Timeout = 45; About = 'Fourteen permanent lobby mounts and interaction clearance' }
    'ability-belt' = @{ Script = 'res://verify/focused/ability_belt.gd'; Marker = 'FOCUSED ability-belt PASS'; Timeout = 45; About = 'Shared charge plus timed Overdrive and Magnet activation' }
    'hotel-doors' = @{ Script = 'res://verify/focused/hotel_doors.gd'; Marker = 'FOCUSED hotel-doors PASS'; Timeout = 45; About = 'Both fitted hotel bays and seven connected full room layouts' }
    'tour-doors' = @{ Script = 'res://verify/focused/tour_doors.gd'; Marker = 'FOCUSED tour-doors PASS'; Timeout = 45; About = 'Nine door approaches with collision and sign sightlines' }
    'run-economy' = @{ Script = 'res://verify/focused/run_economy.gd'; Marker = 'FOCUSED run-economy PASS'; Timeout = 60; About = 'Replay and shop costs through a billion pieces' }
    'journey' = @{ Script = 'res://verify/focused/journey.gd'; Marker = 'FOCUSED journey PASS'; Timeout = 60; About = 'Save and recover the whole multi-room campaign' }
    'campaign-menus' = @{ Script = 'res://verify/focused/campaign_menus.gd'; Marker = 'FOCUSED campaign-menus PASS'; Timeout = 40; About = 'Shared settings, door graph, pause and restart preview' }
    'campaign-shop' = @{ Script = 'res://verify/focused/campaign_shop.gd'; Marker = 'FOCUSED campaign-shop PASS'; Timeout = 45; About = 'Upgrade tabs, active powers and service kit focus' }
    'finish-help' = @{ Script = 'res://verify/focused/finish_help.gd'; Marker = 'FOCUSED finish-help PASS'; Timeout = 75; About = 'Affordable Find and objective after a stalled last-eight search' }
    'hotel-find' = @{ Script = 'res://verify/focused/hotel_find.gd'; Marker = 'FOCUSED hotel-find PASS'; Timeout = 75; About = 'Classic profile Find, travel and Resume' }
    'collection-find' = @{ Script = 'res://verify/focused/hotel_find.gd'; Marker = 'FOCUSED collection-find PASS'; Timeout = 75; Extra = @('--collection-06'); About = 'SP Find in the Lobby, the skill tree, travel, Resume and New Game' }
    'hotel-bag-floor' = @{ Script = 'res://verify/focused/hotel_bag_floor.gd'; Marker = 'FOCUSED hotel-bag-floor PASS'; Timeout = 75; About = 'Carry paid hotel bag slots through split import and an unsold cold resume' }
    'journey-upgrade' = @{ Script = 'res://verify/focused/journey_upgrade.gd'; Marker = 'FOCUSED journey-upgrade PASS'; Timeout = 60; About = 'Profile imports, recovery and paid balances' }
    'press-profile' = @{ Script = 'res://verify/focused/press_profile.gd'; Marker = 'FOCUSED press-profile PASS'; Timeout = 45; About = 'Validate garden reward state before profile selection' }
    'port-counter' = @{ Script = 'res://verify/focused/port_counter.gd'; Marker = 'FOCUSED port-counter PASS'; Timeout = 45; About = 'Port freight confirmation and independent sales' }
    'tidal-detour' = @{ Script = 'res://verify/focused/tidal_detour.gd'; Marker = 'FOCUSED tidal-detour PASS'; Timeout = 70; About = 'Return to partial pumps through a hotel detour with active boosts and carried earnings' }
    'wallet-cycles' = @{ Script = 'res://verify/focused/wallet_cycles.gd'; Marker = 'FOCUSED wallet-cycles PASS'; Timeout = 150; About = 'Six Tip IV campaigns, signed 32-bit wallet and lifetime crossings, quote and sale reload' }
    'rapid-confirmation' = @{ Script = 'res://verify/focused/rapid_confirmation.gd'; Marker = 'FOCUSED rapid-confirmation PASS'; Timeout = 80; About = 'Credit chimes through shop entry, service, overlap, Port Mail, and cold Resume' }
    'journey-cycles' = @{ Script = 'res://verify/focused/journey_cycles.gd'; Marker = 'FOCUSED journey-cycles PASS'; Timeout = 85; About = 'Verify the fifth million and billionth pickup across restarts' }
    'connected-route' = @{ Script = 'res://verify/focused/connected_route.gd'; Marker = 'FOCUSED connected-route PASS'; Timeout = 110; About = 'Classic New Game to the Ballroom door via both full hotel clears' }
    'connected-route-collection' = @{ Script = 'res://verify/focused/connected_route.gd'; Marker = 'FOCUSED connected-route-collection PASS'; Timeout = 110; Extra = @('--collection-06'); About = 'Check hotel earnings, awards and service on the live Collection route to the Ballroom' }
    'connected-gallery' = @{ Script = 'res://verify/focused/connected_gallery.gd'; Marker = 'FOCUSED connected-gallery PASS'; Timeout = 150; About = 'First million and wall return' }
    'connected-tour' = @{ Script = 'res://verify/focused/connected_tour.gd'; Marker = 'FOCUSED connected-tour PASS'; Timeout = 510; About = 'All eleven rooms in one campaign without Find' }
    'tour-stale' = @{ Script = 'res://verify/focused/tour_stale.gd'; Marker = 'FOCUSED tour-stale PASS'; Timeout = 75; About = 'A stale Tour window can recover a newer checkpoint without overwriting it' }
    'motor-doors' = @{ Script = 'res://verify/focused/motor_doors.gd'; Marker = 'FOCUSED motor-doors PASS'; Timeout = 210; About = 'Each drive, its shortcut and legacy eligibility through the actual shop and returns' }
    'storage-choice' = @{ Script = 'res://verify/focused/storage_choice.gd'; Marker = 'FOCUSED storage-choice PASS'; Timeout = 60; About = 'Legacy and expanded capacity, sale limits, boosters and final-slot effects across paid tiers' }
    'fan-sweep' = @{ Script = 'res://verify/focused/fan_sweep.gd'; Marker = 'FOCUSED fan-sweep PASS'; Timeout = 80; About = 'New fan lane throws, floor clearance, legacy layouts and both presets' }
    'concurrent-save' = @{ Script = 'res://verify/focused/concurrent_save.gd'; Marker = 'FOCUSED concurrent-save PASS'; Timeout = 55; About = 'Serialized publication, same-generation recovery, restart and interrupted owner' }
    'connected-restart' = @{ Script = 'res://verify/focused/connected_restart.gd'; Marker = 'FOCUSED connected-restart PASS'; Timeout = 90; About = 'New run from the title with five million pickups, then reopen' }
    'connected-effects' = @{ Script = 'res://verify/focused/connected_effects.gd'; Marker = 'FOCUSED connected-effects PASS'; Timeout = 60; About = 'Paid Find, Q and temporary powers from Lobby to Ballroom' }
    'connected-detours' = @{ Script = 'res://verify/focused/connected_detours.gd'; Marker = 'FOCUSED connected-detours PASS'; Timeout = 90; About = 'Winter press and Port Mail donation including cold Resume' }
    'hotel-machine' = @{ Script = 'res://verify/focused/hotel_machine.gd'; Marker = 'FOCUSED hotel-machine PASS'; Timeout = 90; About = 'Retain equipped motor, art and sound on both hotel floors' }
    'connected-motor' = @{ Script = 'res://verify/focused/connected_motor.gd'; Marker = 'FOCUSED connected-motor PASS'; Timeout = 90; About = 'Void follows the installed motor through travel and reset' }
    'room-stats' = @{ Script = 'res://verify/focused/room_stats.gd'; Marker = 'FOCUSED room-stats PASS'; Timeout = 45; About = 'Room payouts and bounded productive Q timestamps' }
    'cast-feedback' = @{ Script = 'res://verify/focused/cast_feedback.gd'; Marker = 'FOCUSED cast-feedback PASS'; Timeout = 45; About = 'Legible Front Desk skill wells and pickup feedback' }
    'shift-subtitles' = @{ Script = 'res://verify/focused/shift_subtitles.gd'; Marker = 'FOCUSED shift-subtitles PASS'; Timeout = 45; About = 'Speaker captions through onboarding, gallery and nine arrivals' }
    'hotel-aim' = @{ Script = 'res://verify/focused/hotel_aim.gd'; Marker = 'FOCUSED hotel-aim PASS'; Timeout = 55; About = 'Hand and vacuum readiness follows the actual pickup query and cooldown' }
    'first-sale' = @{ Script = 'res://verify/focused/first_sale.gd'; Marker = 'FOCUSED first-sale PASS'; Timeout = 60; About = 'First 18 pickups on foot, station approach and $18 payout' }
    'shift-receipts' = @{ Script = 'res://verify/focused/shift_receipts.gd'; Marker = 'FOCUSED shift-receipts PASS'; Timeout = 90; About = 'Credit sales and bursts once through pause, travel and reload' }
    'shift-counts' = @{ Script = 'res://verify/focused/shift_counts.gd'; Marker = 'FOCUSED shift-counts PASS'; Timeout = 30; About = 'Exact totals and honest end-of-room percentages on both connected HUDs' }
    'connected-excursions' = @{ Script = 'res://verify/focused/connected_excursions.gd'; Marker = 'FOCUSED connected-excursions PASS'; Timeout = 65; About = 'shelf and side job interaction, heading, clocks and service input' }
    'legacy-departure' = @{ Script = 'res://verify/focused/legacy_departure.gd'; Marker = 'FOCUSED legacy-departure PASS'; Timeout = 120; About = 'Recover a proven Room 102 key from an adjacent pre-campaign departure without another tip' }
    'legacy-departure-low' = @{ Script = 'res://verify/focused/legacy_departure.gd'; Marker = 'FOCUSED legacy-departure PASS'; Timeout = 120; Extra = @('--low'); About = 'Pay a genuine missed key once, verify partial work and reject unrelated prior records' }
    'tour-finish' = @{ Script = 'res://verify/focused/tour_finish.gd'; Marker = 'FOCUSED tour-finish PASS'; Timeout = 110; About = 'Hang a carried portrait with a full bag, sell once and find the last 351 pieces' }
    'tour-finish-low' = @{ Script = 'res://verify/focused/tour_finish.gd'; Marker = 'FOCUSED tour-finish PASS'; Timeout = 110; Extra = @('--low'); About = 'Keep the arch direction and the optional Find offer consistent in Low' }
    'key-card' = @{ Script = 'res://verify/focused/key_card.gd'; Marker = 'FOCUSED key-card PASS'; Timeout = 90; About = 'One permanent bag slot per new key, per-run tips and honest reinspection' }
    'same-draw' = @{ Script = 'res://verify/focused/same_draw.gd'; Marker = 'FOCUSED same-draw PASS'; Timeout = 80; About = 'First point on the Ballroom intake before an immediate pause and Resume' }
    'same-draw-idle' = @{ Script = 'res://verify/focused/same_draw.gd'; Marker = 'FOCUSED same-draw PASS'; Timeout = 80; Extra = @('--next-step'); About = 'First point stays exact on the following idle tick' }
    'service-draw' = @{ Script = 'res://verify/focused/service_draw.gd'; Marker = 'FOCUSED service-draw PASS'; Timeout = 100; About = 'Partial Annex credit at 50M and rejection of stale side saves' }
    'ocean-credit' = @{ Script = 'res://verify/focused/ocean_credit.gd'; Marker = 'FOCUSED ocean-credit PASS'; Timeout = 100; About = '5M on one Ocean pickup, optional shipment, sale and three permanent points' }
    'connected-service-save' = @{ Script = 'res://verify/focused/connected_service_save.gd'; Marker = 'FOCUSED connected-service-save PASS'; Timeout = 100; About = 'Unsold cargo, partial sites, prize prompts and one deposit after title returns' }
    'connected-sight' = @{ Script = 'res://verify/focused/connected_sight.gd'; Marker = 'FOCUSED connected-sight PASS'; Timeout = 40; About = 'camera-facing floor works, frames and service discoveries' }
    'impeller-return' = @{ Script = 'res://verify/focused/impeller_return.gd'; Marker = 'FOCUSED impeller-return PASS'; Timeout = 45; About = 'permanent Pearl width in hotel, shop and venue' }
    'press-sight' = @{ Script = 'res://verify/focused/press_sight.gd'; Marker = 'FOCUSED press-sight PASS'; Timeout = 45; About = 'Winter press occlusion, accurate pressure and last scraps' }
    'connected-legacy-path' = @{ Script = 'res://verify/focused/connected_legacy_path.gd'; Marker = 'FOCUSED connected-legacy-path PASS'; Timeout = 90; About = 'C06 freight, unfinished hotel and partial older rooms on the return route' }
    'machine-bank' = @{ Script = 'res://verify/focused/machine_bank.gd'; Marker = 'FOCUSED machine-bank PASS'; NoSave = $true; Timeout = 45; About = 'Eleven motor notes, distinct Overdrive and Magnet cues, pause and speech headroom' }
    'connected-mix' = @{ Script = 'res://verify/focused/connected_mix.gd'; Marker = 'FOCUSED connected-mix PASS'; Timeout = 55; About = 'live gain and purchase sound parity in Tour' }
    'connected-speech' = @{ Script = 'res://verify/focused/connected_speech.gd'; Marker = 'FOCUSED connected-speech PASS'; Timeout = 70; About = 'uninterrupted placement lines through Lobby travel and quiet reload' }
    'cash-delta' = @{ Script = 'res://verify/focused/cash_delta.gd'; Marker = 'FOCUSED cash-delta PASS'; Timeout = 40; About = 'cash change stays below pending balance on resize and instant suction' }
    'uniform-sales' = @{ Script = 'res://verify/focused/uniform_sales.gd'; Marker = 'FOCUSED uniform-sales PASS'; Timeout = 75; About = 'Motor II and III paper prices and service refunds' }
    'full-belt' = @{ Script = 'res://verify/focused/full_belt.gd'; Marker = 'FOCUSED full-belt PASS'; Timeout = 75; About = 'Keep active C and X time when full and unloading, advance cooldowns' }
    'partial-service' = @{ Script = 'res://verify/focused/partial_service.gd'; Marker = 'FOCUSED partial-service PASS'; Timeout = 75; About = 'Keep a 1,800-piece bag through Motor III service, Tip Jar and a Lobby return' }
    'garden-approach' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; About = 'Earn and reserve the first ride before buying Shockwave' }
    'garden-approach-low' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--low'); About = 'Keep a reserved garden charge through Low preset Resume' }
    'garden-approach-sale' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--sale'); About = 'Keep a saved Q charge visible after an immediate sale' }
    'garden-approach-sale-low' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--low','--sale'); About = 'Keep a saved Q charge visible after an immediate sale in Low' }
    'garden-approach-sale-owned' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--empty','--sale'); About = 'Keep a newly filled Shockwave visible after an immediate sale' }
    'garden-approach-sale-owned-low' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--low','--empty','--sale'); About = 'Keep a newly filled Shockwave visible after an immediate sale in Low' }
    'garden-approach-sale-full' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--charged','--sale'); About = 'Keep the first ride with Q already full visible after an immediate sale' }
    'garden-approach-sale-full-low' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--low','--charged','--sale'); About = 'Keep the first ride with Q already full visible after an immediate sale in Low' }
    'garden-instant' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--instant'); About = 'Buy Shockwave directly after boarding, with no stale reservation' }
    'garden-owned' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--empty'); About = 'The arch grants one real charge to an empty Shockwave' }
    'garden-full' = @{ Script = 'res://verify/focused/garden_approach.gd'; Marker = 'FOCUSED garden-approach PASS'; Timeout = 90; Extra = @('--low','--charged'); About = 'A full Shockwave never gets a second charge' }
    'migrated-q' = @{ Script = 'res://verify/focused/migrated_q.gd'; Marker = 'FOCUSED migrated-q PASS'; Timeout = 60; About = 'No false pending Q charge on a legacy return to Winter Garden' }
    'migrated-q-low' = @{ Script = 'res://verify/focused/migrated_q.gd'; Marker = 'FOCUSED migrated-q PASS'; Timeout = 60; Extra = @('--low'); About = 'No false granted Q charge when the imported player owns Shockwave' }
    'price-migration' = @{ Script = 'res://verify/focused/price_migration.gd'; Marker = 'FOCUSED price-migration PASS'; Timeout = 45; About = 'Unversioned mixed bags remain payable and active' }
    'held-rate' = @{ Script = 'res://verify/focused/held_rate.gd'; Marker = 'FOCUSED held-rate PASS'; Timeout = 75; About = 'Match held vacuum tick spacing to the purchased rate across doors, pauses, release and misses' }
    'timer-close' = @{ Script = 'res://verify/focused/timer_close.gd'; Marker = 'FOCUSED timer-close PASS'; Timeout = 90; About = 'On direct close, persist elapsed boosts and stamina even without new paper' }
    'boost-visits' = @{ Script = 'res://verify/focused/boost_visits.gd'; Marker = 'FOCUSED boost-visits PASS'; Timeout = 75; About = 'Hold active seconds on stored attachments away from the floor and while driving' }
    'fan-stow' = @{ Script = 'res://verify/focused/fan_stow.gd'; Marker = 'FOCUSED fan-stow PASS'; Timeout = 60; About = 'Preserve earned boosts during the After Hours stage fan' }
    'skate-full' = @{ Script = 'res://verify/focused/skate_full.gd'; Marker = 'FOCUSED skate-full PASS'; Timeout = 75; About = 'Resolve the Disco Skate bonus before a last-slot full chime from suction' }
    'skate-shock' = @{ Script = 'res://verify/focused/skate_shock.gd'; Marker = 'FOCUSED skate-shock PASS'; Timeout = 75; About = 'Resolve the Disco Skate bonus before a last-slot full chime from Shockwave' }
    'boost-continuity' = @{ Script = 'res://verify/focused/boost_continuity.gd'; Marker = 'FOCUSED boost-continuity PASS'; Timeout = 75; About = 'Movement, cadence, charges, power windows and door travel' }
    'connected-riptide' = @{ Script = 'res://verify/focused/connected_riptide.gd'; Marker = 'FOCUSED connected-riptide PASS'; Timeout = 65; About = 'Upper-tier Riptide eligibility, reach and persistence' }
    'sunfire-return' = @{ Script = 'res://verify/focused/sunfire_return.gd'; Marker = 'FOCUSED sunfire-return PASS'; Timeout = 50; About = 'Fit earned Shockwave finish in either hotel' }
    'campaign-money-fit' = @{ Script = 'res://verify/focused/campaign_money_fit.gd'; Marker = 'FOCUSED campaign-money-fit PASS'; Timeout = 45; About = 'Billion-dollar receipts, shop typography and door reports at three sizes' }
    'easy-empty-continuity' = @{ Script = 'res://verify/focused/easy_empty_continuity.gd'; Marker = 'FOCUSED easy-empty-continuity PASS'; Timeout = 50; About = 'Test earned suction boost from first normal intake through real travel and cold Resume' }
    'hand-only' = @{ Script = 'res://verify/focused/hand_only.gd'; Marker = 'FOCUSED hand-only PASS'; Timeout = 60; About = 'Carry hand pickup into the Ballroom and first equip the vacuum at its counter' }
    'short-press' = @{ Script = 'res://verify/focused/short_press.gd'; Marker = 'FOCUSED short-press PASS'; Timeout = 55; About = 'Capture one click between physics ticks and discard blocked or duplicate inputs' }
    'shot-quote' = @{ Script = 'res://verify/focused/shot_quote.gd'; Marker = 'FOCUSED shot-quote PASS'; Timeout = 45; About = 'Compare active Front Desk budgets with equal-area Shockwave pulls and limiting bag room' }
    'sunfire-stamp' = @{ Script = 'res://verify/focused/sunfire_stamp.gd'; Marker = 'FOCUSED sunfire-stamp PASS'; Timeout = 65; About = 'Recover a missed Sunfire recipe after a clean Foundry and fit it once' }
    'campaign-title' = @{ Script = 'res://verify/focused/campaign_title.gd'; Marker = 'FOCUSED campaign-title PASS'; Timeout = 40; About = 'lobby-first campaign, old saves, cancellation and isolated restarts' }
    'workshop-play' = @{ Script = 'res://verify/focused/workshop_play.gd'; Marker = 'FOCUSED workshop-play PASS'; Timeout = 90; About = 'Buy, save and use Grand Tour skills at the station' }
    'workshop-repeat' = @{ Script = 'res://verify/focused/workshop_repeat.gd'; Marker = 'FOCUSED workshop-repeat PASS'; Timeout = 90; About = 'Repeat purchases and return to cleaning' }
    'workshop-route' = @{ Script = 'res://verify/focused/workshop_route.gd'; Marker = 'FOCUSED workshop-route PASS'; Timeout = 90; About = 'Upgraded sweeps and shockwaves on late contracts' }
    'forge' = @{ Script = 'res://verify/focused/forge.gd'; Marker = 'FOCUSED forge PASS'; Timeout = 90; About = 'Ember Foundry plate reveals and persistence' }
    'forge-walk' = @{ Script = 'res://verify/focused/forge_walk.gd'; Marker = 'FOCUSED forge-walk PASS'; Timeout = 90; About = 'Walk from spawn, uncover all seals and reload the earned burst' }
    'express-profile' = @{ Script = 'res://verify/focused/express_profile.gd'; Marker = 'EXPRESS PROFILE PASS'; Timeout = 90; About = 'Match 93 Express pulls and 91,370 airborne poses' }
    'pulse-profile' = @{ Script = 'res://verify/focused/pulse_profile.gd'; Marker = 'PULSE PROFILE PASS'; Timeout = 90; About = 'Hash every exposed packet during two 100M sweeps' }
    'ocean-route' = @{ Script = 'res://verify/focused/ocean_route.gd'; Marker = 'FOCUSED ocean-route PASS'; Timeout = 150; About = 'Earn both promotions, send the Ocean bag and buy Shockwave II' }
    'ocean-power' = @{ Script = 'res://verify/focused/ocean_power.gd'; Marker = 'FOCUSED ocean-power PASS'; Timeout = 150; About = 'Compare earned Shockwave I and II from identical Ocean saves' }
    'arena-route' = @{ Script = 'res://verify/focused/arena_route.gd'; Marker = 'FOCUSED arena-route PASS'; Timeout = 150; About = 'Compare Crosswind sweeps, earn Shockwave III and promote into Neon Arena' }
    'winter-route' = @{ Script = 'res://verify/focused/winter_route.gd'; Marker = 'FOCUSED winter-route PASS'; Timeout = 120; About = 'Fork a perfect Ballroom into promoted and ordinary Winter Garden transfers' }
    'first-prestige' = @{ Script = 'res://verify/focused/first_prestige.gd'; Marker = 'FOCUSED first-prestige PASS'; Timeout = 120; About = 'Fresh ballroom through workshop visits, perfect clear, promotion and reload' }
    'tour-upgrades' = @{ Script = 'res://verify/focused/tour_upgrades.gd'; Marker = 'FOCUSED tour-upgrades PASS'; Timeout = 90; About = 'Shop prices, hotel continuity and persistent skills' }
    'rune-circle' = @{ Script = 'res://verify/focused/rune_circle.gd'; Marker = 'FOCUSED rune-circle PASS'; Timeout = 90; NoSave = $true; About = 'Tiered shockwave rings and polar guard' }
    'arcane-sound' = @{ Script = 'res://verify/focused/arcane_sound.gd'; Marker = 'FOCUSED arcane-sound PASS'; Timeout = 90; NoSave = $true; About = 'Four shockwave sounds and motor handoff' }
    'tour-contracts' = @{ Script = 'res://verify/focused/tour_contracts.gd'; Marker = 'FOCUSED tour-contracts PASS'; Timeout = 60; About = 'legacy and furnished Tour saves, station transactions, pause, exit and late prestige' }
    'gallery-foley' = @{ Script = 'res://verify/focused/gallery_foley.gd'; Marker = 'Gallery foley failures=0'; Timeout = 30; About = 'Portrait sound variation, levels and ducking' }
    'tour-engine' = @{ Script = 'res://verify/focused/tour_engine.gd'; Marker = 'FOCUSED tour-engine PASS'; Timeout = 60; About = 'Machine timbre, load response and hotel fallback' }
    'polar-expedition' = @{ Script = 'res://verify/focused/polar_expedition.gd'; Marker = 'FOCUSED polar-expedition PASS'; Timeout = 60; About = 'Arctic shelf roundtrip, boost, isolation and recovery' }
    'tour-pacing' = @{ Script = 'res://verify/focused/tour_pacing.gd'; Marker = 'FOCUSED tour-pacing PASS'; Timeout = 60; NoSave = $true; About = 'Grand Tour economics and modeled progression' }
    'key-safe' = @{ Script = 'res://verify/focused/key_safe.gd'; Marker = 'FOCUSED key-safe PASS'; Timeout = 30; NoSave = $true; About = 'Guest key captions, screen edges, view obstructions and the final-scrap locator' }
    'room-clue' = @{ Script = 'res://verify/focused/room_clue.gd'; Marker = 'FOCUSED room-clue PASS'; Timeout = 60; About = 'Room 101 clue, claim and replay' }
    'first-routes' = @{ Script = 'res://verify/focused/first_routes.gd'; Marker = 'FOCUSED first-routes PASS'; Timeout = 120; About = 'Steering to the crest or staying in the aisle in five contracts, current and legacy' }
    'updraft' = @{ Script = 'res://verify/focused/updraft.gd'; Marker = 'FOCUSED updraft PASS'; Timeout = 60; About = 'Live bank guidance, retreat, freeze and recovery' }
    'tower-scale' = @{ Script = 'res://verify/focused/tower_scale.gd'; Marker = 'FOCUSED tower-scale PASS'; Timeout = 60; NoSave = $true; About = 'Fresh room relief and checkpoint restoration' }
    'void-synth' = @{ Script = 'res://verify/focused/void_synth.gd'; Marker = 'FOCUSED void-synth PASS'; Timeout = 60; NoSave = $true; About = 'Void drive audio envelope and cutoff' }
    'feats' = @{ Script = 'res://verify/focused/feats.gd'; Marker = 'FOCUSED feats PASS'; Timeout = 45; About = 'Achievements, persistence and actual upgrade triggers' }
    'aurora-show' = @{ Script = 'res://verify/focused/aurora_show.gd'; Marker = 'FOCUSED aurora-show PASS'; Timeout = 60; About = 'Aurora thresholds, live sweep echoes, pause, preset changes and exact payout' }
    'grip-load' = @{ Script = 'res://verify/focused/grip_load.gd'; Marker = 'FOCUSED grip-load PASS'; Timeout = 60; About = 'Project the loaded wrist, sleeve, hose socket and fitted Express shell' }
    'skill-reveal' = @{ Script = 'res://verify/focused/skill_reveal.gd'; Marker = 'FOCUSED skill-reveal PASS'; Timeout = 90; About = 'Confirm newly earned permanent skills without changing travel or saves' }
    'scrap-locator' = @{ Script = 'res://verify/focused/scrap_locator.gd'; Marker = 'FOCUSED scrap-locator PASS'; Timeout = 60; About = 'Mark the last reachable scrap and yield to active guides' }
    'aim-contrast' = @{ Script = 'res://verify/focused/aim_contrast.gd'; Marker = 'FOCUSED aim-contrast PASS'; Timeout = 60; About = 'On-foot contrast, moving hits and roller handoff' }
    'afterglow' = @{ Script = 'res://verify/focused/afterglow.gd'; Marker = 'FOCUSED afterglow PASS'; Timeout = 60; About = 'Aurora Relay unlock, charged hold, misses, pause and release' }
    'orbital-clock' = @{ Script = 'res://verify/focused/orbital_clock.gd'; Marker = 'FOCUSED orbital-clock PASS'; Timeout = 60; About = 'Orbital Pavilion discovery, movement, saved partial progress and exact accounting' }
    'orbital-strikes' = @{ Script = 'res://verify/focused/orbital_strikes.gd'; Marker = 'FOCUSED orbital-strikes PASS'; Timeout = 120; About = 'Orbital deliveries, save restoration and the lifetime of the planet train in both motion modes' }
    'orbital-link' = @{ Script = 'res://verify/focused/orbital_link.gd'; Marker = 'FOCUSED orbital-link PASS'; Timeout = 120; About = 'Link the clock and Annex in both orders, restore and protect the Lens' }
    'lab-art' = @{ Script = 'res://verify/focused/lab_art.gd'; Marker = 'FOCUSED lab-art PASS'; Timeout = 90; About = 'Orrery lab mounts, observation deck markings and material budget' }
    'arena-show' = @{ Script = 'res://verify/focused/arena_show.gd'; Marker = 'FOCUSED arena-show PASS'; Timeout = 60; About = 'Neon Arena sweep streak, lighting reward and safe reopen' }
    'aurora-sound' = @{ Script = 'res://verify/focused/aurora_sound.gd'; Marker = 'FOCUSED aurora-sound PASS'; Timeout = 60; About = 'Confirm the two-note answer to a successful charged surge' }
    'arena-chime' = @{ Script = 'res://verify/focused/arena_chime.gd'; Marker = 'FOCUSED arena-chime PASS'; Timeout = 60; About = 'Musical answer on the 24th Arena pickup' }
    'vortex-route' = @{ Script = 'res://verify/focused/vortex_route.gd'; Marker = 'FOCUSED vortex-route PASS'; Timeout = 180; About = 'Earn Shockwave IV through the Neon Arena' }
    'harvest-route' = @{ Script = 'res://verify/focused/harvest_route.gd'; Marker = 'FOCUSED harvest-route PASS'; Timeout = 180; About = 'From first shift to earned Aurora and fifth prestige' }
    'ember-route' = @{ Script = 'res://verify/focused/ember_route.gd'; Marker = 'FOCUSED ember-route PASS'; Timeout = 240; About = 'Earn the post-Aurora workshop and reload the Foundry' }
    'harvest-motion' = @{ Script = 'res://verify/focused/harvest_motion.gd'; Marker = 'FOCUSED harvest-motion PASS'; Timeout = 180; About = 'Confirm Harvest twin orbit flights and release' }
    'aurora-motion' = @{ Script = 'res://verify/focused/aurora_motion.gd'; Marker = 'FOCUSED aurora-motion PASS'; Timeout = 180; About = 'Confirm Aurora surge flights and release' }
    'tidal-exit' = @{ Script = 'res://verify/focused/tidal_exit.gd'; Marker = 'FOCUSED tidal-exit PASS'; Timeout = 90; About = 'Check Tidal exit lettering, objective and gate action' }
    'seal-aim' = @{ Script = 'res://verify/focused/seal_aim.gd'; Marker = 'FOCUSED seal-aim PASS'; Timeout = 60; About = 'Check first and final seal feedback against the reticle and bright paper' }
    'bay-checks' = @{ Script = 'res://verify/focused/bay_checks.gd'; Marker = 'FOCUSED bay-checks PASS'; Timeout = 120; About = 'Check Foundry shutters, saves and vacuum limits' }
    'temper' = @{ Script = 'res://verify/focused/temper.gd'; Marker = 'FOCUSED temper PASS'; Timeout = 90; About = 'Earn and fit the optional Ember Shockwave finish once' }
    'riptide' = @{ Script = 'res://verify/focused/riptide.gd'; Marker = 'FOCUSED riptide PASS'; Timeout = 90; About = 'Install the Tidal current fitting and verify aimed range, pressure and reload' }
    'ember-motion' = @{ Script = 'res://verify/focused/ember_motion.gd'; Marker = 'FOCUSED ember-motion PASS'; Timeout = 180; About = 'Confirm Ember bellows flights and release' }
    'tidal-tide' = @{ Script = 'res://verify/focused/tidal_tide.gd'; Marker = 'FOCUSED tidal-tide PASS'; Timeout = 90; About = 'Tide, sea walk, clam prize and their saves' }
    'tidal-motion' = @{ Script = 'res://verify/focused/tidal_motion.gd'; Marker = 'FOCUSED tidal-motion PASS'; Timeout = 180; About = 'Confirm Nautilus undertow flights and release' }
    'harvest-drive' = @{ Script = 'res://verify/focused/harvest_drive.gd'; Marker = 'FOCUSED harvest-drive PASS'; Timeout = 180; About = 'Aim, reverse, strafe and cruise on the 60M floor' }
    'aurora-drive' = @{ Script = 'res://verify/focused/aurora_drive.gd'; Marker = 'FOCUSED aurora-drive PASS'; Timeout = 180; About = 'Aim, reverse, strafe and cruise on the 100M floor' }
    'late-drive' = @{ Script = 'res://verify/focused/late_drive.gd'; Marker = 'FOCUSED late-drive PASS'; Timeout = 180; About = 'Steer Bellows and Piston and keep Tide upgrades' }
    'reef-checks' = @{ Script = 'res://verify/focused/reef_checks.gd'; Marker = 'FOCUSED reef-checks PASS'; Timeout = 90; About = 'Swimming paths outside both Tidal glass envelopes' }
    'prestige-hint' = @{ Script = 'res://verify/focused/prestige_hint.gd'; Marker = 'FOCUSED prestige-hint PASS'; Timeout = 90; About = 'Room-specific promotion targets and reachable ranks before travel' }
    'collector-audio' = @{ Script = 'res://verify/focused/collector_audio.gd'; Marker = 'FOCUSED collector-audio PASS'; Timeout = 90; About = 'Powered rollers, drive motor, air brake and pause' }
    'collector-exterior' = @{ Script = 'res://verify/focused/collector_exterior.gd'; Marker = 'FOCUSED collector-exterior PASS'; Timeout = 90; About = 'Parked body clearance, materials and driver visibility' }
    'roller-contact' = @{ Script = 'res://verify/focused/roller_contact.gd'; Marker = 'FOCUSED roller-contact PASS'; Timeout = 60; About = 'Sparse, angled and last-column suction between the three roller inlets' }
    'ride-collector' = @{ Script = 'res://verify/focused/ride_collector.gd'; Marker = 'FOCUSED ride-collector PASS'; Timeout = 60; About = 'Collector steering, braking and pickup accounting' }
    'cab-clearance' = @{ Script = 'res://verify/focused/cab_clearance.gd'; Marker = 'FOCUSED cab-clearance PASS'; Timeout = 60; About = 'Steering and gauge clearance at both HUD resolutions' }
    'ride-game' = @{ Script = 'res://verify/focused/ride_game.gd'; Marker = 'FOCUSED ride-game PASS'; Timeout = 90; About = 'Drive the Express collector, dismount and reopen' }
    'claim-ticket' = @{ Script = 'res://verify/focused/claim_ticket.gd'; Marker = 'FOCUSED claim-ticket PASS'; Timeout = 90; About = 'Track the Room 101 claim through Port Mail to the conductor' }
    'service-routes' = @{ Script = 'res://verify/focused/service_routes.gd'; Marker = 'FOCUSED service-routes PASS'; Timeout = 120; About = 'Cross all three side routes and restore their upgrades' }
    'piston-strike' = @{ Script = 'res://verify/focused/piston_strike.gd'; Marker = 'FOCUSED piston-strike PASS'; Timeout = 120; About = 'Charged Night Piston feedback and crank recovery' }
    'vortex-aim' = @{ Script = 'res://verify/focused/vortex_aim.gd'; Marker = 'FOCUSED vortex-aim PASS'; Timeout = 60; About = 'Vortex aim, fallback, spiral and release' }
    'port-dispatch' = @{ Script = 'res://verify/focused/port_dispatch.gd'; Marker = 'FOCUSED port-dispatch PASS'; Timeout = 60; About = 'Ocean Terminal chute access, full and partial sends, payout and checkpoint recovery' }
    'garden-pass' = @{ Script = 'res://verify/focused/garden_pass.gd'; Marker = 'FOCUSED garden-pass PASS'; Timeout = 90; About = 'Winter Garden shortcut, travel savings and one-time discovery' }
    'loaded-burst' = @{ Script = 'res://verify/focused/loaded_burst.gd'; Marker = 'FOCUSED loaded-burst PASS'; Timeout = 90; About = 'Shockwave under sustained suction and turns in Sunrise and Midnight Express' }
    'gallery-burst' = @{ Script = 'res://verify/focused/gallery_burst.gd'; Marker = 'FOCUSED gallery-burst PASS'; Timeout = 90; About = 'Matched Sunrise floor reveal, pickup ranges, and airborne paper' }
    'gallery-save' = @{ Script = 'res://verify/focused/gallery_save.gd'; Marker = 'FOCUSED gallery-save PASS'; Timeout = 90; About = 'Sunrise portrait saves, repeat visits and earned shockwave' }
    'tour-gallery' = @{ Script = 'res://verify/focused/tour_gallery.gd'; Marker = 'FOCUSED tour-gallery PASS'; Timeout = 45; About = 'Sunrise gallery passages, imported geometry, navigation, suction and legacy return' }
    'sweep-sound' = @{ Script = 'res://verify/sweep_sound.gd'; Marker = 'SWEEP SOUND PASS'; Timeout = 30; NoSave = $true; About = 'musical sweep streaks, charge and perfect-clear responses' }
    encore = @{ Script = 'res://verify/focused/encore.gd'; Marker = 'ENCORE PASS'; Timeout = 60; NoSave = $true; About = 'mastery saves, audio beds and transient effects' }
    tour = @{ Script = 'res://verify/focused/tour.gd'; Marker = 'TOUR pass'; Timeout = 90; NoSave = $true
        Out = $true; About = 'six full clears, five prestige transfers, optional slower route, payout and recovery' }
    drift = @{ Script = 'res://verify/focused/drift.gd'; Marker = 'DRIFT pass'; Timeout = 90; NoSave = $true
        Out = $true; Extra = @('4819'); About = 'directional suction, local slides, walkable cut and exact drift restoration' }
    'vacuum-suction' = @{ Script = 'res://verify/focused/vacuum_suction.gd'; Marker = 'FOCUSED vacuum suction PASS'; Timeout = 45; NoSave = $true
        About = 'nozzle lift, hose sockets, release and Low motion' }
    music = @{ Script = 'res://verify/focused/music.gd'; Marker = 'FOCUSED music PASS'; Timeout = 90
        About = 'room music fade, crossfade, ducking, pause; game wiring for dialogue ducking and room change' }
    foley = @{ Script = 'res://verify/focused/foley.gd'; Marker = 'FOCUSED foley PASS'; Timeout = 90
        About = 'procedural cue decode, menu and shop, vacuum lifecycle and caps, payout and door events' }
    voice = @{ Script = 'res://verify/voice_checks.gd'; Marker = 'Voice checks passed'; Timeout = 90; NoSave = $true
        About = 'existing cleaner voice checks: local MP3s, pause/resume, barks, event priority' }
    narrator = @{ Script = 'res://verify/focused/narrator.gd'; Marker = 'FOCUSED narrator PASS'; Timeout = 90
        About = 'tutorial narrator triggers, zero-overlap priority with cleaner, reload/stage guards, pause/resume and mute' }
    'ui-art' = @{ Script = 'res://verify/focused/ui_art.gd'; Marker = 'FOCUSED ui-art PASS'; Timeout = 90; About = 'Campaign art and Afterglow icon contract' }
    ui = @{ Script = 'res://verify/focused/ui_fit.gd'; Marker = 'FOCUSED ui_fit PASS'; Timeout = 90
        About = 'every menu, shop and card fits its frame' }
    core = @{ Script = 'res://verify/checks.gd'; Marker = 'Deterministic checks complete. Failures: 0'; Timeout = 90
        About = 'existing deterministic ledger/save checks (the full suite''s engine-only phase)' }
}
$Aliases = @{
    audio = @('collector-audio', 'aurora-sound', 'arena-chime', 'arcane-sound', 'void-synth', 'tour-engine', 'gallery-foley', 'sweep-sound', 'voice', 'narrator', 'music', 'foley')
    'boss-melee' = @('boss-melee-mechanics', 'boss-melee-duels', 'boss-melee-gunners')
    economy = @('economy-sp', 'economy-cash')
    all = @($Cases.Keys)
}

# Changed path (forward slashes, regex) -> cases it can break.
$ChangeMap = @(
    @('^(game/(campaign\.gd|ledger\.gd|campaign/(journey|profile_records|skill_training|skill_registry|skill_ring|skill_passives|ability_belt|supplies|activity_record|boss_build)\.gd)|verify/(fixtures/old_save|focused/(old_saves|skill_training)\.gd))', 'beta-migration', 'beta-journey'),
    @('^verify/focused/beta_migration\.gd', 'beta-migration'),
    @('^(game/(main\.gd|sounds\.gd|campaign/cleaning_|factory/(factory_host|valley/|boss/))|ui/(campaign_shop|loadout_page|skill_tree|skill_slot|skill_dialog)|verify/focused/beta_journey\.gd)', 'beta-journey'),
    @('^(game/(factory/boss/|campaign/boss_build\.gd)|scripts/play_boss\.py|verify/focused/boss_(play|pace|replay|decisions)\.gd)', 'boss-replay'),
    @('^(game/(controls\.gd|options\.gd|campaign\.gd|ledger\.gd|campaign/(journey|activity_record)\.gd|scale/(grand_tour\.(gd|tscn)|activities/(ocean/|express/|neon/|venue_arcade|mouse_keys)))|ui/(campaign_menus|settings_panel|journey_overlay|deco_scope|show\.gd|shows/)|verify/focused/(beta_ui|controls)\.gd)', 'beta-ui'),
    @('^(ui/(game_guide|shift_subtitles)|game/(narrator_voice|scale/(tour_audio_director|activities/orbital_scope))|verify/focused/(game_guide|shift_subtitles|menu_gallery|games_open_close|arcade_gallery))\.gd', 'beta-ui'),
    @('^game/(campaign|ledger|campaign/(journey|profile_records|skill_training|supplies))\.gd', 'pace-loadouts', 'works-reentry', 'works-reserve', 'finale-saves'),
    @('^(game/campaign/(ability_belt|skill_registry|skill_ring|skill_passives|upgrade_trials|bag_ladder)|verify/fixtures/staged_skills|verify/focused/(pace_loadouts|(foundry|express|aurora)_pace))\.gd', 'pace-loadouts'),
    @('^(game/(campaign/venue_identity|factory/valley/valley_(scene|paper|field))|verify/fixtures/old_save_facts)\.gd', 'works-reentry', 'works-reserve', 'finale-saves'),
    @('^(game/campaign/foil|verify/focused/works_reentry)\.gd', 'works-reentry'),
    @('^(game/(sounds\.gd|factory/factory_host\.(gd|tscn))|verify/fixtures/old_saves_)', 'works-reserve', 'finale-saves'),
    @('^(game/factory/(valley/valley_(hud|skills)|boss/boss_(scene|book|hud))|ui/campaign_menus|verify/focused/works_reserve)\.(gd|tscn)', 'works-reserve'),
    @('^(game/(factory/boss/|campaign/item_wall\.gd)|ui/(skill_point_notice|loadout_page)\.gd|verify/focused/finale_saves\.gd)', 'finale-saves'),
    @('^game/(campaign/venue_link|scale/(grand_tour|activities/venue_arcade))\.(gd|tscn)', 'one-instruction-rules'),
    @('^(game/(controls|campaign/(one_task|winter_press)|scale/(aurora_show|express_passage|maps/(winter/works|ocean/sailing)))|ui/(hud|toast)|verify/focused/one_instruction(_rules)?)\.gd|^game/scale/deliveries/', 'one-instruction-rules'),
    @('^game/scale/(deliveries/|field\.gd)', 'deliveries', 'deliveries-live'),
    @('^verify/focused/deliveries\.gd', 'deliveries'),
    @('^verify/focused/deliveries_live\.gd', 'deliveries-live', 'neon-encore'),
    @('^(game/(scale/(tour|deliveries/(neon_(prize|recipe|show)|director)|activities/venue_arcade)|campaign/(supplies|upgrade_trials))|verify/focused/neon_encore)\.gd', 'neon-encore'),
    @('^(game/scale/(boost_art|drive_enamel)|verify/tour_boost_art|ui/art/)', 'boost-art'),
    @('^(ui/(art/|ui_art\.gd)|verify/focused/ui_art\.gd)', 'ui-art', 'boost-art', 'skill-training', 'skill-passives', 'skill-tree-shop', 'skill-point-notice', 'skill-cleaning', 'campaign-menus', 'campaign-shop', 'collection-shop', 'campaign-title', 'boss-build'),
    @('^(game/tool_animation|verify/focused/crew_wrist|assets/props/(crew-pickup|vacuum-grip))', 'crew-wrist'),
    @('^(game/(scale/|tool_animation\.gd)|verify/tour_motion\.gd|assets/props/(lobby-vac-equipped|vacuum-grip))', 'tour-motion'),
    @('^(game/scale/(tour|grand_tour|lost_key|field)\.gd|verify/focused/tour_recovery)', 'tour-recovery'),
    @('^(game/scale/(tour|grand_tour|lost_key|field)\.gd|verify/focused/sweep_save)', 'sweep-save'),
    @('^game/main\.gd$', 'furniture', 'tour-entry'),
    @('^(game/campaign/hotel_access|verify/focused/hotel_access|game/(venue|paper_field|ledger|main)\.gd)', 'hotel-access'),
    @('^(game/campaign/milestones|verify/focused/milestones)', 'milestones'),
    @('^(game/campaign/stride|verify/focused/stride)', 'stride'),
    @('^(game/campaign/tour_access|verify/focused/tour_access|game/scale/(field|view|scrap_locator)\.gd)', 'tour-access'),
    @('^(game/campaign/passage_doors|verify/focused/passage_doors)', 'passage-doors'),
    @('^(game/(campaign/portrait_hunt|scale/(grand_tour|rooms|field))|verify/focused/ballroom_edge)', 'ballroom-edge','ballroom-edge-low'),
    @('^(game/campaign/portrait_hunt|verify/focused/portrait_hunt)', 'portrait-hunt'),
    @('^(game/(main|paper_view|paper_field|confetti\.gdshader)|verify/focused/paper_light)', 'paper-light'),
    @('^(game/campaign/paper_scan|verify/focused/paper_scan)', 'paper-scan'),
    @('^(game/campaign/gallery_voice|verify/focused/gallery_voice)', 'gallery-voice'),
    @('^(game/campaign/room_pace|verify/focused/room_pace)', 'room-pace'),
    @('^(game/campaign/mail_ship|verify/focused/mail_ship)', 'mail-ship'),
    @('^(game/campaign/mail_foley|scripts/audio/mail_ship|assets/audio/mail/)', 'mail-ship', 'connected-detours'),
    @('^(scripts/blender/(parcel_pier|contract_halls)|assets/scale/ocean|verify/contract_halls|game/campaign/mail_ship)', 'halls', 'mail-ship', 'port-counter', 'connected-detours'),
    @('^(scripts/blender/(winter_terrace|contract_halls)|assets/scale/winter|verify/contract_halls)', 'halls', 'press-sight', 'winter-route', 'garden-pass'),
    @('^(game/campaign/winter_press|verify/focused/winter_press)', 'winter-press'),
    @('^(game/campaign/shock_pull|verify/focused/shock_pull)', 'shock-pull'),
    @('^(game/(campaign/item_wall|desk_finish|venue)|assets/props/hotel-reception|verify/focused/item_wall)', 'item-wall'),
    @('^(game/campaign/ability_belt|verify/focused/ability_belt)', 'ability-belt'),
    @('^(game/campaign/hotel_doors|verify/focused/hotel_doors)', 'hotel-doors'),
    @('^(game/campaign/tour_doors|verify/focused/tour_doors)', 'tour-doors'),
    @('^(game/campaign/run_economy|verify/focused/run_economy)', 'run-economy'),
    @('^(game/campaign/journey|verify/focused/journey)', 'journey'),
    @('^(game/campaign/campaign_menus|verify/focused/campaign_menus|ui/(campaign_menus|journey_overlay))', 'campaign-menus'),
    @('^(game/campaign/campaign_shop|verify/focused/campaign_shop|ui/(campaign_shop|journey_overlay))', 'campaign-shop'),
    @('^(game/(main|campaign/(find_offer|supplies))|ui/(campaign_shop|journey_overlay)|verify/focused/finish_help)', 'finish-help'),
    @('^(game/(ledger|main|paper_field|campaign/(journey|supplies|paper_scan))|verify/focused/(connected_effects|hotel_find))', 'hotel-find'),
    @('^(game/(main|campaign/(journey|supplies|paper_scan|upgrade_trials))|ui/(campaign_shop|skill_tree)|verify/focused/hotel_find)', 'collection-find'),
    @('^(game/(ledger|campaign/(journey|supplies))|verify/focused/(hotel_bag_floor|journey_upgrade))', 'hotel-bag-floor'),
    @('^(game/campaign/journey_upgrade|verify/focused/journey_upgrade|game/campaign/(profile_records|journey|supplies))', 'journey-upgrade'),
    @('^(game/campaign/press_profile|verify/focused/press_profile|game/campaign/(journey|winter_press))', 'press-profile'),
    @('^(game/campaign/port_counter|verify/focused/port_counter|ui/port_counter)', 'port-counter'),
    @('^(verify/focused/(journey_cycles|tidal_detour)|game/campaign/(journey|ability_belt|supplies)|ui/campaign_menus)', 'tidal-detour'),
    @('^(verify/focused/journey_cycles|game/campaign/(journey|milestones|profile_records|supplies)|ui/ui_theme)', 'wallet-cycles'),
    @('^(verify/focused/uniform_sales|game/(sounds|scale/(grand_tour|port_dispatch)|campaign/(venue_link|supplies)))', 'rapid-confirmation'),
    @('^(game/campaign/journey_cycles|verify/focused/journey_cycles|game/campaign/(journey|milestones))', 'journey-cycles'),
    @('^(game/campaign/connected_route|verify/focused/(connected_route|hotel_complete)|game/main|ui/(campaign|journey_overlay))', 'connected-route', 'connected-route-collection'),
    @('^game/(campaign|ledger|paper_field|campaign/(journey|supplies|skill_training|venue_identity|upgrade_trials|bag_ladder|foil|hotel_access|hotel_doors|lobby_show|club_show))\.gd', 'connected-route-collection'),
    @('^(game/campaign/connected_gallery|verify/focused/connected_gallery|game/campaign/venue_link)', 'connected-gallery'),
    @('^(game/campaign/connected_tour|verify/focused/connected_tour|game/campaign/(tour_doors|journey|venue_link))', 'connected-tour'),
    @('^(game/(campaign(\.gd|/(journey|profile_records|venue_link))|scale/grand_tour|main)|ui/journey_overlay|verify/focused/(connected_restart|tour_stale))', 'tour-stale'),
    @('^(game/(campaign/(journey|supplies|venue_link|room_pace)|main|scale/grand_tour)|ui/campaign_shop|verify/focused/(connected_restart|journey_cycles|motor_doors))', 'motor-doors'),
    @('^(game/(campaign/(supplies|journey|milestones)|scale/tour)|verify/focused/storage_choice)', 'storage-choice'),
    @('^(game/(paper_field|ledger|main|campaign/journey)|verify/focused/(fan_sweep|boost_continuity))', 'fan-sweep'),
    @('^(game/(campaign(\.gd|/(journey|profile_records|supplies))|ledger)|verify/focused/(journey|concurrent_save))', 'concurrent-save'),
    @('^(game/campaign/connected_restart|verify/focused/connected_restart|ui/campaign_menus)', 'connected-restart'),
    @('^(game/campaign/connected_effects|verify/focused/connected_effects|ui/ability_strip|game/campaign/hotel_cast)', 'connected-effects'),
    @('^(game/campaign/connected_detours|verify/focused/connected_detours|game/campaign/(mail_ship|winter_press))', 'connected-detours'),
    @('^(game/campaign/hotel_machine|verify/focused/hotel_machine|game/campaign/hotel_cast)', 'hotel-machine'),
    @('^(game/campaign/connected_motor|verify/focused/connected_motor|game/scale/void_synth|game/campaign/supplies)', 'connected-motor'),
    @('^(game/campaign/room_stats|verify/focused/room_stats|game/campaign/room_pace)', 'room-stats'),
    @('^(game/campaign/cast_feedback|verify/focused/cast_feedback|ui/(cast_receipt|ability_strip))', 'cast-feedback'),
    @('^(game/campaign/shift_subtitles|verify/focused/shift_subtitles|ui/shift_subtitles)', 'shift-subtitles'),
    @('^(game/(main|ledger|paper_field|venue)\.gd|verify/focused/(hotel_aim|short_press))', 'hotel-aim'),
    @('^(game/(main|ledger|look_motion|paper_field|venue|station_marquee|scale/service_station)\.gd|verify/focused/first_sale|ui/hud\.gd)', 'first-sale'),
    @('^(game/campaign/shift_receipts|verify/focused/shift_receipts|game/campaign/room_pace|ui/shift_subtitles|ui/cast_receipt)', 'shift-receipts'),
    @('^(game/(main|ledger|scale/grand_tour|campaign/(venue_link|journey|upgrade_trials|supplies))\.gd|ui/(hud|campaign_shop|journey_overlay)\.gd|verify/focused/collection_unload\.gd)', 'collection-unload'),
    @('^(game/(paper_field|venue|main|campaign/(room_surface|hotel_access|hall_plan|tour_access|tour_doors|journey|venue_identity|milestones)|scale/(grand_tour|field|view|rooms|tour|service_station|service_beacon|port_dispatch|garden_pass|foundry_bays))\.gd|verify/focused/collection_floors\.gd)', 'collection-floors'),
    @('^(game/scale/maps/neon/|verify/focused/map_neon\.gd)', 'map-neon'),
    @('^(game/scale/maps/ocean/|verify/focused/map_ocean\.gd)', 'map-ocean'),
    @('^(game/scale/maps/foundry/|verify/focused/map_foundry\.gd)', 'map-foundry'),
    @('^(game/scale/maps/aurora/|verify/focused/map_aurora\.gd)', 'map-aurora'),
    @('^(game/scale/maps/|game/(campaign/(hall_plan|room_surface|tour_access)|scale/(field|view|grand_tour|service_station|rooms|activities/venue_arcade))\.gd|verify/focused/collection_maps\.gd)', 'collection-maps'),
    @('^(game/scale/maps/orbital/|verify/focused/map_orbital\.gd)', 'map-orbital'),
    @('^(game/scale/maps/tidal/|verify/focused/map_tidal\.gd)', 'map-tidal'),
    @('^(game/scale/maps/express/|verify/focused/map_express\.gd)', 'map-express'),
    @('^(game/(campaign/(activity_record|orrery_record|journey|venue_identity|venue_link)|scale/(activities/|orrery_|grand_tour|service_passage|arena_show|boost_art|tour))|verify/focused/collection_activities)', 'collection-activities'),
    @('^(game/campaign/winter_press|verify/focused/works_winter)', 'works-winter'),
    @('^(game/scale/activities/ocean/|verify/focused/works_ocean)', 'works-ocean'),
    @('^(game/scale/orrery_(arcade|space|trials)|game/scale/activities/orbital_|verify/focused/works_orbital)', 'works-orbital'),
    @('^(game/campaign/(skill_training|skill_ring|journey|supplies|ability_belt)|verify/focused/skill_training)', 'skill-training'),
    @('^(game/(main|sounds\.|scale/grand_tour|campaign/(skill_ring|skill_passives|cleaning_|ability_belt|paper_scan|venue_link))|ui/(ability_strip|journey_overlay)|verify/focused/skill_cleaning)', 'skill-cleaning'),
    @('^(game/(campaign/(skill_ring|skill_passives|ability_belt|boss_build)|factory/boss/boss_(scene|projectiles|hud|audio))|ui/ability_strip|verify/focused/skill_passives)', 'skill-passives'),
    @('^(ui/passive_cues\.|game/campaign/passive_bank\.|assets/audio/passives/|scripts/audio/passive)', 'skill-cleaning', 'skill-passives'),
    @('^(game/(campaign/(paper_finish|ability_belt)|scale/(material_pull|paper_response|paper_finish|field\.|view\.|ridge|grand_tour\.)|sounds\.)|assets/audio/foley/paper_|scripts/audio/paper_contacts|ui/paper_hint|verify/focused/paper_(finishes|play))', 'paper-finishes', 'paper-play'),
    @('^(game/(main\.|ledger\.|paper_field\.|paper_view\.|confetti\.gdshader|campaign/paper_finish|sounds\.)|ui/paper_hint|verify/focused/paper_(finishes|play))', 'paper-static', 'paper-finishes'),
    @('^(ui/(campaign_shop|skill_tree)|verify/focused/skill_tree_shop)', 'skill-tree-shop'),
    @('^(ui/skill_point_notice|verify/focused/skill_point_notice)', 'skill-point-notice'),
    @('^(game/campaign/(foil|journey|upgrade_trials|supplies)|verify/focused/collection_(economy|shopper))', 'collection-economy'),
    @('^game/campaign/(supplies|upgrade_trials)\.gd', 'collection-effects', 'collection-route', 'collection-shop'),
    @('^verify/focused/collection_effects\.gd', 'collection-effects'),
    @('^verify/focused/collection_route\.gd', 'collection-route'),
    @('^(verify/focused/collection_shop|ui/campaign_shop)\.gd', 'collection-shop'),
    # Both reports use the campaign order, arcade prizes and reset price.
    @('^(game/(campaign|ledger|main|paper_field)|ui/campaign_shop)\.gd', 'economy'),
    @('^game/campaign/(journey|venue_identity|venue_link|profile_records|milestones|supplies|skill_training|room_pace|tour_doors|activity_record|orrery_record|portrait_hunt|foil)\.gd', 'economy'),
    @('^game/(scale/(tour|grand_tour|tour_gate|lost_key|service_passage|activities/venue_arcade)|factory/(factory_host|valley/valley_(scene|paper|field)))\.(gd|tscn)', 'economy'),
    @('^game/scale/(activities/([^/]+/(arcade|trials)|ocean/island)|orrery_(arcade|trials))\.gd', 'economy'),
    @('^game/(campaign/(skill_ring|skill_registry|skill_passives|ability_belt|boss_build|item_wall)|factory/boss/(boss_scene|boss_book))\.gd', 'economy-sp'),
    @('^game/scale/(activities/orbital_scope|(express|orbital|tidal)_passage)\.gd', 'economy-sp'),
    @('^(ui/(skill_tree|skill_dialog|skill_point_notice)|verify/focused/(skill_training|whole_game|economy_sp))\.gd', 'economy-sp'),
    @('^(game/(unload_sack|campaign/(upgrade_trials|bag_ladder|stride|lobby_show|club_show)|scale/(tour_shop|service_station))|verify/focused/(economy_cash|collection_(economy|shopper)))\.gd', 'economy-cash'),
    @('^verify/fixtures/economy_sp[_.]', 'economy-sp'),
    @('^verify/fixtures/economy_cash[_.]', 'economy-cash'),
    @('^(scripts/(test_)?economy[_./]|verify/fixtures/economy_(?!(sp|cash)[_.]))', 'economy'),
    @('^(game/campaign/(foil|journey|upgrade_trials|supplies|stride)|verify/focused/collection_(pacing|shopper))', 'collection-pacing'),
    @('^(game/factory/(boss/(boss_scene|boss_audio)|factory_host)|verify/focused/boss_entry)', 'boss-entry'),
    @('^(game/factory/(boss/|factory_host|valley/valley_(scene|hud|architecture))|game/campaign/(ability_belt|boss_build|skill_|journey)|ui/(campaign_shop|loadout_page|skill_tree)|verify/focused/(boss_build|fight_kit_shots))', 'boss-build'),
    @('^(game/factory/boss/|verify/focused/boss_fairness|verify/fixtures/proprietor_trials)', 'boss-fairness'),
    @('^(game/factory/boss/|verify/focused/boss_melee\.gd)', 'boss-melee'),
    @('^(game/factory/boss/|verify/focused/boss_(decisions|pace)|verify/fixtures/proprietor_trials)', 'boss-decisions'),
    @('^(game/factory/boss/(proprietor|assets/proprietor)|verify/focused/proprietor_motion)', 'proprietor-motion'),
    @('^(game/factory/boss/(cleaner|assets/cleaner)|verify/focused/cleaner_motion)', 'cleaner-motion'),
    @('^(game/scale/activities/neon/|verify/focused/works_neon)', 'works-neon'),
    @('^(game/scale/activities/(neon/(kart_audio|kart_race)|activity_audio|venue_arcade)|assets/audio/circuit/|verify/focused/kart_audio)', 'kart-audio'),
    @('^(game/scale/activities/foundry/|verify/focused/works_foundry)', 'works-foundry'),
    @('^(game/scale/activities/tidal/|verify/focused/works_tidal)', 'works-tidal'),
    @('^(game/scale/activities/express/|verify/focused/works_express)', 'works-express'),
    @('^(game/curtain_call/|scripts/(audio|blender)/curtain_call|scripts/audio/rift_tear_|verify/focused/curtain_call)', 'curtain-call'),
    @('^(game/campaign/shift_counts|verify/focused/shift_counts|ui/shift_counts|ui/hud)', 'shift-counts'),
    @('^(game/campaign/connected_excursions|verify/focused/connected_excursions|game/(campaign/venue_link|scale/(grand_tour|polar_expedition|service_passage)))', 'connected-excursions'),
    @('^(game/(campaign/(journey|supplies|milestones)|scale/(grand_tour|tour|field|lost_key))\.gd|verify/focused/(legacy_departure|uniform_sales|connected_restart|journey_cycles)\.gd)', 'legacy-departure','legacy-departure-low'),
    @('^(game/(campaign/(find_offer|portrait_hunt|venue_link|supplies)|scale/grand_tour)\.gd|ui/(campaign_shop|journey_overlay)\.gd|verify/focused/(tour_finish|portrait_hunt|finish_help)\.gd)', 'tour-finish','tour-finish-low'),
    @('^(game/(discoveries|scale/(grand_tour|lost_key)|campaign/(item_wall|supplies|journey))\.gd|ui/(collectible_reveal|campaign_menus|journey_overlay)\.gd|verify/focused/(key_card|room_clue|connected_excursions)\.gd)', 'key-card','room-clue'),
    @('^(game/(main|campaign/(journey|milestones|room_pace|supplies|venue_link)|scale/(grand_tour|service_passage|tour))\.gd|ui/(journey_overlay)\.gd|verify/focused/(same_draw|service_draw|ocean_credit|connected_service_save|connected_detours|connected_restart|journey_cycles)\.gd)', 'same-draw','same-draw-idle','service-draw','ocean-credit','connected-riptide'),
    @('^(game/(campaign/(journey|venue_link|supplies)|scale/(grand_tour|service_passage|tidal_passage|orbital_passage))\.gd|ui/(journey_overlay|hud)\.gd|verify/focused/(connected_service_save|connected_restart|journey_cycles)\.gd)', 'connected-service-save'),
    @('^(game/campaign/connected_sight|verify/focused/connected_sight|game/(campaign/portrait_hunt|scale/service_passage))', 'connected-sight'),
    @('^(game/campaign/impeller_return|verify/focused/impeller_return|game/(ledger|campaign/supplies)|ui/campaign_shop)', 'impeller-return'),
    @('^(game/campaign/press_sight|verify/focused/press_sight|game/(campaign/(winter_press|shock_pull)|scale/field))', 'press-sight'),
    @('^(game/campaign/connected_legacy_path|verify/focused/connected_legacy_path|game/(campaign/journey|profile_records|ledger))', 'connected-legacy-path'),
    @('^(game/(sounds|campaign/(machine_bank|venue_link))|verify/focused/machine_bank|assets/audio/machine/|scripts/audio/machine_bank)', 'machine-bank', 'connected-effects', 'connected-mix'),
    @('^(game/campaign/connected_mix|verify/focused/connected_mix|game/(scale/(sweep_sound|encore|arena_chime)|campaign/venue_link))', 'connected-mix'),
    @('^(game/campaign/connected_speech|verify/focused/connected_speech|game/(main|campaign/(gallery_voice|room_audio|venue_link)|scale/grand_tour))', 'connected-speech'),
    @('^(game/campaign/cash_delta|verify/focused/cash_delta|ui/hud)', 'cash-delta'),
    @('^(game/campaign/uniform_sales|verify/focused/uniform_sales|game/campaign/(supplies|journey))', 'uniform-sales'),
    @('^(verify/focused/uniform_sales|game/campaign/(journey|supplies))', 'full-belt', 'partial-service', 'migrated-q', 'migrated-q-low'),
    @('^(verify/focused/full_belt|game/(main|scale/grand_tour|campaign/(venue_link|ability_belt))|ui/ability_strip)', 'full-belt'),
    @('^(verify/focused/partial_service|ui/campaign_shop|game/(ledger|campaign/venue_link))', 'partial-service'),
    @('^(verify/focused/(garden_approach|connected_detours)|game/(scale/(grand_tour|garden_pass)|campaign/(venue_link|ability_belt))|ui/campaign_shop)', 'garden-approach', 'garden-approach-low', 'garden-instant', 'garden-owned', 'garden-full', 'garden-approach-sale', 'garden-approach-sale-low', 'garden-approach-sale-owned', 'garden-approach-sale-owned-low', 'garden-approach-sale-full', 'garden-approach-sale-full-low'),
    @('^(verify/focused/migrated_q|game/(scale/(grand_tour|garden_pass)|campaign/(venue_link|ability_belt)))', 'migrated-q', 'migrated-q-low'),
    @('^(game/campaign/price_migration|verify/focused/price_migration|game/campaign/(supplies|journey))', 'price-migration'),
    @('^(game/(main|scale/grand_tour|campaign/(ability_belt|supplies))\.gd|verify/focused/(held_rate|boost_continuity|short_press))', 'held-rate'),
    @('^(game/(scale/grand_tour|campaign/(journey|venue_link|ability_belt|supplies|profile_records))\.gd|verify/focused/timer_close\.gd)', 'timer-close'),
    @('^(game/(scale/(grand_tour|ride_collector|service_passage|polar_expedition)|campaign/(journey|venue_link|ability_belt|supplies))\.gd|ui/(ability_strip|journey_overlay)\.gd|verify/focused/(boost_visits|boost_continuity|connected_excursions|cast_feedback))', 'boost-visits'),
    @('^(game/(main|campaign/(ability_belt|journey|supplies))\.gd|verify/focused/(fan_stow|boost_continuity)\.gd)', 'fan-stow'),
    @('^(game/(campaign/(journey|supplies)|ledger|main|sounds)|verify/focused/(skate_full|boost_continuity))', 'skate-full'),
    @('^(game/(campaign/(journey|supplies)|ledger|main|sounds)|verify/focused/(skate_full|skate_shock|boost_continuity))', 'skate-shock'),
    @('^(game/campaign/boost_continuity|verify/focused/boost_continuity|game/main|game/scale/grand_tour|game/campaign/(ability_belt|stride|supplies))', 'boost-continuity'),
    @('^(game/campaign/connected_riptide|verify/focused/connected_riptide|game/(scale/(grand_tour|tour)|campaign/venue_link))', 'connected-riptide'),
    @('^(game/campaign/sunfire_return|verify/focused/sunfire_return|game/main|ui/campaign_shop)', 'sunfire-return'),
    @('^(game/campaign/campaign_money_fit|verify/focused/campaign_money_fit|ui/(campaign_shop|hud|port_counter))', 'campaign-money-fit'),
    @('^(game/campaign/easy_empty_continuity|verify/focused/easy_empty_continuity|game/campaign/(supplies|journey)|game/(ledger|main|scale/grand_tour))', 'easy-empty-continuity'),
    @('^(game/campaign/hand_only|verify/focused/hand_only|game/(scale/grand_tour|main|tool_animation))', 'hand-only'),
    @('^(game/campaign/short_press|verify/focused/short_press|game/(main|scale/grand_tour))', 'short-press'),
    @('^(game/campaign/shot_quote|verify/focused/shot_quote|game/campaign/(venue_link|supplies)|ui/(campaign_shop|journey_overlay)|game/scale/grand_tour)', 'shot-quote'),
    @('^(game/campaign/sunfire_stamp|verify/focused/sunfire_stamp|game/campaign/venue_link|game/scale/(forge_show|tour))', 'sunfire-stamp'),
    @('^(game/(main|campaign|ledger|scale/(grand_tour|tour))\.gd|ui/interface\.gd|verify/focused/campaign_title)', 'campaign-title'),
    @('^(game/scale/(grand_tour|sweep_sound)|assets/audio/sweep/|verify/sweep_sound|default_bus_layout)', 'sweep-sound'),
    @('^(game/scale/|assets/audio/encore/|verify/focused/encore)', 'encore'),
    @('^(game/scale/(tour|tour_shop|grand_tour|field|station|gate)\.gd|verify/focused/(first_prestige|first_routes))', 'first-prestige'),
    @('^(game/(main\.gd|scale/(tour|tour_shop|grand_tour|view|pulse_iris|void_synth)\.gd)|verify/focused/(tour_upgrades|workshop_play|workshop_repeat|workshop_route)|ui/)', 'tour-upgrades', 'workshop-play', 'workshop-repeat', 'workshop-route'),
    @('^(game/scale/(grand_tour|pulse_iris)\.gd|verify/focused/rune_circle)', 'rune-circle'),
    @('^(game/scale/(grand_tour|void_synth)\.gd|assets/audio/arcane/|scripts/audio/arcane|verify/focused/arcane_sound)', 'arcane-sound'),
    @('^(game/scale/|verify/focused/tour|verify/scale_field)', 'tour', 'scale-field', 'halls', 'tour-entry', 'tour-route', 'tour-contracts'),
    @('^(game/unload_sack\.gd|assets/props/(cleanup-station|tour-portal|room-gate)\.)', 'tour-contracts'),
    @('^game/unload_sack\.gd', 'port-dispatch', 'rapid-confirmation'),
    @('^(game/(discoveries|collectible_drop|scale/lost_key)|ui/collectible_reveal)', 'tour-entry'),
    @('^(game/scale|verify/focused)/gallery_foley', 'gallery-foley'),
    @('^(game/(sounds|scale/grand_tour)\.gd|assets/props/polar-|verify/focused/tour_engine)', 'tour-engine'),
    @('^(game/(scale/(grand_tour|polar_expedition))\.gd|assets/props/polar-|game/scale/wind_charge|verify/focused/polar_expedition)', 'polar-expedition'),
    @('^(game/scale/(tour|field)\.gd|verify/focused/tour_pacing)', 'tour-pacing'),
    @('^(game/scale/(updraft|field|view|grand_tour)|verify/focused/updraft)', 'updraft'),
    @('^(game/scale/(lost_key|grand_tour)|verify/focused/room_clue)', 'room-clue'),
    @('^(game/scale/(lost_key|grand_tour|scrap_locator)|verify/focused/key_safe)', 'key-safe'),
    @('^(game/scale/(field|tour|grand_tour|updraft)|verify/focused/first_routes)', 'first-routes'),
    @('^(game/scale/(field|view|grand_tour)\.gd|verify/focused/tower_scale)', 'tower-scale'),
    @('^(game/sounds.gd|game/scale/(void_intake|void_synth|grand_tour)\.gd|assets/audio/void/|scripts/audio/void_synth|verify/focused/void_synth)', 'void-synth'),
    @('^(game/scale/(feats|tour|grand_tour)|verify/focused/feats)', 'feats'),
    @('^(game/scale/(aurora_show|grand_tour|tour|field|rooms|view)\.gd|verify/focused/aurora_show)', 'aurora-show'),
    @('^(game/(tool_animation|main|scale/grand_tour)\.gd|assets/props/(vacuum-grip|lobby-vac-equipped)|verify/focused/grip_load)', 'grip-load'),
    @('^(game/scale/(grand_tour|skill_reveal|tour|boost_art|prestige_hint)\.gd|verify/focused/skill_reveal)', 'skill-reveal'),
    @('^(game/scale/(grand_tour|scrap_locator|forge_show|field)\.gd|verify/focused/scrap_locator)', 'scrap-locator'),
    @('^(game/scale/(grand_tour|forge_show|field)\.gd|verify/focused/aim_contrast)', 'aim-contrast'),
    @('^(game/scale/(tour|grand_tour|aurora_show|field)\.gd|verify/focused/(afterglow|first_routes))', 'afterglow'),
    @('^(game/scale/(orbital_clock|grand_tour|tour|field|rooms)\.gd|assets/props/orbital-clock|scripts/blender/orbital_clock|verify/focused/orbital_clock)', 'orbital-clock'),
    @('^(game/scale/deliveries/orbital_(show|recipe)|verify/focused/orbital_strikes)', 'orbital-strikes'),
    @('^(game/scale/(orbital_clock|orbital_passage|service_passage|grand_tour|tour|field)\.gd|verify/focused/(service_routes|orbital_link))', 'orbital-link'),
    @('^(game/scale/orbital_passage|verify/focused/lab_art)\.gd$', 'lab-art'),
    @('^(game/scale/(arena_show|pulse_iris|grand_tour|tour|field|rooms)\.gd|assets/props/arena-marquee|scripts/blender/arena_marquee|verify/focused/arena_show)', 'arena-show'),
    @('^(game/sounds|game/scale/grand_tour|assets/audio/aurora/|scripts/audio/aurora_surge|verify/focused/aurora_sound)', 'aurora-sound'),
    @('^(game/scale/(arena_chime|arena_show|grand_tour)\.gd|assets/audio/arena/|verify/focused/arena_(show|chime))', 'arena-chime'),
    @('^(game/scale/(view|field|tour|grand_tour|arena_show|pulse_iris)\.gd|verify/focused/vortex_aim)', 'vortex-aim'),
    @('^(game/scale/(view|field|tour|grand_tour|orbital_clock|pulse_iris)\.gd|verify/focused/harvest_motion)', 'harvest-motion'),
    @('^(game/scale/(view|field|tour|grand_tour|aurora_show|pulse_iris)\.gd|game/scale/ridge\.gdshader|verify/focused/aurora_motion)', 'aurora-motion'),
    @('^(game/scale/deliveries/|game/scale/maps/tidal/|game/campaign/venue_link\.gd|verify/focused/tidal_tide)', 'tidal-tide'),
    @('^(game/scale/(view|field|tour|grand_tour|forge|pulse_iris)\.gd|game/scale/ridge\.gdshader|verify/focused/ember_motion)', 'ember-motion'),
    @('^(game/scale/(view|field|tour|grand_tour|forge|pulse_iris)\.gd|game/scale/ridge\.gdshader|verify/focused/tidal_motion)', 'tidal-motion'),
    @('^(game/scale/(view|field|tour|grand_tour|orbital_clock|pulse_iris)\.gd|verify/focused/harvest_drive)', 'harvest-drive'),
    @('^(game/scale/(view|field|tour|grand_tour|aurora_show|pulse_iris)\.gd|verify/focused/aurora_drive)', 'aurora-drive'),
    @('^(game/scale/(view|field|tour|grand_tour|aurora_show|pulse_iris)\.gd|verify/focused/late_drive)', 'late-drive'),
    @('^(game/scale/(marine_life|reef_school|whale_skin|rooms|tidal_passage)\.|assets/scale/tidal-whale|verify/focused/reef_checks)', 'reef-checks'),
    @('^(game/scale/(prestige_hint|tour|grand_tour)\.gd|verify/focused/prestige_hint)', 'prestige-hint'),
    @('^(game/scale/(field|grand_tour|tour|service_station)\.gd|verify/focused/brush_edge)', 'brush-edge'),
    @('^(game/scale/(collector_cockpit|ride_collector|grand_tour)\.gd|ui/(hud|ui_theme)\.gd|verify/focused/(cab_clearance|ride_game))', 'cab-clearance'),
    @('^(game/scale/(collector_audio|grand_tour|ride_collector)\.gd|assets/audio/collector/|scripts/audio/collector\.py|verify/focused/collector_audio)', 'collector-audio'),
    @('^(game/scale/(collector_exterior|ride_collector|grand_tour)\.gd|verify/focused/collector_exterior)', 'collector-exterior'),
    @('^(game/scale/(ride_collector|grand_tour|tour|field|service_station)\.gd|verify/focused/roller_contact)', 'roller-contact'),
    @('^(game/scale/(ride_collector|collector_cockpit|grand_tour|tour|field|service_station)\.gd|verify/focused/ride_)', 'ride-collector', 'ride-game'),
    @('^(game/scale/(claim_ticket|tour|grand_tour|port_dispatch|incident_gallery)\.gd|verify/focused/claim_ticket)', 'claim-ticket'),
    @('^(game/scale/(grand_tour|tour|service_beacon|service_guide|.*_passage)\.gd|game/discoveries|ui/collectible_reveal|verify/focused/service_routes)', 'service-routes'),
    @('^(game/scale/(grand_tour|boost_art|tour)|game/sounds|assets/audio/void/piston_strike|verify/focused/(piston_strike|late_drive|harvest_drive|first_routes))', 'piston-strike'),
    @('^(game/scale/|verify/focused/(vortex_route|arena_route|ocean_route|winter_route|first_prestige|first_routes))', 'vortex-route'),
    @('^(game/scale/|verify/focused/(harvest_route|vortex_route|arena_route|ocean_route|winter_route|first_prestige|first_routes))', 'harvest-route'),
    @('^(game/scale/(tour_gate|grand_tour|forge|field)|ui/hud|verify/focused/(tidal_exit|bay_checks))', 'tidal-exit'),
    @('^(game/scale/|verify/focused/bay_checks)', 'bay-checks'),
    @('^(game/scale/(tour|tour_shop|grand_tour|pulse_iris|forge)\.gd|verify/focused/(temper|bay_checks))', 'temper'),
    @('^game/look_motion\.gd$', 'tour-entry', 'campaign-runtime'),
    @('^(game/scale/(tour|tour_shop|grand_tour|boost_art|tidal_passage|service_passage)\.gd|verify/focused/(riptide|workshop_repeat))', 'riptide'),
    @('^(game/scale/(seal_arc|forge_show|grand_tour)|verify/focused/seal_aim)', 'seal-aim'),
    @('^(game/scale/|verify/focused/(ember_route|harvest_route|vortex_route|arena_route|ocean_route|winter_route|first_prestige|first_routes))', 'ember-route'),
    @('^(game/scale/(garden_pass|port_dispatch|grand_tour|tour|field|rooms|service_station|tour_shop)\.gd|verify/focused/(ocean_route|winter_route|first_prestige|first_routes))', 'ocean-route'),
    @('^(game/scale/(garden_pass|port_dispatch|grand_tour|tour|field|rooms|service_station|tour_shop)\.gd|verify/focused/(ocean_power|ocean_route|winter_route|first_prestige|first_routes))', 'ocean-power'),
    @('^(game/scale/(garden_pass|port_dispatch|grand_tour|tour|field|rooms|service_station|tour_shop)\.gd|verify/focused/(arena_route|ocean_route|winter_route|first_prestige|first_routes))', 'arena-route'),
    @('^(game/scale/(port_dispatch|grand_tour|tour|field|rooms|service_station)\.gd|assets/props/port-dispatch|scripts/blender/port_dispatch|verify/focused/port_dispatch)', 'port-dispatch'),
    @('^(game/scale/(garden_pass|grand_tour|tour|field|rooms|service_station|tour_shop)\.gd|verify/focused/(winter_route|first_prestige|first_routes))', 'winter-route'),
    @('^(game/scale/(garden_pass|grand_tour|tour|field|rooms|service_station)\.gd|assets/props/garden-pass|scripts/blender/garden_pass|verify/focused/garden_pass)', 'garden-pass'),
    @('^(game/scale/(grand_tour|view|field)\.gd|verify/focused/(loaded_burst|gallery_burst|first_routes))', 'loaded-burst'),
    @('^(game/scale/(grand_tour|view|field|incident_gallery)\.gd|verify/focused/(gallery_burst|first_routes))', 'gallery-burst'),
    @('^(game/scale/(grand_tour|incident_gallery|tour|field)\.gd|verify/focused/gallery_save)', 'gallery-save'),
    @('^(game/scale/(grand_tour|field|rooms|incident_gallery|service_station)\.gd|assets/scale/sunrise|scripts/blender/(sunrise_gallery|contract_halls)|verify/focused/tour_gallery)', 'tour-gallery'),
    @('^(assets/scale/|verify/contract_halls|scripts/blender/contract_halls)', 'halls'),
    @('^(game/venue|assets/(architecture|props|floors)/|assets/art/guest-101|scripts/blender/room101_frame|verify/architecture)', 'architecture', 'furniture', 'tour-entry'),
    @('^(drift_pilot\.tscn|game/buried/drift(_view|_pilot)?\.gd|verify/focused/drift\.gd)$', 'drift'),
    @('^game/buried/dense_pilot(_view)?\.gd$', 'dense-pilot', 'drift'),
    @('^game/buried/(packed_pile(_view)?\.gd|packed_paper\.gdshader)$', 'packed-paper', 'packed-campaign', 'dense-pilot', 'drift'),
    @('^game/(paper_field|ledger)\.gd$', 'piles', 'fan', 'core', 'foley', 'campaign-bank', 'campaign-runtime'),
    @('^game/(paper_view\.gd|confetti\.gdshader)$', 'fan', 'campaign-runtime'),
    @('^game/buried/bank_prototype\.(gd|tscn)$|^game/buried/layer_field\.gd$', 'buried-bank'),
    @('^game/buried/campaign_bank\.gd$', 'campaign-bank', 'campaign-runtime'),
    @('^game/buried/(bank_view|volume_field)\.gd$', 'buried-bank', 'campaign-bank', 'campaign-runtime'),
    @('^game/venue\.gd$', 'fan', 'foley', 'campaign-runtime'),
    @('^game/tool_animation\.gd$|^assets/props/(lobby-vac[^/]*|vacuum-grip[^/]*)$', 'vacuum-suction', 'foley'),
    @('^assets/(props|art|architecture|floors)/', 'fan'),
    @('^game/main\.gd$', 'fan', 'music', 'foley', 'narrator', 'campaign-runtime'),
    @('^game/room_music\.gd$|^assets/audio/room_music/', 'music'),
    @('^(game/scale/(forge|forge_show|grand_tour|field)\.gd|assets/audio/forge/|scripts/audio/forge|verify/focused/forge)', 'forge', 'forge-walk', 'workshop-route'),
    @('^(game/scale/(view|field|grand_tour|tour)\.gd|verify/focused/(express_profile|pulse_profile))', 'express-profile'),
    @('^(game/scale/(view|field|grand_tour)\.gd|verify/focused/pulse_profile)', 'pulse-profile'),
    @('^game/sounds\.gd$|^assets/audio/foley/', 'foley', 'fan', 'music', 'voice', 'workshop-repeat'),
    @('^game/cleaner_voice\.gd$|^assets/audio/night_shift/|^default_bus_layout\.tres$', 'voice', 'narrator', 'music', 'foley'),
    @('^game/narrator_voice\.gd$|^assets/audio/narrator/', 'narrator', 'music', 'voice'),
    @('^ui/interface\.gd$', 'ui', 'foley'),
    @('^ui/', 'ui'),
    @('^verify/checks\.gd$', 'core'),
    @('^verify/voice_checks\.gd$', 'voice'),
    @('^(verify/focused/dance_settling|game/(paper_field|paper_view))\.gd$', 'dance-settling'),
    @('^verify/focused/piles\.gd$', 'piles'),
    @('^verify/focused/(fan|fan_demo|watch)\.(gd|tscn)$', 'fan'),
    @('^verify/focused/buried_bank\.(gd|gd\.uid)$', 'buried-bank'),
    @('^verify/focused/campaign_bank\.(gd|gd\.uid)$', 'campaign-bank'),
    @('^verify/focused/campaign_runtime\.(gd|gd\.uid)$', 'campaign-runtime'),
    @('^verify/focused/packed_campaign\.(gd|gd\.uid)$', 'packed-campaign'),
    @('^verify/focused/packed_paper_scale\.(gd|gd\.uid)$', 'packed-paper'),
    @('^verify/focused/dense_pilot\.(gd|gd\.uid)$', 'dense-pilot'),
    @('^verify/focused/vacuum_suction\.(gd|gd\.uid)$', 'vacuum-suction'),
    @('^verify/focused/music\.gd$', 'music'),
    @('^verify/focused/narrator\.gd$', 'narrator'),
    @('^verify/focused/foley\.gd$', 'foley'),
    @('^verify/focused/fixture\.gd$', 'piles', 'fan', 'music', 'foley', 'campaign-runtime', 'beta-migration', 'beta-journey', 'boss-replay', 'boss-melee', 'beta-ui',
        'pace-loadouts', 'works-reentry', 'works-reserve', 'finale-saves', 'one-instruction-rules', 'economy', 'connected-route', 'connected-route-collection', 'deliveries-live', 'neon-encore'),
    @('^export_presets\.cfg$', 'foley'),
    @('^(main\.tscn|project\.godot|scripts/verify-focused\.ps1|scripts/common\.ps1)$', 'all')
)

function Write-Status([string] $Text, [string] $Color = 'Gray') {
    Write-Host ('[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $Text) -ForegroundColor $Color
}

function Format-Args([string[]] $Items) {
    ($Items | ForEach-Object {
        if ($_ -match '[\s"]') { '"' + ($_ -replace '(\\*)"', '$1$1\"' -replace '(\\+)$', '$1$1') + '"' } else { $_ }
    }) -join ' '
}

function Expand-Cases([string[]] $Names) {
    $result = New-Object System.Collections.Generic.List[string]
    foreach ($raw in $Names) {
        foreach ($name in ($raw -split ',')) {
            $name = $name.Trim().ToLowerInvariant()
            if (-not $name) { continue }
            $expanded = if ($Aliases.ContainsKey($name)) { $Aliases[$name] } else { @($name) }
            foreach ($item in $expanded) {
                if (-not $Cases.Contains($item)) {
                    throw "Unknown case '$item'. Known: $(@($Cases.Keys) -join ', '); aliases: $(@($Aliases.Keys) -join ', ')"
                }
                if (-not $result.Contains($item)) { $result.Add($item) }
            }
        }
    }
    , $result.ToArray()
}

# A file can affect several features. The old first match hid, for example,
# the two profiling doubles behind game/scale/*'s general motion check.
function Get-FocusedPathCases([string] $Path) {
    $normalized = $Path -replace '\\', '/'
    $hits = New-Object System.Collections.Generic.List[string]
    foreach ($rule in $ChangeMap) {
        if ($normalized -match $rule[0]) {
            for ($index = 1; $index -lt $rule.Count; $index++) {
                if (-not $hits.Contains($rule[$index])) { $hits.Add($rule[$index]) }
            }
        }
    }
    # Only an unmapped game file needs the catch-all. A specific rule
    # should not also trigger a full game run.
    if (-not $hits.Count -and $normalized -match '^game/') { $hits.Add('all') }
    Expand-Cases $hits.ToArray()
}

function Get-ChangedCases {
    $files = New-Object System.Collections.Generic.List[string]
    # Without -Base, compare with the first default branch name that exists.
    $candidates = if ($Base) { @($Base) } else { @('main', 'master', 'origin/main', 'origin/master') }
    $mergeBase = $null
    foreach ($candidate in $candidates) {
        try { $mergeBase = git -C $ProjectRoot merge-base HEAD $candidate 2>$null } catch { $mergeBase = $null }
        if ($mergeBase) { Write-Status "Comparing with $candidate ($($mergeBase.Substring(0, 10)))"; break }
    }
    if (-not $mergeBase) { throw "No merge base with $($candidates -join ' / '). Pass -Base <branch or commit>." }
    git -C $ProjectRoot diff --name-only "$mergeBase" HEAD | ForEach-Object { $files.Add($_) }
    git -C $ProjectRoot diff --name-only HEAD | ForEach-Object { $files.Add($_) }
    git -C $ProjectRoot ls-files --others --exclude-standard | ForEach-Object { $files.Add($_) }
    $selected = New-Object System.Collections.Generic.List[string]
    foreach ($file in ($files | Sort-Object -Unique)) {
        $path = $file -replace '\\', '/'
        $hits = Get-FocusedPathCases $path
        if ($hits.Count -eq 0) { continue }
        Write-Status ("  {0} -> {1}" -f $path, ($hits -join ', '))
        foreach ($name in $hits) { if (-not $selected.Contains($name)) { $selected.Add($name) } }
    }
    , $selected.ToArray()
}

function Stop-Tree($Process) {
    if ($null -eq $Process -or $Process.HasExited) { return }
    # The console executable launches the engine as a child process, so end the whole tree.
    try { & taskkill.exe /PID $Process.Id /T /F 2>&1 | Out-Null } catch { }
    if (-not $Process.HasExited) { try { $Process.Kill() } catch { } }
}

function Get-FocusedArguments([string] $Name, [hashtable] $Spec, [string] $Dir, [string] $OutDir) {
    $items = @('--headless', '--audio-driver', 'Dummy', '--path', $ProjectRoot, '--log-file', (Join-Path $Dir 'godot.log'))
    if ($Name -in @('connected-route','connected-route-collection','connected-gallery','connected-tour','boss-replay',
            'economy-sp','economy-cash','deliveries','neon-encore',
            'pace-loadouts','works-reentry','works-reserve','finale-saves','one-instruction-rules')) {
        $items += @('--fixed-fps', '60')
    }
    if ($env:CONFETTI_TEST_VERBOSE -eq '1') { $items += '--verbose' }
    $items += @('--script', $Spec.Script, '--')
    if (-not $Spec.NoSave) { $items += "--save-dir=$((Join-Path $Dir 'save') -replace '\\', '/')" }
    if ($Spec.Out) { $items += "--out=$($OutDir -replace '\\', '/')" }
    if ($Spec.Extra) { $items += $Spec.Extra }
    , $items
}

function Start-Godot([string[]] $ArgsList, [string] $ProfileDir, [switch] $Graphical) {
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $editor
    $info.WorkingDirectory = $ProjectRoot
    $info.Arguments = Format-Args $ArgsList
    $info.UseShellExecute = $false
    $info.EnvironmentVariables['APPDATA'] = (New-Item -ItemType Directory -Path (Join-Path $ProfileDir 'appdata')).FullName
    $info.EnvironmentVariables['LOCALAPPDATA'] = (New-Item -ItemType Directory -Path (Join-Path $ProfileDir 'local')).FullName
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $process = [System.Diagnostics.Process]::Start($info)
    @{ Process = $process; Out = $process.StandardOutput.ReadToEndAsync(); Err = $process.StandardError.ReadToEndAsync() }
}

function Get-FocusedLog($Job, [string] $Dir) {
    $body = $Job.Out.Result + [Environment]::NewLine + $Job.Err.Result
    $engineLog = Join-Path $Dir 'godot.log'
    if (Test-Path -LiteralPath $engineLog) { $body += [Environment]::NewLine + (Get-Content -LiteralPath $engineLog -Raw) }
    $body -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
}

function Get-FocusedWarnings([string] $Body) {
    $Body -split '\r?\n' | Where-Object { $_ -match '^\s*WARNING:.*\bObjectDB\b' } |
        ForEach-Object { $_.Trim() } | Select-Object -Unique
}

function Test-CaseLog([string] $Name, [hashtable] $Spec, [string] $Body, [int] $ExitCode, [string] $OutDir) {
    if ($ExitCode -ne 0) { return "exit code $ExitCode" }
    if ($Body -match '(?m)^\s*((?:USER )?(?:SCRIPT |RUNTIME |RESOURCE |PARSE |SHADER |FATAL )?ERROR\b|FAIL(?:ED)?\b|handle_crash\b|FOCUSED .+ FAIL\b|\d+ resources? still in use at exit\b|(?:Cannot|Can''t|Could not|Unable to) (?:open|load|find) (?:resource|file|script)\b).*') {
        return "runtime error: $($Matches[0].Trim())"
    }
    if ($Spec.Checks -or $Name -in $Aliases.economy -or $Name -in @('connected-route', 'connected-route-collection')) {
        $summaries = @($Body -split '\r?\n' | Where-Object { $_ -match '^FOCUSED ' } | Select-Object -Unique)
        $detail = if ($Spec.Checks) { "$($Spec.Checks) checks, 0 failures" }
                  elseif ($Name -in $Aliases.economy) { '[1-9]\d* checks, 0 failures' }
                  else { 'New Game, .+' }
        if ($summaries.Count -ne 1 -or $summaries[0] -cnotmatch ('^' + [regex]::Escape($Spec.Marker) + ': ' + $detail + '$')) {
            return "missing or conflicting summary for $Name"
        }
    } elseif ($Spec.Marker -like 'FOCUSED * PASS' -and $Name -notin @('connected-tour', 'connected-gallery', 'vacuum-suction', 'storage-choice')) {
        $pattern = '(?m)^' + [regex]::Escape($Spec.Marker) + ': [1-9]\d* checks, 0 failures\s*$'
        if ($Body -notmatch $pattern) { return "missing passing summary for $Name" }
    }
    if ($Name -eq 'boost-art' -and $Body -notmatch '(?m)^Boost art: [1-9]\d* checks, 0 failures\s*$') { return 'missing boost art summary' }
    if ($Name -eq 'storage-choice' -and $Body -notmatch '(?m)^FOCUSED storage-choice PASS checks=[1-9]\d* failures=0\s*$') { return 'missing storage summary' }
    if (-not $Body.Contains($Spec.Marker)) { return "missing pass line '$($Spec.Marker)'" }
    if ($Spec.Result) {
        $result = Get-ChildItem -LiteralPath $OutDir -Filter $Spec.Result -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $result) { return "missing $($Spec.Result)" }
        if ((Get-Content -LiteralPath $result.FullName -Raw | ConvertFrom-Json).status -ne 'pass') { return "$($result.Name) is not a pass" }
    }
    $null
}

function Test-EconomyCapture([string] $Name, [string] $Dir) {
    $label = $Name.Replace('-', '_')
    $file = Join-Path $Dir "save/$label.json"
    try {
        $message = & python -B "$PSScriptRoot/economy_capture.py" $label $file 2>&1
        if ($LASTEXITCODE -ne 0) { return "Invalid $label.json ($message)" }
    } catch {
        return "Could not validate $label.json ($_)"
    }
}

if ($List) {
    foreach ($name in $Cases.Keys) { Write-Host ('{0,-6} {1}' -f $name, $Cases[$name].About) }
    foreach ($alias in $Aliases.Keys) { Write-Host ('{0,-6} = {1}' -f $alias, ($Aliases[$alias] -join ', ')) }
    Write-Host '-Watch  visible stage-fan smoke scene (silent; add -WatchAudio to hear it)'
    return
}

$selected = @()
if ($Case) { $selected += Expand-Cases $Case }
if ($Changed) {
    Write-Status 'Selecting cases from committed branch changes and uncommitted work:'
    foreach ($name in (Get-ChangedCases)) { if ($selected -notcontains $name) { $selected += $name } }
    if ($selected.Count -eq 0 -and -not $Watch) {
        Write-Status 'No changed file maps to a focused case. Nothing to run.' 'Green'
        exit 0
    }
}
if (-not $Case -and -not $Changed -and -not $Watch) { $selected = Expand-Cases @('all') }
if ($Jobs -le 0) { $Jobs = 1 }
# Keep the single-worker playtest mode usable as the full suite grows.
# Individual case timeouts and an explicitly requested budget never change.
if ($Jobs -eq 1 -and $selected.Count -gt 100 -and -not $PSBoundParameters.ContainsKey('TotalTimeoutSeconds')) {
    $TotalTimeoutSeconds = 1500
}

$editor = Get-GameTool $Godot
$run = New-Evidence 'focused'
Write-Status "Focused run: $(if ($selected) { $selected -join ', ' } else { '(none)' })$(if ($Watch) { ' + watch' })"
Write-Status "Evidence: $run"
$deadline = (Get-Date).AddSeconds($TotalTimeoutSeconds)
$results = New-Object System.Collections.Generic.List[object]
$running = @{}
$overrideFile = Join-Path $ProjectRoot 'override.cfg'
$ownOverride = $false
$watchJob = $null

try {
    if (-not $SkipImport -and ($selected.Count -gt 0 -or $Watch)) {
        Write-Status 'import: refreshing the project import (headless)'
        $import = Start-Godot @('--headless', '--audio-driver', 'Dummy', '--path', $ProjectRoot, '--log-file', (Join-Path $run 'godot.log'), '--editor', '--import', '--quit') $run
        if (-not $import.Process.WaitForExit(180000)) { Stop-Tree $import.Process; throw 'Import timed out after 180 s.' }
        $import.Process.WaitForExit()
        $body = Get-FocusedLog $import $run
        Set-Content -LiteralPath (Join-Path $run 'import.log') -Value $body -Encoding utf8
        $reason = Test-CaseLog 'import' @{ Marker = 'Godot Engine' } $body $import.Process.ExitCode $run
        if ($reason) { throw "Import failed ($reason). Log: $(Join-Path $run 'import.log')" }
    }

    $queue = New-Object System.Collections.Generic.Queue[string]
    foreach ($name in $selected) { $queue.Enqueue($name) }
    $lastBeat = Get-Date
    while ($queue.Count -gt 0 -or $running.Count -gt 0) {
        while ($queue.Count -gt 0 -and $running.Count -lt $Jobs) {
            $name = $queue.Dequeue()
            $spec = $Cases[$name]
            $dir = (New-Item -ItemType Directory -Path (Join-Path $run $name) -Force).FullName
            $out = (New-Item -ItemType Directory -Path (Join-Path $dir 'out') -Force).FullName
            $argsList = Get-FocusedArguments $name $spec $dir $out
            $job = Start-Godot $argsList $dir
            $job.Name = $name; $job.Dir = $dir; $job.OutDir = $out; $job.Started = Get-Date
            $job.Limit = if ($TimeoutSeconds -gt 0) { $TimeoutSeconds } else { $spec.Timeout }
            $running[$name] = $job
            Write-Status "start  $name ($($spec.About))" 'Cyan'
        }
        Start-Sleep -Milliseconds 150
        foreach ($name in @($running.Keys)) {
            $job = $running[$name]
            $elapsed = ((Get-Date) - $job.Started).TotalSeconds
            $status = $null; $reason = $null
            if ($job.Process.HasExited) {
                $job.Process.WaitForExit()
                $body = Get-FocusedLog $job $job.Dir
                Set-Content -LiteralPath (Join-Path $job.Dir "$name.log") -Value $body -Encoding utf8
                $reason = Test-CaseLog $name $Cases[$name] $body $job.Process.ExitCode $job.OutDir
                if (-not $reason -and $name -in $Aliases.economy) { $reason = Test-EconomyCapture $name $job.Dir }
                $status = if ($reason) { 'fail' } else { 'pass' }
            } elseif ($elapsed -gt $job.Limit -or (Get-Date) -gt $deadline) {
                Stop-Tree $job.Process
                $status = 'timeout'
                $reason = if ((Get-Date) -gt $deadline) { "overall deadline of $TotalTimeoutSeconds s" } else { "case limit of $($job.Limit) s" }
                $body = ''
                if ($job.Process.WaitForExit(5000)) { $body = Get-FocusedLog $job $job.Dir }
                Set-Content -LiteralPath (Join-Path $job.Dir "$name.log") -Value ("$body`nTIMEOUT: $reason") -Encoding utf8
            }
            if ($status) {
                $running.Remove($name)
                $log = Join-Path $job.Dir "$name.log"
                $checks = 0
                if ($job.Out.IsCompleted) { $checks = @($job.Out.Result -split '\r?\n' | Where-Object { $_ -match '^PASS: ' }).Count }
                $warnings = @(Get-FocusedWarnings $body)
                foreach ($warning in $warnings) { Write-Status "$name $warning Review $log" 'Yellow' }
                $results.Add([pscustomobject]@{ case = $name; status = $status; seconds = [math]::Round($elapsed, 1)
                    passed_checks = $checks; reason = $reason; log = $log; warnings = $warnings })
                if ($status -eq 'pass') {
                    $detail = if ($checks -gt 0) { "$checks checks" } else { 'pass line found' }
                    Write-Status ("pass   {0} in {1:N1} s ({2})" -f $name, $elapsed, $detail) 'Green'
                } else {
                    Write-Status ("{0,-6} {1} after {2:N1} s: {3}" -f $status.ToUpperInvariant(), $name, $elapsed, $reason) 'Red'
                    Select-String -LiteralPath $log -Pattern '^(FAIL|SCRIPT ERROR|ERROR|TIMEOUT)' -ErrorAction SilentlyContinue |
                        Select-Object -First 8 | ForEach-Object { Write-Status "         $($_.Line)" 'Red' }
                    Write-Status "         log: $log" 'Red'
                }
            }
        }
        if ($running.Count -gt 0 -and ((Get-Date) - $lastBeat).TotalSeconds -ge 15) {
            $lastBeat = Get-Date
            $names = @($running.Values | ForEach-Object { '{0} {1:N0}s' -f $_.Name, ((Get-Date) - $_.Started).TotalSeconds })
            Write-Status "running: $($names -join ', '); queued: $($queue.Count)"
        }
        if ((Get-Date) -gt $deadline -and $queue.Count -gt 0) {
            while ($queue.Count -gt 0) {
                $name = $queue.Dequeue()
                $results.Add([pscustomobject]@{ case = $name; status = 'skipped'; seconds = 0; passed_checks = 0; reason = 'overall deadline'; log = $null })
                Write-Status "SKIP   $name (overall deadline reached)" 'Red'
            }
        }
    }

    if ($Watch) {
        $dir = (New-Item -ItemType Directory -Path (Join-Path $run 'watch') -Force).FullName
        if (-not [Environment]::UserInteractive) { throw 'The watch scene needs an interactive Windows desktop session.' }
        # Start the window without taking focus. Godot reads override.cfg once at startup;
        # the file exists only until the window is up and is never left behind.
        if (Test-Path -LiteralPath $overrideFile) {
            Write-Status 'override.cfg already exists; leaving it alone, so the window may take focus.' 'Yellow'
        } else {
            Set-Content -LiteralPath $overrideFile -Value "[display]`n`nwindow/size/no_focus=true`n" -Encoding ascii
            $ownOverride = $true
        }
        $argsList = @('--path', $ProjectRoot, '--resolution', '960x540', '--log-file', (Join-Path $dir 'godot.log'))
        if (-not $WatchAudio) { $argsList += @('--audio-driver', 'Dummy') }
        $argsList += @('res://verify/focused/watch.tscn', '--',
            "--save-dir=$((Join-Path $dir 'save') -replace '\\', '/')", "--out=$($dir -replace '\\', '/')")
        Write-Status ("watch  opening the stage-fan scene ({0}); it closes itself in about 30-40 s" -f $(if ($WatchAudio) { 'with sound' } else { 'silent' })) 'Cyan'
        $watchJob = Start-Godot $argsList $dir
        $started = Get-Date
        $windowUp = $false
        while (-not $watchJob.Process.HasExited -and ((Get-Date) - $started).TotalSeconds -lt 150) {
            Start-Sleep -Milliseconds 250
            if ($ownOverride -and -not $windowUp) {
                $ids = @($watchJob.Process.Id) + @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$($watchJob.Process.Id)" | ForEach-Object ProcessId)
                $windowUp = @($ids | ForEach-Object { Get-Process -Id $_ -ErrorAction SilentlyContinue } | Where-Object { $_.MainWindowHandle -ne 0 }).Count -gt 0
                if ($windowUp -or ((Get-Date) - $started).TotalSeconds -gt 20) {
                    Remove-Item -LiteralPath $overrideFile -Force -ErrorAction SilentlyContinue
                    $ownOverride = $false
                }
            }
        }
        $elapsed = ((Get-Date) - $started).TotalSeconds
        $reason = $null
        if (-not $watchJob.Process.HasExited) { Stop-Tree $watchJob.Process; $reason = 'did not close within 150 s' }
        $watchJob.Process.WaitForExit(5000) | Out-Null
        $log = Join-Path $dir 'watch.log'
        $body = Get-FocusedLog $watchJob $dir
        Set-Content -LiteralPath $log -Value $body -Encoding utf8
        $resultFile = Join-Path $dir 'watch-result.json'
        if ($reason) { }
        elseif (-not (Test-Path -LiteralPath $resultFile)) { $reason = 'closed before finishing (no watch-result.json)' }
        elseif ((Get-Content -LiteralPath $resultFile -Raw | ConvertFrom-Json).status -ne 'pass') { $reason = 'watch-result.json is not a pass' }
        else { $reason = Test-CaseLog 'watch' @{ Marker = 'Godot Engine' } $body $watchJob.Process.ExitCode $dir }
        $stills = @(Get-ChildItem -LiteralPath $dir -Filter 'watch-*.png' -ErrorAction SilentlyContinue | ForEach-Object FullName)
        $results.Add([pscustomobject]@{ case = 'watch'; status = $(if ($reason) { 'fail' } else { 'pass' }); seconds = [math]::Round($elapsed, 1)
            passed_checks = @($watchJob.Out.Result -split '\r?\n' | Where-Object { $_ -match '^PASS: ' }).Count; reason = $reason; log = $log; stills = $stills })
        if ($reason) { Write-Status "FAIL   watch: $reason. Log: $log" 'Red' } else { Write-Status ("pass   watch in {0:N1} s; stills: {1}" -f $elapsed, $stills.Count) 'Green' }
        foreach ($still in $stills) { Write-Status "         $still" }
    }
} finally {
    foreach ($job in $running.Values) { Stop-Tree $job.Process }
    if ($watchJob) { Stop-Tree $watchJob.Process }
    if ($ownOverride) { Remove-Item -LiteralPath $overrideFile -Force -ErrorAction SilentlyContinue }
}

$failed = @($results | Where-Object { $_.status -ne 'pass' })
$summary = [ordered]@{
    revision = (git -C $ProjectRoot rev-parse HEAD)
    working_tree_dirty = [bool](git -C $ProjectRoot status --porcelain --untracked-files=normal)
    jobs = $Jobs
    status = $(if ($failed.Count -eq 0 -and $results.Count -gt 0) { 'pass' } else { 'fail' })
    cases = $results
}
$summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $run 'summary.json') -Encoding utf8
$color = if ($summary.status -eq 'pass') { 'Green' } else { 'Red' }
Write-Status ("{0}: {1} passed, {2} not passed. Summary: {3}" -f $summary.status.ToUpperInvariant(),
    ($results.Count - $failed.Count), $failed.Count, (Join-Path $run 'summary.json')) $color
if ($summary.status -ne 'pass') { exit 1 }
exit 0
