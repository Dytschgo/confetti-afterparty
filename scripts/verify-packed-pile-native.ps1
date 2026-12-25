[CmdletBinding()]
param(
    [string] $Godot,
    [int] $Seed = 4819,
    [int[]] $Counts = @(50000, 100000),
    [ValidateSet('Normal', 'Low')] [string[]] $Presets = @('Normal', 'Low'),
    [int] $TimeoutSeconds = 300
)
# Opt-in native renderer check for the packed pile prototype (verify/focused/packed_pile_native.gd).
# Each case is its own process: a visible, no-focus, mouse-passthrough window with Dummy audio.
# Normal draws at 1920x1080, Low at 1280x720. The runner kills a case that takes the Windows
# foreground, and samples the process's memory and the window's extended style from outside.
# It sends no input, never moves or clips the pointer, and changes no installed build.

. "$PSScriptRoot/common.ps1"
if (-not [Environment]::UserInteractive) { throw 'The native packed pile check needs an interactive Windows desktop session.' }
$editor = Get-GameTool $Godot
# The *_console.exe build is a wrapper that starts the GUI build as a child process. Launch the
# GUI build itself so the foreground check and memory samples watch the process that draws.
$windowed = $editor -replace '_console\.exe$', '.exe'
if ($windowed -eq $editor -or -not (Test-Path -LiteralPath $windowed)) { throw "Need the GUI Godot build next to $editor" }
$evidence = New-Evidence 'packed-pile-native'
$revision = git -C $ProjectRoot rev-parse HEAD
$dirty = @(git -C $ProjectRoot status --porcelain --untracked-files=normal)
$overrideFile = Join-Path $ProjectRoot 'override.cfg'
Write-Host "Packed pile native evidence: $evidence"

