<#
.SYNOPSIS
    One-command hard regression gate runner for Confetti Afterparty (Collection 06/07).
    Runs all critical gameplay, progression, commentary, menu, audio-integrity, boss,
    valley, host, music, and venue-activity focused suites in isolated temp save dirs.
    Exits 0 only if EVERY suite passes with 0 failures.
#>
param(
    [string]$Godot = "$env:LOCALAPPDATA\ConfettiBuildTools\Godot_v4.6.3-stable_win64_console.exe",
    [string]$Project = (Resolve-Path "$PSScriptRoot\..").Path,
    [switch]$SkipImport,
    # Suites are independent: each has its own process and save directory.
    [ValidateRange(1, 16)][int]$Jobs = 3
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $Godot)) {
    Write-Error "Godot console executable not found at: $Godot"
    exit 2
}

if (-not $SkipImport) {
    Write-Host "=== [0/2] Godot Headless Import Check ===" -ForegroundColor Cyan
    $impOut = & $Godot --headless --audio-driver Dummy --path $Project --editor --import --quit 2>&1
    $impExit = $LASTEXITCODE
    $impErrs = @($impOut | Select-String -Pattern "ERROR:|SCRIPT ERROR:|Parse Error|Failed to load")
    Write-Host ("IMPORT_EXIT={0} ERROR_LINES={1}" -f $impExit, $impErrs.Count)
    if ($impExit -ne 0 -or $impErrs.Count -gt 0) {
        $impErrs | Select-Object -First 25 | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
        exit 1
    }
}

Write-Host "=== [1/2] Running Hard Regression Gate Battery (23 Suites) ===" -ForegroundColor Cyan

$suites = @(
    # The slowest suite starts first, so nothing waits on it at the end.
    @{ file = "route_aurora_and_activities.gd"; extra = @() },
    @{ file = "deliveries_live.gd"; extra = @() },
    @{ file = "deliveries.gd"; extra = @() },
    @{ file = "progression_commentary_and_menus.gd"; extra = @("--collection-06") },
    @{ file = "narrator.gd"; extra = @() },
    @{ file = "shift_subtitles.gd"; extra = @() },
    @{ file = "campaign_menus.gd"; extra = @() },
    @{ file = "campaign_title.gd"; extra = @() },
    @{ file = "ui_fit.gd"; extra = @() },
    @{ file = "campaign_shop.gd"; extra = @() },
    @{ file = "bag_ladder.gd"; extra = @() },
    @{ file = "journey.gd"; extra = @() },
    @{ file = "collection_activities.gd"; extra = @() },
    @{ file = "factory_host.gd"; extra = @() },
    @{ file = "factory_valley.gd"; extra = @() },
    @{ file = "factory_boss.gd"; extra = @() },
    @{ file = "boss_melee.gd"; extra = @() },
    @{ file = "curtain_call.gd"; extra = @() },
    @{ file = "music.gd"; extra = @() },
    @{ file = "works_ocean.gd"; extra = @() },
    @{ file = "works_neon.gd"; extra = @() },
    @{ file = "works_foundry.gd"; extra = @() },
    @{ file = "works_tidal.gd"; extra = @() },
    @{ file = "works_express.gd"; extra = @() },
    @{ file = "item_wall.gd"; extra = @() },
    @{ file = "wave7_boosts_keys_voices.gd"; extra = @() },
    @{ file = "wave11_swappable_skills_annihilator.gd"; extra = @() }
)

$baseTmp = Join-Path $env:TEMP ("ca_gates_" + [guid]::NewGuid().ToString("N").Substring(0, 8))
$totalChecks = 0
$failedSuites = @()

try {
    $results = $suites | ForEach-Object -ThrottleLimit $Jobs -Parallel {
        $name = $_.file
        $sd = Join-Path $using:baseTmp ($name -replace "\.gd$", "")
        $userArgs = @($_.extra) + "--save-dir=$sd"
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $out = & $using:Godot --headless --audio-driver Dummy --path $using:Project --script "res://verify/focused/$name" -- @userArgs 2>&1
        $code = $LASTEXITCODE
        [pscustomobject]@{ Name = $name; Out = $out; Code = $code; Seconds = $clock.Elapsed.TotalSeconds }
    }
    if (@($results).Count -ne $suites.Count) { throw "Only $(@($results).Count) of $($suites.Count) suites reported." }

    foreach ($s in $suites) {
        $name = $s.file
        $r = $results | Where-Object Name -eq $name
        $out = $r.Out
        $code = $r.Code
        $passLine = ($out | Select-String -Pattern "FOCUSED .+ PASS: (\d+) checks, 0 failures" | Select-Object -Last 1)
        # A failed GDScript call can return early while the fixture still
        # prints a passing summary for the remaining checks and exits zero.
        $runtimeErrors = @($out | Select-String -Pattern '^\s*(SCRIPT ERROR:|ERROR:|Parse Error:|Failed to load)')
        if ($code -eq 0 -and $passLine -and $runtimeErrors.Count -eq 0) {
            if ($passLine.Line -match "(\d+) checks") {
                $totalChecks += [int]$Matches[1]
            }
            Write-Host ("  [PASS] {0,-44} {1,5:n1}s  {2}" -f $name, $r.Seconds, $passLine.Line.Trim()) -ForegroundColor Green
        } else {
            $failedSuites += $name
            Write-Host ("  [FAIL] {0,-44} EXIT={1} ERROR_LINES={2}" -f $name, $code, $runtimeErrors.Count) -ForegroundColor Red
            $out | Select-String -Pattern "FAIL|ERROR:|SCRIPT ERROR:|Parse Error" | Select-Object -Last 8 | ForEach-Object {
                Write-Host "         $_" -ForegroundColor Yellow
            }
        }
    }
} finally {
    Remove-Item -Recurse -Force $baseTmp -ErrorAction SilentlyContinue
}

Write-Host "=== [2/2] Gate Summary ===" -ForegroundColor Cyan
if ($failedSuites.Count -eq 0) {
    Write-Host ("ALL {0}/{0} GATES PASSED ({1} total assertions, 0 failures)." -f $suites.Count, $totalChecks) -ForegroundColor Green
    exit 0
} else {
    Write-Host ("FAILED {0}/{1} GATES: {2}" -f $failedSuites.Count, $suites.Count, ($failedSuites -join ", ")) -ForegroundColor Red
    exit 1
}
