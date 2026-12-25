<#
.SYNOPSIS
Grades existing buried-venue Windows export evidence. This script starts no game processes.
.EXAMPLE
pwsh -NoProfile -File scripts/compare-buried-benchmarks.ps1 -Baseline evidence/buried-baseline -Candidate evidence/buried-candidate
.EXAMPLE
pwsh -NoProfile -File scripts/compare-buried-benchmarks.ps1 -Candidate evidence/buried-stretch -Stretch
.NOTES
The v1 fixture and output fields live in verify/buried-benchmark-manifest.json.
Keep each build's raw runs in its own directory. The same harness must load the pinned
layout and trace in both exports. The legacy benchmark launcher uses a visible window
and a frame-dependent trace. Its process memory sampling is the reference for the new
exported driver. -Optimization applies the F1 paired p95 rollback gate.
#>
[CmdletBinding()]
param(
    [string] $Baseline,
    [Parameter(Mandatory)] [string] $Candidate,
    [ValidateSet('normal', 'low')] [string] $Tier = 'normal',
    [switch] $Stretch,
    [switch] $Optimization
)

$ErrorActionPreference = 'Stop'
$manifestPath = Join-Path $PSScriptRoot '../verify/buried-benchmark-manifest.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable
$manifestHash = (Get-FileHash -LiteralPath $manifestPath).Hash
$rendered = $manifest.rendered
$tierLimits = $rendered.tiers[$Tier]
$stageIds = @($manifest.trace.stages.Keys)
$stateKeys = @('initial') + $stageIds
$caseIds = @('DENSE', 'STRESS_50K')
$buildKeys = @('gameplay_revision', 'export_sha256')
$pairKeys = @('harness_revision', 'manifest_sha256', 'harness_sha256', 'layout_sha256', 'floor_mask_sha256', 'trace_sha256')
$hostKeys = @('id', 'hardware_class', 'cpu', 'memory_mib', 'os', 'adapter', 'driver')

if ($Stretch) {
    if ($Tier -ne $rendered.stretch.tier) { throw 'The 100k stretch uses the Normal development-host fixture.' }
    $caseIds = @('STRETCH_100K')
}
if ((-not $Stretch -or $Optimization) -and -not $Baseline) { throw 'This comparison requires -Baseline.' }

function Require-Record($Condition, [string] $Message, [string] $Path) {
    if (-not $Condition) { throw "${Path}: $Message" }
}

function Test-Number($Value, [double] $Minimum = 0, [double] $Maximum = [double]::MaxValue) {
    ($Value -is [long] -or $Value -is [int] -or $Value -is [double]) -and
        [double]::IsFinite($Value) -and $Value -ge $Minimum -and $Value -le $Maximum
}

function Test-NumberList($Values, [double] $Minimum, [double] $Maximum = [double]::MaxValue) {
    if ($Values -isnot [array]) { return $false }
    foreach ($value in $Values) { if (-not (Test-Number $value $Minimum $Maximum)) { return $false } }
    $true
}

function Test-FixedNumbers($Values, $Expected) {
    if (-not (Test-NumberList $Values (-[double]::MaxValue)) -or $Values.Count -ne $Expected.Count) { return $false }
    for ($index = 0; $index -lt $Expected.Count; $index++) {
        if ($Values[$index] -ne $Expected[$index]) { return $false }
    }
    $true
}

function Read-Utc($Value, [string] $Path) {
    if ($Value -is [datetime] -and $Value.Kind -eq 'Utc') { return [datetimeoffset] $Value }
    Require-Record ($Value -is [string] -and $Value -cmatch 'Z$') 'Expected a UTC timestamp ending in Z.' $Path
    [datetimeoffset]::Parse($Value, [cultureinfo]::InvariantCulture)
}

