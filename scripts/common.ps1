$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path $PSScriptRoot -Parent
foreach ($localName in @('evidence', 'dist')) {
    $localRoot = New-Item -ItemType Directory -Path (Join-Path $ProjectRoot $localName) -Force
    $ignoreMarker = Join-Path $localRoot.FullName '.gdignore'
    if (-not (Test-Path -LiteralPath $ignoreMarker)) {
        New-Item -ItemType File -Path $ignoreMarker | Out-Null
    }
}

function Get-GameTool([string] $Explicit) {
    if ($Explicit) { return (Resolve-Path -LiteralPath $Explicit).Path }
    if ($env:CONFETTI_GODOT) { return (Resolve-Path -LiteralPath $env:CONFETTI_GODOT).Path }
    $localTool = Join-Path $env:LOCALAPPDATA 'ConfettiBuildTools/Godot_v4.6.3-stable_win64_console.exe'
    if (Test-Path -LiteralPath $localTool) { return $localTool }
    $command = Get-Command godot, godot4 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    throw 'Set CONFETTI_GODOT or pass -Godot with the Godot 4.6.3 Windows console executable.'
}

function New-Evidence([string] $Label) {
    $name = '{0}-{1}-{2}' -f $Label, (Get-Date -Format 'yyyyMMdd-HHmmss'), ([guid]::NewGuid().ToString('N').Substring(0, 6))
    (New-Item -ItemType Directory -Path (Join-Path $ProjectRoot "evidence/$name") -Force).FullName
}

