[CmdletBinding()]
param(
    [string] $Godot,
    [ValidateSet('DENSE', 'STRESS_50K', 'STRETCH_100K')] [string] $FreezeCase
)

. "$PSScriptRoot/common.ps1"
$editor = Get-GameTool $Godot
$directory = New-Evidence 'buried-fixture'
$arguments = @('--headless', '--audio-driver', 'Dummy', '--path', $ProjectRoot,
    '--script', 'res://verify/buried_fixture_check.gd', '--', "--artifact-dir=$directory")
if ($FreezeCase) { $arguments += "--freeze-case=$($FreezeCase.ToUpperInvariant())" }
$log = Join-Path $directory 'fixture.log'
try {
    $null = Run-GameProcess -Exe $editor -ArgsList $arguments -Log $log -TimeoutSeconds 30
} finally {
    if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log }
}
Write-Output "Fixture artifacts: $directory"
