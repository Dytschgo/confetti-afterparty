[CmdletBinding()]
param(
    [string] $Godot,
    [ValidateRange(0, 64)] [int] $FocusedJobs = 1,
    [switch] $Visual,
    [switch] $RealTime,
    # Opt-in 50k packed-paper trial: headless rehearsal, and with -Visual its exported walkthrough.
    [switch] $PackedTrial,
    # Opt-in recipe 4 benchmark entry in the exact candidate: headless Normal and Low rehearsals and six faults.
    [switch] $ChokepointBenchmark,
    [ValidateRange(1, 100)] [int] $CpuPercent = 15
)

if ($RealTime -and -not $Visual) { throw '-RealTime requires -Visual.' }
if ([Environment]::OSVersion.Platform -eq 'Win32NT' -and $env:CONFETTI_VERIFY_PID -ne "$PID") {
    & "$PSScriptRoot/verify-budget.ps1" $PSCommandPath $CpuPercent $PSBoundParameters
    exit $LASTEXITCODE
}

. "$PSScriptRoot/common.ps1"

$editor = Get-GameTool $Godot
$evidence = New-Evidence 'verify'
$stage = New-Item -ItemType Directory -Path (Join-Path $evidence 'candidate')
$candidate = Join-Path $stage.FullName 'ConfettiAfterparty.exe'
$testedRevision = git -C $ProjectRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw 'Could not determine the source revision.' }
$initialSourceStatus = @(git -C $ProjectRoot status --porcelain --untracked-files=normal)
if ($LASTEXITCODE -ne 0) { throw 'Could not determine the source status.' }
$headless = @('--headless', '--audio-driver', 'Dummy')
$source = $headless + @('--path', $ProjectRoot)
Write-Host "Verification evidence: $evidence"

Write-Host 'Silent source checks (headless, Dummy audio)'
$null = Run-GameProcess -Exe $editor -ArgsList ($source + @('--editor', '--import', '--quit')) -Log (Join-Path $evidence 'source-import.log') -TimeoutSeconds 180
# A direct boot enters the tree during root setup, earlier than test SceneTrees
# that call change_scene_to_file. Exercise that path with a disposable profile.
$null = Run-GameProcess -Exe $editor -ArgsList ($source + @('--quit-after', '12', '--', '--collection-06', "--save-dir=$evidence/source-boot")) -Log (Join-Path $evidence 'source-boot.log') -TimeoutSeconds 45
$null = Run-GameProcess -Exe $editor -ArgsList ($source + @('--script', 'res://verify/prop_assets.gd')) -Log (Join-Path $evidence 'source-props.log') -TimeoutSeconds 45
$null = Run-GameProcess -Exe $editor -ArgsList ($source + @('--script', 'res://verify/checks.gd', '--', "--save-dir=$evidence/negative-save", '--negative')) -Log (Join-Path $evidence 'source-negative.log') -TimeoutSeconds 45 -ExpectedFailure
# The full focused suite includes the positive deterministic, voice and UI checks.
& "$PSScriptRoot/verify-focused.ps1" -Godot $editor -SkipImport -Jobs $FocusedJobs
if ($LASTEXITCODE -ne 0) { throw "Silent focused checks failed ($LASTEXITCODE). See the focused evidence path above." }

