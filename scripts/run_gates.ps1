<#
.SYNOPSIS
    Import the project and run the short regression battery in isolated profiles.
    Use the same catalog, save flags and error checks as the release runner.
#>
param(
    [string]$Godot = $(if ($env:CONFETTI_GODOT) { $env:CONFETTI_GODOT } else {
        "$env:LOCALAPPDATA\ConfettiBuildTools\Godot_v4.6.3-stable_win64_console.exe"
    }),
    [string]$Project = (Resolve-Path "$PSScriptRoot\..").Path,
    [switch]$SkipImport,
    [ValidateRange(1, 16)][int]$Jobs = 1,
    [ValidateRange(1, 100)][int]$CpuPercent = 15
)

$ErrorActionPreference = "Stop"
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    Write-Host "Godot console executable not found at: $Godot" -ForegroundColor Red
    exit 2
}
$runner = Join-Path $Project 'scripts/check_all.py'
$options = @('--gates', '--jobs', "$Jobs", '--cpu-percent', "$CpuPercent")
if (-not $SkipImport) { $options += '--import' }
$previous = $env:CONFETTI_GODOT
try {
    $env:CONFETTI_GODOT = (Resolve-Path -LiteralPath $Godot).Path
    & python $runner @options
    $code = $LASTEXITCODE
} finally {
    $env:CONFETTI_GODOT = $previous
}
exit $code