function Read-Trials([string] $Directory, [string] $Build) {
    foreach ($file in Get-ChildItem -LiteralPath $Directory -Filter 'buried-performance.json' -File -Recurse) {
        $path = $file.FullName
        $run = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json -AsHashtable
        if ($run.tier -ne $Tier -or $run.case_id -notin $caseIds) { continue }
        Require-Record ($run.version -eq $manifest.version -and $run.mode -eq 'windows_export') 'Expected v1 Windows export evidence.' $path
        Require-Record ($run.run_id -is [string] -and $run.run_id.Trim().Length -gt 0) 'Missing run ID.' $path
        Require-Record ($run.seed -eq $manifest.seeds.rendered -and $run.pieces -eq $manifest.cases[$run.case_id].pieces) 'Unexpected seed or piece count.' $path
        Require-Record ($run.fixture.trace_id -eq $manifest.trace.id -and $run.fixture.physics_hz -eq $manifest.trace.physics_hz) 'Unexpected trace or simulation rate.' $path
        Require-Record (Test-FixedNumbers $run.fixture.room_meters $manifest.geometry.dance_floor_m) 'Room footprint changed.' $path
        Require-Record (Test-FixedNumbers $run.fixture.scoring_aabb_xz_m $manifest.geometry.scoring_aabb_xz_m) 'Scoring rectangle changed.' $path
        Require-Record (Test-FixedNumbers $run.resolution_px $tierLimits.resolution_px) 'Resolution changed.' $path
        Require-Record ($run.renderer -eq $rendered.renderer -and $run.audio_driver -eq $rendered.audio_driver -and $run.vsync -is [bool] -and $run.vsync -eq $rendered.vsync) 'Unexpected renderer, audio driver or VSync setting.' $path
        Require-Record ($run.presentation.verified -is [bool] -and $run.presentation.verified -and $run.presentation.method -eq 'native_unoccluded') 'Native presentation evidence is required.' $path

        foreach ($key in ($buildKeys + $pairKeys)) {
            $pattern = if ($key.EndsWith('_revision')) { '^[0-9a-f]{40}$' } else { '^[0-9a-f]{64}$' }
            Require-Record ($run.provenance[$key] -is [string] -and $run.provenance[$key] -match $pattern) "Missing or invalid provenance.$key." $path
        }
        Require-Record ($run.provenance.manifest_sha256 -eq $manifestHash) 'Manifest hash differs from the pinned manifest.' $path
        foreach ($key in $hostKeys) {
            if ($key -eq 'memory_mib') {
                Require-Record (Test-Number $run.host[$key] 1) 'Missing host memory.' $path
            } else {
                Require-Record ($run.host[$key] -is [string] -and $run.host[$key].Trim().Length -gt 0) "Missing host.$key." $path
            }
        }
        $classes = if ($Stretch) { @($rendered.stretch.hardware_class) } else { $tierLimits.hardware_classes }
        Require-Record ($run.host.hardware_class -in $classes) 'Unexpected hardware class for this fixture.' $path
        $cpuBefore = $run.host.cpu_pct_before
        $cpuAfter = $run.host.cpu_pct_after
        Require-Record ((Test-NumberList $cpuBefore 0 100) -and (Test-NumberList $cpuAfter 0 100) -and $cpuBefore.Count -gt 0 -and $cpuBefore.Count -eq $cpuAfter.Count) 'Expected matched, nonempty CPU samples before and after.' $path
        Require-Record ($run.host.overlapping_jobs -is [array]) 'Missing competing-job observations.' $path
        foreach ($job in $run.host.overlapping_jobs) {
            Require-Record ($job -is [string] -and $job.Trim().Length -gt 0) 'Invalid competing-job observation.' $path
        }
        $start = Read-Utc $run.started_at_utc $path
        $end = Read-Utc $run.finished_at_utc $path
        Require-Record ($start -lt $end) 'Run start must precede its finish.' $path

        $reasons = @()
        if (($cpuBefore + $cpuAfter | Measure-Object -Maximum).Maximum -gt $rendered.quiet.max_cpu_pct) { $reasons += 'host_cpu_over_limit' }
        if ($run.host.overlapping_jobs.Count) { $reasons += 'competing_jobs' }
        [pscustomobject] @{ path = $path; build = $Build; run = $run; start = $start; end = $end; reasons = $reasons }
    }
}

function Get-Percentile($Sorted, [double] $Fraction) {
    $Sorted[[int] [math]::Ceiling($Sorted.Count * $Fraction) - 1]
}

function Get-WorkloadMetrics($Trial, [string] $Stage) {
    $data = $Trial.run.workloads[$Stage]
    Require-Record ($data.ticks -eq $manifest.trace.stages[$Stage].ticks) "Unexpected tick count in $Stage." $Trial.path
    Require-Record ((Test-NumberList $data.frame_ms 0.000001) -and $data.frame_ms.Count -ge $manifest.trace.min_frames_per_workload) "Invalid frame samples in $Stage." $Trial.path
    Require-Record ((Test-NumberList $data.chunk_cpu_ms 0.000001) -and $data.chunk_cpu_ms.Count -le $data.frame_ms.Count) "Invalid chunk samples in $Stage." $Trial.path
    $frames = @($data.frame_ms | Sort-Object)
    $chunks = @($data.chunk_cpu_ms | Sort-Object)
    [pscustomobject] @{
        p95_ms = Get-Percentile $frames 0.95
        p99_ms = Get-Percentile $frames 0.99
        worst_ms = $frames[-1]
        chunk_p95_ms = if ($chunks.Count) { Get-Percentile $chunks 0.95 } else { 0 }
        frames = $frames.Count
        chunk_frames = $chunks.Count
    }
}