# Rehearsal and export share the route. Only the staged full clear gets a new save.
$packedPhases = [ordered]@{
    'packed-fresh' = @{ Save = 'walk-save'; Milestone = 'unload-paid' }
    'packed-reopen' = @{ Save = 'walk-save'; Milestone = 'ending' }
    'packed-ending-reopen' = @{ Save = 'walk-save'; Milestone = 'ending-reopen' }
    'packed-cleared' = @{ Save = 'staged-save'; Milestone = 'staged-full-clear' }
}
function Assert-WalkResult([string] $Walk, [string] $Phase) {
    $path = Join-Path $Walk "$Phase-result.json"
    $result = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    if ($result.status -ne 'pass') { throw "Walkthrough did not pass: $path" }
    $state = $result.snapshot
    $marks = $result.milestones
    if ($Phase -in @('fresh', 'reopen')) {
        if ($state.room_cleared[0] -ne $true -or $state.remaining[0] -ne 0 -or
                ($Phase -eq 'fresh' -and $marks.full_clear -ne $true)) {
            throw "Missing Lobby full clear: $path"
        }
    }
    if (-not $packedPhases.Contains($Phase)) { return }
    $last = $packedPhases[$Phase].Milestone
    if (-not $marks.pacing -or $marks.pacing[-1].milestone -cne $last) {
        throw "Expected final milestone '$last' in $path"
    }
    if ($Phase -in @('packed-reopen', 'packed-ending-reopen') -and
            ($state.ending -ne $true -or $state.lane_left -ne 0 -or
            $state.packed_live -le 0 -or $state.room_cleared[1] -ne $false)) {
        throw "Fan ending must retain packed paper without a dance full clear: $path"
    }
    if ($Phase -eq 'packed-cleared') {
        $kept = $marks.staged.kept_packed_ids
        if ($marks.staged.staged -ne $true -or $kept -le 0 -or $marks.staged_sweep.taken -ne $kept) {
            throw "Staged sweep did not collect the remaining packed IDs: $path"
        }
        # This fixture starts with zero cash and does not unload the final bag.
        if ($state.packed_live -ne 0 -or $state.remaining[0] -ne 0 -or $state.remaining[1] -ne 0 -or
                $state.room_cleared[0] -ne $true -or $state.room_cleared[1] -ne $true -or $state.cash -ne 350) {
            throw "Missing staged full clear or exact `$350 reward: $path"
        }
    }
}
function Get-PlayerSaveState {
    # The default player shift lives in user://shift-v2. Engine logs elsewhere in user:// may change.
    $userData = Join-Path $env:APPDATA 'Godot/app_userdata/Confetti Afterparty/shift-v2'
    if (-not (Test-Path -LiteralPath $userData)) { return 'absent' }
    @(Get-ChildItem -LiteralPath $userData -Recurse -File | Sort-Object FullName | ForEach-Object {
        '{0} {1}' -f $_.FullName, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }) -join "`n"
}
function Assert-PackedSaves([string] $Root) {
    foreach ($source in @('walk-save', 'staged-save')) {
        $sourceDir = Join-Path $Root $source
        $legacy = @(Get-ChildItem -LiteralPath $sourceDir -File -ErrorAction SilentlyContinue)
        $trial = @(Get-ChildItem -LiteralPath (Join-Path $sourceDir 'packed-trial-v1') -Filter 'shift-*.save' -File -ErrorAction SilentlyContinue)
        if ($legacy.Count -ne 0 -or $trial.Count -eq 0) { throw "Packed trial saves are not isolated in $sourceDir" }
    }
}
$playerSaveBefore = if ($PackedTrial) { Get-PlayerSaveState } else { $null }
$packedRehearsal = 'not-run'
if ($PackedTrial) {
    Write-Host 'Packed trial walkthrough rehearsal on source (headless, Dummy audio, no captures)'
    $rehearsal = (New-Item -ItemType Directory -Path (Join-Path $evidence 'packed-rehearsal')).FullName
    $walk = Join-Path $rehearsal 'walk'
    foreach ($phase in $packedPhases.Keys) {
        $phaseSave = Join-Path $rehearsal $packedPhases[$phase].Save
        $argsList = $source + @('--', '--packed-trial', "--walk=$walk", "--save-dir=$phaseSave", "--phase=$phase", '--rehearsal')
        $null = Run-GameProcess -Exe $editor -ArgsList $argsList -Log (Join-Path $rehearsal "$phase.log") -TimeoutSeconds 600
        Assert-WalkResult $walk $phase
    }
    Assert-PackedSaves $rehearsal
    $packedRehearsal = 'pass'
}

Write-Host 'Windows release export and silent packaged main-scene startup (headless, Dummy audio)'
$null = Run-GameProcess -Exe $editor -ArgsList ($source + @('--export-release', 'Windows Desktop', $candidate)) -Log (Join-Path $evidence 'windows-export.log') -TimeoutSeconds 120
if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) { throw "Windows export missing: $candidate" }
$candidateHash = (Get-FileHash -LiteralPath $candidate -Algorithm SHA256).Hash
$packageSave = Join-Path $evidence 'package-save'
$packageLog = Join-Path $evidence 'package-startup.log'
$packageArgs = $headless + @('--verbose', '--log-file', $packageLog, '--quit-after', '12', '--', "--save-dir=$packageSave", '--collection-06')
$null = Run-GameProcess -Exe $candidate -ArgsList $packageArgs -Log (Join-Path $evidence 'package-process.log') -TimeoutSeconds 45 -WorkingDirectory $stage.FullName
$packageBody = Get-Content -LiteralPath $packageLog -Raw
if ($packageBody -match '(?m)^SCRIPT ERROR:|^ERROR:' -or $packageBody -notmatch 'Loading resource: res://\.godot/exported/[^/]+/export-[0-9a-f]+-main\.scn' -or
    -not (Test-Path -LiteralPath $packageSave -PathType Container)) {
    throw "Packaged main-scene startup did not pass. Log: $packageLog"
}

