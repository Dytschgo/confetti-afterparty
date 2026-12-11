param(
    [string] $Godot,
    [switch] $LobbyOnly,
    [switch] $RealTime
)

. "$PSScriptRoot/common.ps1"
$editor = Get-GameTool $Godot
$evidence = New-Evidence 'verify'
$stage = New-Item -ItemType Directory -Path (Join-Path $evidence 'candidate')
$candidate = Join-Path $stage.FullName 'ConfettiAfterparty.exe'
$testedRevision = $(git -C $ProjectRoot rev-parse HEAD)
$initialSourceStatus = @(git -C $ProjectRoot status --porcelain --untracked-files=normal)
$save = Join-Path $evidence 'walk-save'
$walk = Join-Path $evidence 'walk'
Write-Host "Verification evidence: $evidence"

$null = Run-GameProcess -Exe $editor -ArgsList @('--headless', '--path', $ProjectRoot, '--editor', '--import', '--quit') -Log (Join-Path $evidence 'import.log') -TimeoutSeconds 120
$null = Run-GameProcess -Exe $editor -ArgsList @('--headless', '--path', $ProjectRoot, '--script', 'res://verify/checks.gd', '--', "--save-dir=$evidence/unit-save") -Log (Join-Path $evidence 'deterministic.log') -TimeoutSeconds 45
$null = Run-GameProcess -Exe $editor -ArgsList @('--headless', '--path', $ProjectRoot, '--script', 'res://verify/checks.gd', '--', "--save-dir=$evidence/negative-save", '--negative') -Log (Join-Path $evidence 'negative.log') -TimeoutSeconds 45 -ExpectedFailure
$uiEvidence = New-Item -ItemType Directory -Path (Join-Path $evidence 'ui')
$uiLog = Join-Path $evidence 'ui.log'
$uiArgs = @('--path', $ProjectRoot, '--resolution', '1280x720', '--log-file', $uiLog, 'res://ui/tests/harness.tscn', '--', '--ui-test', "--out=$($uiEvidence.FullName)")
$null = Run-GameProcess -Exe $editor -ArgsList $uiArgs -Log $uiLog -TimeoutSeconds 65 -Graphical
$uiResult = Get-Content -LiteralPath (Join-Path $uiEvidence.FullName 'ui-result-1280x720.json') -Raw | ConvertFrom-Json
if ($uiResult.status -ne 'pass' -or $uiResult.checks.Count -lt 1) { throw "UI harness failed. Log: $uiLog" }
$null = Run-GameProcess -Exe $editor -ArgsList @('--headless', '--path', $ProjectRoot, '--export-release', 'Windows Desktop', $candidate) -Log (Join-Path $evidence 'export.log') -TimeoutSeconds 120
if (-not (Test-Path -LiteralPath $candidate)) { throw 'Windows export missing.' }

$phases = @('fresh', 'reopen', 'interrupt', 'finish-unload', 'paid-reopen')
if ($LobbyOnly) { $phases = @('lobby') }
foreach ($phase in $phases) {
    $log = Join-Path $evidence "$phase.log"
    $phaseSave = if ($phase -in @('interrupt', 'finish-unload', 'paid-reopen')) { $save + '-transactions' } else { $save }
    $argsList = @('--resolution', '1280x720', '--log-file', $log, '--', "--walk=$walk", "--save-dir=$phaseSave", "--phase=$phase")
    if ($RealTime) { $argsList += '--real-time' }
    $limit = if ($RealTime) { 900 } else { 220 }
    $null = Run-GameProcess -Exe $candidate -ArgsList $argsList -Log $log -TimeoutSeconds $limit -Graphical
    $resultPath = Join-Path $walk "$phase-result.json"
    if (-not (Test-Path -LiteralPath $resultPath)) { throw "Missing graphical verification result: $resultPath" }
    $result = Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json
    if ($result.status -ne 'pass') { throw "Graphical verification did not pass: $resultPath" }
}

if ($LobbyOnly) {
    $images = @('00-title', '01-lobby-before', '02-shop', '03-vacuum')
} else {
    $images = @('00-title', '01-lobby-before', '02-shop', '03-lobby-photos', '04-dance-before', '05-relic', '06-fan-before', '07-fan-moving', '08-fan-lane', '09-ending', '10-lane-clean', '11-reopened', '12-unload-interrupted', '13-unload-completed')
}
foreach ($image in $images) {
    $path = Join-Path $walk "$image.png"
    if (-not (Test-Path -LiteralPath $path) -or (Get-Item -LiteralPath $path).Length -lt 5000) { throw "Missing screenshot evidence: $path" }
}
Run-Benchmark -Exe $candidate -OutputDir $evidence -Pieces 0 -Resolution '1280x720'
if ($testedRevision -ne $(git -C $ProjectRoot rev-parse HEAD)) {
    throw "Source revision changed after verification started. Candidate retained at $candidate"
}

$destName = if ($LobbyOnly) { 'lobby-verified' } else { 'ConfettiAfterparty' }
$destination = New-Item -ItemType Directory -Path (Join-Path $ProjectRoot "dist/$destName") -Force
$destinationExe = Join-Path $destination.FullName 'ConfettiAfterparty.exe'
$promotionFile = $destinationExe + '.incoming'
Copy-Item -LiteralPath $candidate -Destination $promotionFile -Force
if ((Get-FileHash $candidate).Hash -ne (Get-FileHash $promotionFile).Hash) { throw 'Copied executable hash differs.' }
if (Test-Path -LiteralPath $destinationExe) {
    $backup = Join-Path $evidence 'previous-export.exe'
    [System.IO.File]::Replace($promotionFile, $destinationExe, $backup)
} else {
    [System.IO.File]::Move($promotionFile, $destinationExe)
}
$build = [ordered]@{
    revision = $testedRevision
    sha256 = (Get-FileHash -LiteralPath $destinationExe -Algorithm SHA256).Hash
    working_tree_dirty = $initialSourceStatus.Count -gt 0
}
$build | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $destination.FullName 'build.json') -Encoding utf8
Write-Host "Verified Windows executable: $destinationExe"