function Measure-Trials($Trials) {
    $bounds = [ordered] @{ aim_steps = 0; visible_ids = 0; airborne_ids = 0; logical_state_bytes = 0; visible_id_mismatches = 0 }
    $timings = [ordered] @{}
    $firstDraw = 0.0
    $peak = 0.0
    foreach ($trial in $Trials) {
        $run = $trial.run
        Require-Record (Test-Number $run.first_draw_ms_engine_clock 0.000001) 'Missing first draw measurement.' $trial.path
        Require-Record (Test-Number $run.process.peak_working_set_mib 0.000001) 'Missing peak working set measurement.' $trial.path
        Require-Record ($run.workloads -is [System.Collections.IDictionary] -and $run.workloads.Count -eq $stageIds.Count) 'Workload list changed.' $trial.path
        $firstDraw = [math]::Max($firstDraw, [double] $run.first_draw_ms_engine_clock)
        $peak = [math]::Max($peak, [double] $run.process.peak_working_set_mib)
        foreach ($key in @($bounds.Keys)) {
            Require-Record ($run.bounds[$key] -is [long] -and $run.bounds[$key] -ge 0) "Invalid bounds.$key count." $trial.path
            $bounds[$key] = [math]::Max($bounds[$key], $run.bounds[$key])
        }
        if ($run.case_id -ne 'DENSE') {
            Require-Record ($run.bounds.logical_state_bytes -gt 0 -and $run.bounds.visible_ids -gt 0 -and $run.bounds.aim_steps -gt 0) 'Stress bounds must observe live state, visible IDs and aim work.' $trial.path
        }
    }
    foreach ($stage in $stageIds) {
        $samples = @($Trials | ForEach-Object { Get-WorkloadMetrics $_ $stage })
        $timings[$stage] = [ordered] @{
            p95_ms = @($samples.p95_ms | Sort-Object)[1]
            p99_ms = @($samples.p99_ms | Sort-Object)[1]
            worst_ms = ($samples.worst_ms | Measure-Object -Maximum).Maximum
            chunk_p95_ms = ($samples.chunk_p95_ms | Measure-Object -Maximum).Maximum
            frames = $samples.frames
            chunk_frames = $samples.chunk_frames
        }
    }
    if ($Trials[0].run.case_id -ne 'DENSE') {
        for ($index = 0; $index -lt $Trials.Count; $index++) {
            $chunkCounts = @($timings.Values | ForEach-Object { $_.chunk_frames[$index] })
            Require-Record (($chunkCounts | Measure-Object -Sum).Sum -gt 0) 'Stress run has no chunk-work samples.' $Trials[$index].path
        }
    }
    [ordered] @{
        runs = @($Trials | ForEach-Object { [ordered] @{ id = $_.run.run_id; path = $_.path } })
        first_draw_ms = $firstDraw
        peak_working_set_mib = $peak
        p95_ms = ($timings.Values.p95_ms | Measure-Object -Maximum).Maximum
        p99_ms = ($timings.Values.p99_ms | Measure-Object -Maximum).Maximum
        worst_ms = ($timings.Values.worst_ms | Measure-Object -Maximum).Maximum
        chunk_p95_ms = ($timings.Values.chunk_p95_ms | Measure-Object -Maximum).Maximum
        bounds = $bounds
        workloads = $timings
    }
}

$trials = @(Read-Trials $Candidate 'candidate')
if ($Baseline) { $trials += @(Read-Trials $Baseline 'baseline') }
if (-not $trials.Count) { throw 'No runs match the requested cases and tier.' }
$ids = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($trial in $trials) {
    Require-Record ($ids.Add($trial.run.run_id)) 'Duplicate run ID.' $trial.path
    foreach ($other in $trials) {
        if ($trial -ne $other -and $trial.run.host.id -eq $other.run.host.id -and $trial.start -lt $other.end -and $other.start -lt $trial.end) {
            $trial.reasons += 'overlapping_run'
            break
        }
    }
}
$excluded = @($trials | Where-Object { $_.reasons.Count } | ForEach-Object {
    [ordered] @{ id = $_.run.run_id; path = $_.path; reasons = $_.reasons }
})
$quietTrials = @($trials | Where-Object { -not $_.reasons.Count })
$builds = if ($Baseline) { @('candidate', 'baseline') } else { @('candidate') }