$chokepointPackage = 'not-run'
$chokepointEvidence = $null
if ($ChokepointBenchmark) {
    # Release templates ignore --script; the runner selects the harness through an override.cfg beside a hash-checked copy.
    Write-Host 'Packaged recipe 4 benchmark entry (headless, Dummy audio, Normal and Low rehearsals, six faults)'
    & "$PSScriptRoot/verify-packed-chokepoint-native.ps1" -Package $candidate -PackageSha256 $candidateHash -TimeoutSeconds 60
    $chokepointExit = $LASTEXITCODE
    $chokepointEvidence = Get-ChildItem -LiteralPath (Join-Path $ProjectRoot 'evidence') -Directory -Filter 'packed-chokepoint-package-rehearsal-*' |
        Sort-Object LastWriteTime -Descending | Where-Object {
            $receipt = Join-Path $_.FullName 'summary.json'
            (Test-Path -LiteralPath $receipt) -and (Get-Content -LiteralPath $receipt -Raw | ConvertFrom-Json).package.sha256 -eq $candidateHash
        } | Select-Object -First 1 -ExpandProperty FullName
    if ($chokepointExit -ne 0 -or -not $chokepointEvidence) { throw "Packaged chokepoint benchmark entry failed ($chokepointExit). Candidate retained at $candidate" }
    $chokepointPackage = 'pass'
}

