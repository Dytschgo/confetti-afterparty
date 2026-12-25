param(
    [string] $Exe,
    [string] $Revision,
    [string] $EvidenceRoot,
    [ValidateRange(1, 10)] [int] $Repeats = 3,
    [switch] $Low,
    [switch] $Dense
)

. "$PSScriptRoot/common.ps1"
if (-not $Exe) { $Exe = Join-Path $ProjectRoot 'dist/ConfettiAfterparty/ConfettiAfterparty.exe' }
$Exe = (Resolve-Path -LiteralPath $Exe).Path
$manifest = Join-Path (Split-Path $Exe -Parent) 'build.json'
if (-not $Revision -and (Test-Path -LiteralPath $manifest)) {
    $build = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    if ($build.sha256 -ne (Get-FileHash -LiteralPath $Exe -Algorithm SHA256).Hash) { throw 'Build manifest and executable hash differ.' }
    $Revision = $build.revision
}
$pieces = if ($Dense) { 0 } else { 50000 }
$resolution = if ($Low) { '1280x720' } else { '1920x1080' }
for ($trial = 1; $trial -le $Repeats; $trial++) {
    $evidence = if ($EvidenceRoot) {
        $trialPath = Join-Path $EvidenceRoot "$pieces-$resolution-$trial"
        (New-Item -ItemType Directory -Path $trialPath).FullName
    } else {
        New-Evidence "bench-$pieces-$trial"
    }
    Run-Benchmark -Exe $Exe -OutputDir $evidence -Pieces $pieces -Resolution $resolution -Revision $Revision -Low:$Low
}

