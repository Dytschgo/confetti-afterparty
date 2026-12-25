param(
    [Parameter(Mandatory)] [string] $Baseline,
    [Parameter(Mandatory)] [string] $Candidate
)

$ErrorActionPreference = 'Stop'
$manifestPath = Join-Path (Split-Path $PSScriptRoot -Parent) 'verify/benchmark-manifest.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json -AsHashtable

function Read-Provenance([string] $Directory) {
    $receipt = Get-Content -LiteralPath (Join-Path $Directory 'provenance.json') -Raw | ConvertFrom-Json -AsHashtable
    foreach ($field in @('driver_sha256', 'export_sha256')) {
        if ($receipt[$field] -notmatch '^[0-9a-f]{64}$') { throw "Missing or invalid $field in $Directory" }
    }
    if (-not $receipt.gameplay_revision -or -not $receipt.harness_revision) { throw "Missing revisions in $Directory" }
    $receipt
}

function Is-Measurement($Value) {
    ($Value -is [long] -or $Value -is [int] -or $Value -is [double]) -and
        [double]::IsFinite($Value) -and $Value -ge 0
}

function Read-Trials([string] $Directory, $Receipt) {
    $cases = @{}
    $builds = [System.Collections.Generic.HashSet[string]]::new()
    foreach ($file in Get-ChildItem -LiteralPath $Directory -Filter 'performance.json' -File -Recurse) {
        $trial = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json -AsHashtable
        if ($trial.seed -ne $manifest.seed -or $trial.renderer -ne $manifest.rendering.renderer) {
            throw "Unexpected seed or renderer in $($file.FullName)"
        }
        if ($trial.export_sha256 -ne $Receipt.export_sha256 -or $trial.revision -ne $Receipt.gameplay_revision) {
            throw "Trial export provenance does not match $($file.FullName)"
        }
        $null = $builds.Add("$($trial.revision)/$($trial.export_sha256)")
        $key = "$($trial.width)x$($trial.height)/$($trial.pieces)/$($trial.low)"
        if (-not $cases.ContainsKey($key)) {
            $cases[$key] = [System.Collections.Generic.List[object]]::new()
        }
        $cpuSamples = @($trial.host.cpu_utilization_before_pct) + @($trial.host.cpu_utilization_after_pct)
        if ($cpuSamples.Count -lt 2 -or @($cpuSamples | Where-Object { -not (Is-Measurement $_) }).Count) {
            throw "Invalid CPU samples in $($file.FullName)"
        }
        if (($cpuSamples | Measure-Object -Maximum).Maximum -gt 15) {
            Write-Warning "Excluding $($file.FullName) from the quiet-host comparison. Sampled CPU utilization exceeded 15%."
            continue
        }
        if (-not (Is-Measurement $trial.process.peak_working_set_mib) -or -not (Is-Measurement $trial.first_draw_ms_engine_clock)) {
            throw "Invalid memory or timing data in $($file.FullName)"
        }
        foreach ($workload in $manifest.workloads.Keys) {
            foreach ($metric in @('p95_ms', 'p99_ms', 'worst_ms')) {
                $timing = $trial.workloads[$workload]
                if (-not $timing -or -not (Is-Measurement $timing[$metric])) {
                    throw "Invalid $workload/$metric data in $($file.FullName)"
                }
            }
        }
        $cases[$key].Add($trial)
    }
    if ($builds.Count -ne 1 -or $cases.Count -ne $manifest.cases.Count) {
        throw "Expected four cases from a single identified export in $Directory"
    }
    $cases
}

$baselineReceipt = Read-Provenance $Baseline
$candidateReceipt = Read-Provenance $Candidate
if ($baselineReceipt.driver_sha256 -ne $candidateReceipt.driver_sha256) { throw 'Benchmark driver hashes differ' }
$baselineCases = Read-Trials $Baseline $baselineReceipt
$candidateCases = Read-Trials $Candidate $candidateReceipt
$rows = [System.Collections.Generic.List[object]]::new()
$failures = [System.Collections.Generic.List[string]]::new()

foreach ($entry in $manifest.cases.GetEnumerator()) {
    $low = $entry.Key.StartsWith('LOW_')
    $stress = $entry.Key.EndsWith('STRESS')
    $tier = if ($low) { 'low' } else { 'mainstream' }
    $resolution = if ($low) { $manifest.rendering.resolution_low } else { $manifest.rendering.resolution_default }
    $key = "$($resolution -join 'x')/$($entry.Value.pieces)/$low"
    $before = $baselineCases[$key]
    $after = $candidateCases[$key]
    if ($before.Count -ne 3 -or $after.Count -ne 3) {
        throw "Expected three quiet repetitions per export for $key"
    }

    $hostSignature = @($before[0].host.cpu, $before[0].host.installed_memory_mib, $before[0].adapter, $before[0].host.os) -join '|'
    foreach ($trial in @($before.ToArray()) + @($after.ToArray())) {
        $actual = @($trial.host.cpu, $trial.host.installed_memory_mib, $trial.adapter, $trial.host.os) -join '|'
        if ($actual -ne $hostSignature) { throw "Host changed for $key" }
        if ($trial.workloads.Count -ne $manifest.workloads.Count) { throw "Missing workload in $key" }
    }

    foreach ($workload in $manifest.workloads.Keys) {
        foreach ($metric in @('p95_ms', 'p99_ms')) {
            $earlier = @($before | ForEach-Object { $_.workloads[$workload][$metric] } | Sort-Object)[1]
            $current = @($after | ForEach-Object { $_.workloads[$workload][$metric] } | Sort-Object)[1]
            $allowedDelta = if ($metric -eq 'p95_ms') { 0.5 } else { 1.0 }
            $pairedLimit = $earlier + [Math]::Max($earlier * 0.15, $allowedDelta)
            $capKey = if ($stress) { "stress_$metric" } else { "dense_$metric" }
            $budget = if ($manifest.anchors.Contains($capKey)) { $manifest.anchors[$capKey][$tier] }
            $passed = $current -le $pairedLimit -and ($null -eq $budget -or $current -le $budget)
            if (-not $passed) { $failures.Add("$($entry.Key)/$workload/$metric") }
            $rows.Add([pscustomobject]@{
                case = $entry.Key; workload = $workload; metric = $metric; baseline_ms = $earlier
                candidate_ms = $current; paired_limit_ms = [Math]::Round($pairedLimit, 3); absolute_limit_ms = $budget
                candidate_worst_frame_ms = ($after | ForEach-Object { $_.workloads[$workload].worst_ms } | Measure-Object -Maximum).Maximum
                pass = $passed
            })
        }
    }

    $peak = ($after | ForEach-Object { $_.process.peak_working_set_mib } | Measure-Object -Maximum).Maximum
    $firstDraw = ($after | ForEach-Object { $_.first_draw_ms_engine_clock } | Measure-Object -Maximum).Maximum
    if ($peak -gt $manifest.anchors.peak_working_set_mib[$tier]) { $failures.Add("$($entry.Key)/peak_memory") }
    if ($firstDraw -gt $manifest.anchors.ready_time_ms[$tier]) { $failures.Add("$($entry.Key)/first_draw") }
    Write-Host "$($entry.Key) peak working set $peak MiB, latest first draw $firstDraw ms"
}

$rows | Format-Table -AutoSize
if ($failures.Count) { throw "Prop benchmark guardrails failed for $($failures -join ', ')" }
