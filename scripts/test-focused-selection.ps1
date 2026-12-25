# Exercise the production case catalog and match rules without starting Godot.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/verify-focused.ps1" -List 6>$null

function Assert-FocusedSelection([string] $File, [string[]] $Expected) {
    $found = Get-FocusedPathCases $File
    if ($found.Count -ge $Cases.Count) { throw "Unexpected full run for $File" }
    if ($found.Count -ne @($found | Select-Object -Unique).Count) { throw "Duplicate cases for $File" }
    foreach ($name in $Expected) {
        if ($found -notcontains $name) { throw "$File omitted $name" }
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
Assert-FocusedSelection 'ui/ability_strip.gd' @('boost-visits', 'cast-feedback')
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
foreach ($path in @('project.godot', 'main.tscn', 'game/unclassified.gd', 'scripts/verify-focused.ps1')) {
    if ((Get-FocusedPathCases $path).Count -ne $Cases.Count) { throw "Expected the full suite for $path" }
}
if ((Get-FocusedPathCases 'docs/focused-tests.md').Count) { throw 'Unexpected checks for notes' }
foreach ($rule in $ChangeMap) {
    $null = [regex]::new($rule[0])
    $null = Expand-Cases ($rule | Select-Object -Skip 1)
}
Write-Host "Focused selection passed with $($ChangeMap.Count) rules and $($Cases.Count) checks."
