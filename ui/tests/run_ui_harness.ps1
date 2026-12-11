param(
    [string] $Godot,
    [string[]] $Resolutions = @('1280x720', '1920x1080')
)
# Runs the representative UI harness (mock game + real mouse/keyboard events) at each
# resolution. Screenshots, logs and ui-result-*.json land in the ignored evidence/ folder.
$ErrorActionPreference = 'Stop'
$root = Resolve-Path (Join-Path $PSScriptRoot '../..')
if (-not $Godot) { $Godot = $env:CONFETTI_GODOT }
if (-not $Godot) { $Godot = Join-Path $env:LOCALAPPDATA 'ConfettiBuildTools/Godot_v4.6.3-stable_win64_console.exe' }
$out = Join-Path $root ("evidence/ui-harness-{0}" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Path $out -Force | Out-Null
$failed = $false
foreach ($resolution in $Resolutions) {
    $log = Join-Path $out "harness-$resolution.log"
    & $Godot --path $root --resolution $resolution res://ui/tests/harness.tscn -- --ui-test "--out=$out" *> $log
    $body = Get-Content -LiteralPath $log -Raw
    if ($LASTEXITCODE -ne 0 -or $body -match '(?m)^SCRIPT ERROR:|^ERROR:') {
        Write-Host "UI harness FAILED at $resolution (exit $LASTEXITCODE). Log: $log"
        $failed = $true
    } else {
        Write-Host ($body -split "`n" | Where-Object { $_ -match '^UI HARNESS' })
    }
}
Write-Host "UI harness evidence: $out"
if ($failed) { exit 1 }