foreach ($trial in $quietTrials) {
    $sameBuild = $quietTrials | Where-Object { $_.build -eq $trial.build } | Select-Object -First 1
    $sameCase = $quietTrials | Where-Object { $_.run.case_id -eq $trial.run.case_id } | Select-Object -First 1
    foreach ($key in $buildKeys) {
        Require-Record ($trial.run.provenance[$key] -eq $sameBuild.run.provenance[$key]) "Build receipt changed at $key." $trial.path
    }
    foreach ($key in $hostKeys) {
        Require-Record ($trial.run.host[$key] -eq $quietTrials[0].run.host[$key]) "Comparison host changed at $key." $trial.path
    }
    foreach ($key in $pairKeys) {
        $reference = if ($key -eq 'layout_sha256') { $sameCase } else { $quietTrials[0] }
        Require-Record ($trial.run.provenance[$key] -eq $reference.run.provenance[$key]) "Comparison fixture changed at $key." $trial.path
    }
    foreach ($key in $stateKeys) {
        $hash = $trial.run.state_hashes[$key]
        Require-Record ($hash -is [string] -and $hash -cmatch '^[0-9a-f]{64}$' -and $hash -ceq $sameCase.run.state_hashes[$key]) "Missing or mismatched semantic hash for $key." $trial.path
    }
}

$results = [ordered] @{}
foreach ($caseId in $caseIds) {
    $metrics = @{}
    foreach ($build in $builds) {
        $selected = @($quietTrials | Where-Object { $_.build -eq $build -and $_.run.case_id -eq $caseId })
        if ($selected.Count -ne $rendered.repeats) {
            $paths = @($excluded | ForEach-Object { "$($_.path) [$($_.reasons -join ', ')]" })
            throw "$build/$caseId has $($selected.Count) quiet runs. Expected $($rendered.repeats). Excluded: $($paths -join ' | ')"
        }
        $metrics[$build] = Measure-Trials $selected
    }
    $after = $metrics.candidate
    $boundsPass = $after.bounds.aim_steps -le $rendered.bounds.max_aim_steps -and
        $after.bounds.visible_ids -le $tierLimits.max_visible_ids -and
        $after.bounds.airborne_ids -le $rendered.bounds.max_airborne_ids -and
        $after.bounds.logical_state_bytes -le ($manifest.cases[$caseId].pieces * $rendered.bounds.max_logical_bytes_per_id) -and
        $after.bounds.visible_id_mismatches -eq 0 -and $after.chunk_p95_ms -le $rendered.bounds.max_chunk_cpu_p95_ms
    if ($Stretch) {
        $limits = $rendered.stretch
        $gates = [ordered] @{
            stretch_p95 = $after.p95_ms -le $limits.p95_ms
            stretch_p99 = $after.p99_ms -le $limits.p99_ms
            stretch_memory = $after.peak_working_set_mib -le $limits.peak_working_set_mib
        }
    } else {
        $gates = [ordered] @{
            first_draw = $after.first_draw_ms -le $tierLimits.first_draw_ms
            peak_working_set = $after.peak_working_set_mib -le $tierLimits.peak_working_set_mib
        }
        if ($caseId -eq 'DENSE') {
            $gates.dense_p95 = $after.p95_ms -le $tierLimits.dense_p95_ms
            $gates.dense_p99 = $after.p99_ms -le $tierLimits.dense_p99_ms
        } else {
            $gates.stress_p95_bounded = $after.p95_ms -le $tierLimits.stress_p95_ms -and $boundsPass
        }
    }
    $results[$caseId] = [ordered] @{ baseline = $metrics.baseline; candidate = $after; workload_bounds_pass = $boundsPass; gates = $gates }
    if ($Optimization) {
        $regressions = @($stageIds | Where-Object { $after.workloads[$_].p95_ms -gt 1.1 * $metrics.baseline.workloads[$_].p95_ms })
        $gates.f1_optimization = $regressions.Count -eq 0 -and $after.bounds.visible_id_mismatches -eq 0
        $results[$caseId].p95_regressions_over_10_pct = $regressions
    }
}

$pass = $false -notin @($results.Values | ForEach-Object { $_.gates.Values })
[ordered] @{
    version = $manifest.version
    tier = $Tier
    hardware_class = $quietTrials[0].run.host.hardware_class
    pass = $pass
    excluded = $excluded
    cases = $results
} | ConvertTo-Json -Depth 12
if (-not $pass) { exit 1 }