if (-not ('ConfettiVerification.PileWindow' -as [type])) {
    Add-Type -Namespace ConfettiVerification -Name PileWindow -MemberDefinition @'
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    public static extern System.IntPtr GetWindowLongPtrW(System.IntPtr window, int index);
    [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
    public struct Rect { public int Left, Top, Right, Bottom; }
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    public static extern bool GetClipCursor(out Rect rect);
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    public static extern bool GetWindowRect(System.IntPtr window, out Rect rect);
    [System.Runtime.InteropServices.DllImport("user32.dll")]
    public static extern System.IntPtr SendMessageTimeoutW(System.IntPtr window, uint message, System.IntPtr wParam,
        System.IntPtr lParam, uint flags, uint timeout, out System.IntPtr result);
'@
}
function Get-ClipCursorText {
    $rect = [ConfettiVerification.PileWindow+Rect]::new()
    $null = [ConfettiVerification.PileWindow]::GetClipCursor([ref] $rect)
    '{0},{1},{2},{3}' -f $rect.Left, $rect.Top, $rect.Right, $rect.Bottom
}

function Get-HostLoad {
    $first = @{}
    Get-Process | ForEach-Object { try { $first[$_.Id] = $_.TotalProcessorTime.TotalMilliseconds } catch {} }
    $cpu = @(Get-CimInstance Win32_Processor | ForEach-Object LoadPercentage)
    Start-Sleep -Milliseconds 2000
    $cores = [Environment]::ProcessorCount
    $top = foreach ($process in Get-Process) {
        if (-not $first.ContainsKey($process.Id)) { continue }
        try { $delta = $process.TotalProcessorTime.TotalMilliseconds - $first[$process.Id] } catch { continue }
        [pscustomobject]@{ name = $process.ProcessName; pid = $process.Id; cpu_pct_of_host = [math]::Round($delta / 2000 / $cores * 100, 1) }
    }
    $gpu = $null
    try {
        $samples = (Get-Counter '\GPU Engine(*engtype_3D)\Utilization Percentage' -ErrorAction Stop).CounterSamples
        $gpu = [math]::Round(($samples | Measure-Object CookedValue -Sum).Sum, 1)
    } catch { $gpu = 'unavailable' }
    [ordered]@{
        cpu_load_pct = $cpu
        gpu_3d_utilization_pct = $gpu
        top_cpu = @($top | Sort-Object cpu_pct_of_host -Descending | Select-Object -First 6)
    }
}

function Invoke-PileCase([int] $Count, [string] $Preset) {
    $low = $Preset -eq 'Low'
    $resolution = if ($low) { '1280x720' } else { '1920x1080' }
    $name = '{0}k-{1}' -f ($Count / 1000), $Preset.ToLowerInvariant()
    $dir = (New-Item -ItemType Directory -Path (Join-Path $evidence $name)).FullName
    $log = Join-Path $dir 'godot.log'
    $hostBefore = Get-HostLoad
    $clipBefore = Get-ClipCursorText
    $argsList = @('--audio-driver', 'Dummy', '--path', $ProjectRoot, '--resolution', $resolution, '--log-file', $log,
        '--script', 'res://verify/focused/packed_pile_native.gd', '--', "--out=$($dir -replace '\\', '/')", "--count=$Count", "--seed=$Seed", "--render=$resolution")
    if ($low) { $argsList += '--low' }

    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $windowed
    $info.WorkingDirectory = $ProjectRoot
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($arg in $argsList) { $info.ArgumentList.Add($arg) }
    $null = Get-GameForegroundProcess
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $process = [System.Diagnostics.Process]::Start($info)
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    $foregroundSamples = 0
    $peakPrivate = 0L; $peakWorking = 0L; $lastPrivate = 0L; $lastWorking = 0L
    $styles = @{}
    $hitTests = [System.Collections.Generic.List[object]]::new()
    $readyFile = Join-Path $dir 'window-ready'
    # The harness writes this just before it quits; hit tests during teardown are not meaningful.
    $closingFile = Join-Path $dir 'window-closing'
    $reason = $null
    try {
        while (-not $process.HasExited) {
            $foregroundSamples++
            if ((Get-GameForegroundProcess) -eq $process.Id) {
                $reason = 'took the Windows foreground'
                try { $process.Kill($true) } catch [System.InvalidOperationException] {}
                break
            }
            if ($process.WaitForExit(50)) { break }
            $process.Refresh()
            try {
                $lastPrivate = $process.PrivateMemorySize64; $lastWorking = $process.WorkingSet64
                $peakPrivate = [math]::Max($peakPrivate, $lastPrivate)
                $peakWorking = [math]::Max($peakWorking, $process.PeakWorkingSet64)
                if ($process.MainWindowHandle -ne [IntPtr]::Zero) {
                    $style = [ConfettiVerification.PileWindow]::GetWindowLongPtrW($process.MainWindowHandle, -20).ToInt64()
                    $styles['0x{0:X}' -f $style] = 1 + [int]$styles['0x{0:X}' -f $style]
                    # Passthrough proof without input: ask the window what a point inside it is (WM_NCHITTEST).
                    # A passthrough window answers HTTRANSPARENT (-1); a normal one answers HTCLIENT (1).
                    if ((Test-Path -LiteralPath $readyFile) -and -not (Test-Path -LiteralPath $closingFile) -and $hitTests.Count -lt 40 -and ($foregroundSamples % 5) -eq 0) {
                        $rect = [ConfettiVerification.PileWindow+Rect]::new()
                        $null = [ConfettiVerification.PileWindow]::GetWindowRect($process.MainWindowHandle, [ref] $rect)
                        foreach ($fraction in @(0.5, 0.25, 0.75)) {
                            $x = [int]($rect.Left + ($rect.Right - $rect.Left) * $fraction)
                            $y = [int]($rect.Top + ($rect.Bottom - $rect.Top) * $fraction)
                            $packed = [IntPtr](($y -band 0xFFFF) * 0x10000 + ($x -band 0xFFFF))
                            $answer = [IntPtr]::Zero
                            $sent = [ConfettiVerification.PileWindow]::SendMessageTimeoutW($process.MainWindowHandle, 0x84, [IntPtr]::Zero, $packed, 0x2, 500, [ref] $answer)
                            if ($sent -ne [IntPtr]::Zero) {
                                $code = [int]$answer.ToInt64()
                                $hitTests.Add([pscustomobject]@{ ms = [int]$timer.ElapsedMilliseconds; hwnd = '0x{0:X}' -f $process.MainWindowHandle.ToInt64(); x = $x; y = $y; code = $code; game = $code -ne -1 })
                            }
                        }
                    }
                }
            } catch [System.InvalidOperationException] {}
            if ($timer.Elapsed.TotalSeconds -gt $TimeoutSeconds) {
                $reason = "timed out after $TimeoutSeconds s"
                try { $process.Kill($true) } catch [System.InvalidOperationException] {}
                break
            }
        }
    } finally {
        $null = $process.WaitForExit(10000)
        if ($process.HasExited) { Set-Content -LiteralPath "$log.console.log" -Value ($stdout.Result + $stderr.Result) -Encoding utf8 }
    }
    $clipAfter = Get-ClipCursorText
    $hostAfter = Get-HostLoad
    $resultPath = Join-Path $dir 'result.json'
    $result = if (Test-Path -LiteralPath $resultPath) { Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json -AsHashtable } else { [ordered]@{ status = 'missing' } }
    $body = if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Raw } else { '' }
    $errors = @(($body -split "`n") | Where-Object { $_ -match '^(SCRIPT ERROR|ERROR):' })
    if (-not $reason -and $process.ExitCode -ne 0) { $reason = "exit code $($process.ExitCode)" }
    if (-not $reason -and $result.status -ne 'pass') { $reason = "result status $($result.status)" }
    if (-not $reason -and $errors.Count -gt 0) { $reason = "runtime error: $($errors[0])" }
    if (-not $reason -and $hitTests.Count -eq 0) { $reason = 'no outside hit test ran while the window was up' }
    if (-not $reason -and @($hitTests | Where-Object game).Count -gt 0) { $reason = 'a point inside the window did not answer HTTRANSPARENT, so it is not mouse passthrough' }
    if (-not $reason -and $clipBefore -ne $clipAfter) { $reason = "cursor clip changed ($clipBefore -> $clipAfter)" }
    $transparentSeen = @($styles.Keys | Where-Object { ([Convert]::ToInt64($_.Substring(2), 16) -band 0x20) -ne 0 }).Count -gt 0
    $result.case = $name
    $result.process = [ordered]@{
        runtime_ms = [int]$timer.ElapsedMilliseconds; exit_code = $process.ExitCode
        foreground_samples = $foregroundSamples; foreground_taken = $reason -eq 'took the Windows foreground'
        private_bytes_last_mib = [math]::Round($lastPrivate / 1MB, 1); private_bytes_peak_mib = [math]::Round($peakPrivate / 1MB, 1)
        working_set_last_mib = [math]::Round($lastWorking / 1MB, 1); working_set_peak_mib = [math]::Round($peakWorking / 1MB, 1)
        executable = $windowed
        memory_note = 'Sampled every ~50 ms from outside; "last" is the final sample before exit, after the post-cut idle segment.'
        window_ex_styles = $styles; ws_ex_transparent_seen = $transparentSeen
        passthrough_hit_tests = $hitTests.Count; passthrough_non_transparent_answers = @($hitTests | Where-Object game).Count
        passthrough_hit_codes = @($hitTests | ForEach-Object code | Sort-Object -Unique)
        passthrough_samples = @($hitTests)
        clip_cursor_before = $clipBefore; clip_cursor_after = $clipAfter; runtime_errors = $errors
    }
    $result.host_before = $hostBefore
    $result.host_after = $hostAfter
    $result.runner_status = if ($reason) { 'fail' } else { 'pass' }
    $result.runner_reason = $reason
    $result | ConvertTo-Json -Depth 14 | Set-Content -LiteralPath $resultPath -Encoding utf8
    $color = if ($reason) { 'Red' } else { 'Green' }
    Write-Host ('{0,-12} {1} in {2:N1} s; peak private {3} MiB{4}' -f $name, $result.runner_status, ($timer.ElapsedMilliseconds / 1000),
        $result.process.private_bytes_peak_mib, $(if ($reason) { ": $reason" } else { '' })) -ForegroundColor $color
    $result
}