function Get-GameForegroundProcess {
    if (-not ('ConfettiVerification.NativeWindow' -as [type])) {
        Add-Type -Namespace ConfettiVerification -Name NativeWindow -MemberDefinition @'
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    public static extern System.IntPtr GetForegroundWindow();

    [System.Runtime.InteropServices.DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(System.IntPtr window, out uint processId);
'@
    }
    [uint32] $foregroundProcess = 0
    $window = [ConfettiVerification.NativeWindow]::GetForegroundWindow()
    if ($window -ne [IntPtr]::Zero) {
        $null = [ConfettiVerification.NativeWindow]::GetWindowThreadProcessId($window, [ref] $foregroundProcess)
    }
    $foregroundProcess
}

function Run-GameProcess {
    param(
        [string] $Exe,
        [string[]] $ArgsList,
        [string] $Log,
        [int] $TimeoutSeconds,
        [string] $WorkingDirectory = $ProjectRoot,
        [switch] $Graphical,
        [switch] $ExpectedFailure,
        [switch] $CheckForeground
    )
    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $Exe
    $info.WorkingDirectory = $WorkingDirectory
    $info.UseShellExecute = $false
    $info.CreateNoWindow = -not $Graphical
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($arg in $ArgsList) { $info.ArgumentList.Add($arg) }
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $peakWorkingSet = 0L
    $foregroundSamples = 0
    if ($CheckForeground) { $null = Get-GameForegroundProcess }
    $process = [System.Diagnostics.Process]::Start($info)
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    $consoleLog = if ($Graphical) { "$Log.console.log" } else { $Log }
    try {
        $sampleInterval = if ($CheckForeground) { 50 } else { 100 }
        while (-not $process.HasExited) {
            if ($CheckForeground) {
                $foregroundSamples++
                if ((Get-GameForegroundProcess) -eq $process.Id) {
                    try { $process.Kill($true) } catch [System.InvalidOperationException] {
                        if (-not $process.HasExited) { throw }
                    }
                    $null = $process.WaitForExit(5000)
                    throw "The game took Windows foreground focus. Log: $Log"
                }
            }
            if ($process.WaitForExit($sampleInterval)) { break }
            $process.Refresh()
            try {
                $peakWorkingSet = [Math]::Max($peakWorkingSet, $process.PeakWorkingSet64)
            } catch [System.InvalidOperationException] {
                if (-not $process.HasExited) { throw }
            }
            if ($timer.Elapsed.TotalSeconds -gt $TimeoutSeconds) {
                try { $process.Kill($true) } catch [System.InvalidOperationException] {
                    if (-not $process.HasExited) { throw }
                }
                $null = $process.WaitForExit(5000)
                throw "Timed out after $TimeoutSeconds seconds. Log: $Log"
            }
        }
    } finally {
        if ($process.HasExited) {
            Set-Content -LiteralPath $consoleLog -Value ($stdout.Result + $stderr.Result) -Encoding utf8
        }
    }
    if (-not (Test-Path -LiteralPath $Log)) { throw "Missing runtime log: $Log" }
    $body = Get-Content -LiteralPath $Log -Raw
    if ($Graphical) { $body += "`n" + (Get-Content -LiteralPath $consoleLog -Raw) }
    if ($ExpectedFailure) {
        if ($process.ExitCode -eq 0 -or $body -notmatch 'FAIL: exact-once payout') {
            throw "Negative control did not detect the injected duplicate: $Log"
        }
    } elseif ($process.ExitCode -ne 0 -or $body -match '(?m)^SCRIPT ERROR:|^ERROR:') {
        throw "Game process exited with $($process.ExitCode) or logged a runtime error. Log: $Log"
    }
    [pscustomobject]@{
        runtime_ms = [int]$timer.ElapsedMilliseconds
        peak_working_set_mib = [math]::Round($peakWorkingSet / 1MB, 2)
        foreground_samples = $foregroundSamples
    }
}

function Run-Benchmark {
    param([string] $Exe, [string] $OutputDir, [int] $Pieces, [string] $Resolution, [string] $Revision, [switch] $Low, [switch] $Silent, [switch] $CheckForeground)
    $log = Join-Path $OutputDir 'performance.log'
    $results = Join-Path $OutputDir 'performance.json'
    Start-Sleep -Milliseconds 1250
    $cpuBefore = @(Get-CimInstance Win32_Processor | ForEach-Object LoadPercentage)
    $argsList = @('--resolution', $Resolution, '--log-file', $log, '--', "--perf=$results", '--seed=4819', "--stress=$Pieces")
    if ($Silent) { $argsList = @('--audio-driver', 'Dummy') + $argsList }
    if ($Low) { $argsList += '--low' }
    $processMetrics = Run-GameProcess -Exe $Exe -ArgsList $argsList -Log $log -TimeoutSeconds 70 -WorkingDirectory (Split-Path $Exe -Parent) -Graphical -CheckForeground:$CheckForeground
    if (-not (Test-Path -LiteralPath $results)) { throw "Missing benchmark result: $results" }
    Start-Sleep -Milliseconds 1250
    $cpuAfter = @(Get-CimInstance Win32_Processor | ForEach-Object LoadPercentage)
    $report = Get-Content -LiteralPath $results -Raw | ConvertFrom-Json -AsHashtable
    $report.revision = if ($Revision) { $Revision } else { $(git -C $ProjectRoot rev-parse HEAD) }
    $report.working_tree_dirty = if ($Revision) { $null } else { [bool](git -C $ProjectRoot status --porcelain --untracked-files=normal) }
    $report.export_sha256 = (Get-FileHash -LiteralPath $Exe -Algorithm SHA256).Hash
    $report.host = [ordered]@{
        cpu = @(Get-CimInstance Win32_Processor | ForEach-Object Name)
        installed_memory_mib = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1MB)
        gpus = @(Get-CimInstance Win32_VideoController | ForEach-Object Name)
        os = (Get-CimInstance Win32_OperatingSystem).Caption
        cpu_utilization_before_pct = $cpuBefore
        cpu_utilization_after_pct = $cpuAfter
    }
    $report.process = $processMetrics
    $report | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $results -Encoding utf8
    foreach ($workload in $report.workloads.Values) {
        if ($workload.frames -lt 20 -or $workload.p95_ms -gt 120 -or $workload.worst_ms -gt 3000) {
            throw "Performance smoke guardrail failed. See $results"
        }
    }
    Write-Host "Benchmark metrics: $results"
}