$visualStatus = 'not-run'
if ($Visual -and $PackedTrial) {
    if (-not [Environment]::UserInteractive) { throw '-Visual requires an interactive Windows desktop session.' }
    Write-Host 'Exported Windows packed-trial walkthrough (visible, no focus, mouse passthrough, Dummy audio)'
    $visualDir = (New-Item -ItemType Directory -Path (Join-Path $evidence 'packed-visual')).FullName
    $visualExe = Join-Path $visualDir 'ConfettiAfterparty.exe'
    $visualOverride = Join-Path $visualDir 'override.cfg'
    try {
        Copy-Item -LiteralPath $candidate -Destination $visualExe
        if ((Get-FileHash -LiteralPath $visualExe -Algorithm SHA256).Hash -ne $candidateHash) { throw 'Visual executable hash differs.' }
        Set-Content -LiteralPath $visualOverride -Value "[display]`n`nwindow/size/no_focus=true`nwindow/size/mode=0" -Encoding ascii
        $walk = Join-Path $visualDir 'walk'
        $processes = [ordered]@{}
        foreach ($phase in $packedPhases.Keys) {
            Write-Host "Packed walkthrough phase: $phase"
            $log = Join-Path $visualDir "$phase.log"
            $phaseSave = Join-Path $visualDir $packedPhases[$phase].Save
            $argsList = @('--audio-driver', 'Dummy', '--resolution', '1280x720', '--log-file', $log, '--',
                '--packed-trial', "--walk=$walk", "--save-dir=$phaseSave", "--phase=$phase")
            if ($RealTime) { $argsList += '--real-time' }
            $limit = if ($RealTime) { 1200 } else { 420 }
            $processes[$phase] = Run-GameProcess -Exe $visualExe -ArgsList $argsList -Log $log -TimeoutSeconds $limit -WorkingDirectory $visualDir -Graphical -CheckForeground
            $processes | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $visualDir 'process-samples.json') -Encoding utf8
            Assert-WalkResult $walk $phase
        }
        $images = @('p00-title', 'p01-shop', 'p02-doorway-wide-before', 'p03-doorway-cut-before', 'p03b-cut-mouth-before', 'p04-bank-face') +
            @(0..11 | ForEach-Object { 'p05-intake-{0:d2}' -f $_ }) +
            @('p06-inside-cut', 'p07-cut-wall', 'p08-doorway-wide-after', 'p09-doorway-cut-after', 'p09b-cut-mouth-after', 'p10-unload-paid',
            'p11-reopened', 'p12-relic', 'p13-fan-before', 'p14-fan-moving', 'p15-fan-lane', 'p16-ending', 'p17-lane-clean',
            'p18-ending-reopened', 's01-staged-near-clear', 's02-staged-cleared')
        foreach ($image in $images) {
            $path = Join-Path $walk "$image.png"
            if (-not (Test-Path -LiteralPath $path) -or (Get-Item -LiteralPath $path).Length -lt 5000) { throw "Missing screenshot evidence: $path" }
        }
        Assert-PackedSaves $visualDir
        $visualStatus = 'packed-trial-pass'
    } finally {
        foreach ($temporaryFile in @($visualExe, $visualOverride)) {
            if (Test-Path -LiteralPath $temporaryFile) { Remove-Item -LiteralPath $temporaryFile -Force -ErrorAction Continue }
        }
    }
} elseif ($Visual) {
    if (-not [Environment]::UserInteractive) { throw '-Visual requires an interactive Windows desktop session.' }
    Write-Host 'Full exported Windows walkthrough and performance smoke (visible, Dummy audio)'

    # Godot reads this adjacent override before opening the window. Keep it on a
    # byte-identical copy so the candidate can be launched with standard settings.
    $visualDir = (New-Item -ItemType Directory -Path (Join-Path $evidence 'visual')).FullName
    $visualExe = Join-Path $visualDir 'ConfettiAfterparty.exe'
    $visualOverride = Join-Path $visualDir 'override.cfg'
    try {
        Copy-Item -LiteralPath $candidate -Destination $visualExe
        if ((Get-FileHash -LiteralPath $visualExe -Algorithm SHA256).Hash -ne $candidateHash) { throw 'Visual executable hash differs.' }
        Set-Content -LiteralPath $visualOverride -Value "[display]`n`nwindow/size/no_focus=true`nwindow/size/mode=0" -Encoding ascii

        $save = Join-Path $visualDir 'walk-save'
        $transactions = Join-Path $visualDir 'transaction-save'
        $walk = Join-Path $visualDir 'walk'
        $foreground = [ordered]@{}
        foreach ($phase in @('fresh', 'reopen', 'interrupt', 'finish-unload', 'paid-reopen')) {
            Write-Host "Visual walkthrough phase: $phase"
            $log = Join-Path $visualDir "$phase.log"
            $phaseSave = if ($phase -in @('fresh', 'reopen')) { $save } else { $transactions }
            $argsList = @('--audio-driver', 'Dummy', '--resolution', '1280x720', '--log-file', $log, '--',
                "--walk=$walk", "--save-dir=$phaseSave", "--phase=$phase")
            if ($RealTime) { $argsList += '--real-time' }
            $limit = if ($RealTime) { 900 } else { 220 }
            $process = Run-GameProcess -Exe $visualExe -ArgsList $argsList -Log $log -TimeoutSeconds $limit -WorkingDirectory $visualDir -Graphical -CheckForeground
            $foreground[$phase] = $process.foreground_samples
            $foreground | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $visualDir 'foreground-samples.json') -Encoding utf8
            Assert-WalkResult $walk $phase
        }

        $images = @('00-title', '01-lobby-before', '02-shop', '03-lobby-clear', '04-dance-before', '05-relic',
            '06-fan-before', '07-fan-moving', '08-fan-lane', '09-ending', '10-lane-clean', '11-reopened',
            '12-unload-interrupted', '13-unload-completed', '14-relic-drift-before', '15-relic-drift-cleared')
        foreach ($image in $images) {
            $path = Join-Path $walk "$image.png"
            if (-not (Test-Path -LiteralPath $path) -or (Get-Item -LiteralPath $path).Length -lt 5000) { throw "Missing screenshot evidence: $path" }
        }
        Run-Benchmark -Exe $visualExe -OutputDir $visualDir -Pieces 0 -Resolution '1280x720' -Silent -CheckForeground
        $visualStatus = 'pass'
    } finally {
        foreach ($temporaryFile in @($visualExe, $visualOverride)) {
            if (Test-Path -LiteralPath $temporaryFile) { Remove-Item -LiteralPath $temporaryFile -Force -ErrorAction Continue }
        }
    }
}

if ($PackedTrial -and (Get-PlayerSaveState) -ne $playerSaveBefore) { throw 'The packed trial changed the default player save.' }
$finalRevision = git -C $ProjectRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $testedRevision -ne $finalRevision) {
    throw "Source revision changed or could not be read after verification. Candidate retained at $candidate"
}
[ordered]@{
    revision = $testedRevision
    sha256 = $candidateHash
    working_tree_dirty = $initialSourceStatus.Count -gt 0
    source_headless = 'pass'
    source_direct_startup = 'pass'
    package_startup_headless = 'pass'
    visual_walkthrough = $visualStatus
    packed_trial_rehearsal_headless = $packedRehearsal
    packed_chokepoint_package_headless = $chokepointPackage
    packed_chokepoint_package_evidence = $chokepointEvidence
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $evidence 'verification.json') -Encoding utf8

Write-Host "Staged Windows candidate: $candidate"
if ($Visual -and $PackedTrial) {
    Write-Host "Exported packed-trial walkthrough passed. Screenshots and per-phase results: $walk"
} elseif ($Visual) {
    Write-Host "Full exported walkthrough and performance smoke passed. Screenshots: $walk"
} else {
    Write-Host 'Silent source and packaged startup checks passed. Native walkthrough and graphics are unverified.'
}