if (Test-Path -LiteralPath $overrideFile) { throw "override.cfg already exists in $ProjectRoot; refusing to launch a window that may take focus." }
$null = Run-GameProcess -Exe $editor -ArgsList @('--headless', '--audio-driver', 'Dummy', '--path', $ProjectRoot, '--editor', '--import', '--quit') -Log (Join-Path $evidence 'import.log') -TimeoutSeconds 180
$results = [System.Collections.Generic.List[object]]::new()
try {
    Set-Content -LiteralPath $overrideFile -Value "[display]`n`nwindow/size/no_focus=true`nwindow/size/mode=0" -Encoding ascii
    foreach ($count in $Counts) {
        foreach ($preset in $Presets) { $results.Add((Invoke-PileCase $count $preset)) }
    }
} finally {
    Remove-Item -LiteralPath $overrideFile -Force -ErrorAction SilentlyContinue
}

# Both presets must draw the same IDs, before and after the same cut.
$crossPreset = foreach ($count in $Counts) {
    $pair = @($results | Where-Object { $_.settings -and $_.settings.count -eq $count })
    if ($pair.Count -lt 2) { continue }
    $same = (@($pair | ForEach-Object { $_.ids.initial_sha256 } | Sort-Object -Unique).Count -eq 1) -and
        (@($pair | ForEach-Object { $_.ids.after_cut_sha256 } | Sort-Object -Unique).Count -eq 1) -and
        (@($pair | ForEach-Object { $_.ids.taken_sha256 } | Sort-Object -Unique).Count -eq 1)
    [ordered]@{ count = $count; same_ids_across_presets = $same; initial_sha256 = $pair[0].ids.initial_sha256; after_cut_sha256 = $pair[0].ids.after_cut_sha256 }
}
$failed = @($results | Where-Object { $_.runner_status -ne 'pass' }) + @($crossPreset | Where-Object { -not $_.same_ids_across_presets })

$rows = foreach ($r in $results) {
    if (-not $r.segments) { continue }
    foreach ($segment in @('idle-doorway', 'idle-closeup', 'camera-motion', 'cutting', 'idle-doorway-after-cut')) {
        $s = $r.segments[$segment]
        if (-not $s) { continue }
        '| {0} | {1} | {2} | {3:N2} / {4:N2} / {5:N2} | {6:N2} / {7:N2} / {8:N2} | {9:N0} | {10:N0} |' -f $r.case, $segment, $s.frames,
            $s.frame_interval_ms.p95, $s.frame_interval_ms.p99, $s.frame_interval_ms.worst, $s.gpu_ms.p95, $s.gpu_ms.p99, $s.gpu_ms.worst,
            $s.draw_calls.p95, $s.primitives.p95
    }
}
$summary = [ordered]@{
    revision = $revision; working_tree_dirty = $dirty.Count -gt 0; dirty_paths = $dirty; seed = $Seed
    status = if ($failed.Count -eq 0 -and $results.Count -gt 0) { 'pass' } else { 'fail' }
    cross_preset = @($crossPreset)
    cases = @($results | ForEach-Object { [ordered]@{ case = $_.case; status = $_.runner_status; reason = $_.runner_reason; checks = $_.checks; failures = $_.failures } })
    host = [ordered]@{
        cpu = @(Get-CimInstance Win32_Processor | ForEach-Object Name)
        installed_memory_mib = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1MB)
        gpus = @(Get-CimInstance Win32_VideoController | ForEach-Object { '{0} (driver {1})' -f $_.Name, $_.DriverVersion })
        os = (Get-CimInstance Win32_OperatingSystem).Caption
    }
}
$summary | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $evidence 'summary.json') -Encoding utf8
@('| Case | Segment | Frames | Frame interval p95 / p99 / worst ms | GPU p95 / p99 / worst ms | Draw calls p95 | Primitives p95 |',
  '| --- | --- | ---: | --- | --- | ---: | ---: |') + $rows | Set-Content -LiteralPath (Join-Path $evidence 'summary.md') -Encoding utf8
$color = if ($summary.status -eq 'pass') { 'Green' } else { 'Red' }
Write-Host ("{0}: {1} cases. Summary: {2}" -f $summary.status.ToUpperInvariant(), $results.Count, (Join-Path $evidence 'summary.json')) -ForegroundColor $color
if ($summary.status -ne 'pass') { exit 1 }
exit 0
