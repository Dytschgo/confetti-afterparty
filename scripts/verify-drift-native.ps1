[CmdletBinding()]
param(
    [string] $Godot,
    [int] $Seed = 4819,
    [switch] $DenseEdge,
    [switch] $Tour,
    [switch] $Train,
    [string] $Package,
    [switch] $Native,
    [ValidateRange(15,300)] [int] $TimeoutSeconds = 90
)
. "$PSScriptRoot/common.ps1"
if ($Train) {
    if (-not $Native) { throw 'Train requires the muted native runner' }
    $Tour = $true
}
$editor = Get-GameTool $Godot
$launchDir = $ProjectRoot
$overrideFile = Join-Path $ProjectRoot 'override.cfg'
if (Test-Path -LiteralPath $overrideFile) { throw 'Existing override.cfg, refusing to start.' }
if ($Native) {
    $windowed = $editor -replace '_console\.exe$', '.exe'
    if (-not [Environment]::UserInteractive -or $windowed -eq $editor -or -not (Test-Path -LiteralPath $windowed)) {
        throw 'Native capture requires an interactive desktop and the Godot GUI executable.'
    }
}
$mode = if ($Native) { 'native' } else { 'rehearsal' }
$evidence = New-Evidence "$(if ($Train) { 'train' } elseif ($Tour) { 'tour' } else { 'drift' })-$mode"
Write-Host "Drift evidence: $evidence"
if ($Package) {
    if (-not $Tour) { throw 'Package replay is available only for Grand Tour.' }
    $launchDir = $evidence
    $overrideFile = Join-Path $launchDir 'override.cfg'
    $windowed = Join-Path $launchDir 'TourCheck.exe'
    Copy-Item -LiteralPath $Package -Destination $windowed
    $hash = (Get-FileHash -LiteralPath $Package).Hash
    if ((Get-FileHash -LiteralPath $windowed).Hash -ne $hash) { throw 'Copy mismatch' }
    $hash | Set-Content (Join-Path $evidence 'sha256.txt')
    $editor = $windowed
}

# Same Win32 isolation checks as verify-packed-chokepoint-native.ps1.
if ($Native -and -not ('ConfettiVerification.ChokepointWindow' -as [type])) {
    Add-Type -Namespace ConfettiVerification -Name ChokepointWindow -MemberDefinition @'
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
    $rect = [ConfettiVerification.ChokepointWindow+Rect]::new()
    $null = [ConfettiVerification.ChokepointWindow]::GetClipCursor([ref] $rect)
    '{0},{1},{2},{3}' -f $rect.Left, $rect.Top, $rect.Right, $rect.Bottom
}

# Visible, no-focus, passthrough case. Same watchdog as scripts/verify-packed-pile-native.ps1.
function Invoke-NativeWindow([string[]] $ArgsList, [string] $Dir, [string] $Log) {
    $clipBefore = Get-ClipCursorText
    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $windowed
    $info.WorkingDirectory = $launchDir
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $false
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    foreach ($arg in $ArgsList) { $info.ArgumentList.Add($arg) }
    $null = Get-GameForegroundProcess
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $process = [System.Diagnostics.Process]::Start($info)
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    $samples = 0; $peakPrivate = 0L; $peakWorking = 0L
    $styles = @{}
    $hitTests = [System.Collections.Generic.List[object]]::new()
    $readyFile = Join-Path $Dir 'window-ready'
    $closingFile = Join-Path $Dir 'window-closing'
    $reason = $null
    try {
        while (-not $process.HasExited) {
            $samples++
            if ((Get-GameForegroundProcess) -eq $process.Id) {
                $reason = 'took the Windows foreground'
                try { $process.Kill($true) } catch [System.InvalidOperationException] {}
                break
            }
            if ($process.WaitForExit(50)) { break }
            $process.Refresh()
            try {
                $peakPrivate = [math]::Max($peakPrivate, $process.PrivateMemorySize64)
                $peakWorking = [math]::Max($peakWorking, $process.PeakWorkingSet64)
                if ($process.MainWindowHandle -ne [IntPtr]::Zero) {
                    $style = [ConfettiVerification.ChokepointWindow]::GetWindowLongPtrW($process.MainWindowHandle, -20).ToInt64()
                    $styles['0x{0:X}' -f $style] = 1 + [int]$styles['0x{0:X}' -f $style]
                    # WM_NCHITTEST: a passthrough window answers HTTRANSPARENT (-1). No input is sent.
                    if ((Test-Path -LiteralPath $readyFile) -and -not (Test-Path -LiteralPath $closingFile) -and $hitTests.Count -lt 40 -and ($samples % 5) -eq 0) {
                        $rect = [ConfettiVerification.ChokepointWindow+Rect]::new()
                        $null = [ConfettiVerification.ChokepointWindow]::GetWindowRect($process.MainWindowHandle, [ref] $rect)
                        $x = [int](($rect.Left + $rect.Right) / 2); $y = [int](($rect.Top + $rect.Bottom) / 2)
                        $answer = [IntPtr]::Zero
                        $sent = [ConfettiVerification.ChokepointWindow]::SendMessageTimeoutW($process.MainWindowHandle, 0x84, [IntPtr]::Zero,
                            [IntPtr](($y -band 0xFFFF) * 0x10000 + ($x -band 0xFFFF)), 0x2, 500, [ref] $answer)
                        if ($sent -ne [IntPtr]::Zero) { $hitTests.Add([int]$answer.ToInt64()) }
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
        if ($process.HasExited) { Set-Content -LiteralPath "$Log.console.log" -Value ($stdout.Result + $stderr.Result) -Encoding utf8 }
    }
    $clipAfter = Get-ClipCursorText
    if (-not $reason -and $hitTests.Count -eq 0) { $reason = 'no outside hit test ran while the window was up' }
    if (-not $reason -and @($hitTests | Where-Object { $_ -ne -1 }).Count -gt 0) { $reason = 'a point inside the window did not answer HTTRANSPARENT' }
    if (-not $reason -and $clipBefore -ne $clipAfter) { $reason = "cursor clip changed ($clipBefore -> $clipAfter)" }
    $body = if (Test-Path -LiteralPath $Log) { Get-Content -LiteralPath $Log -Raw } else { '' }
    [pscustomobject]@{ exit_code = $(if ($process.HasExited) { $process.ExitCode } else { -1 }); timed_out = $reason -like 'timed out*'
        runtime_ms = [int]$timer.ElapsedMilliseconds; body = $body; reason = $reason
        window = [ordered]@{ executable = $windowed; foreground_samples = $samples; foreground_taken = $reason -eq 'took the Windows foreground'
            private_bytes_peak_mib = [math]::Round($peakPrivate / 1MB, 1); working_set_peak_mib = [math]::Round($peakWorking / 1MB, 1)
            memory_note = 'Sampled every ~50 ms from outside the process.'
            window_ex_styles = $styles; passthrough_hit_tests = $hitTests.Count; passthrough_hit_codes = @($hitTests | Sort-Object -Unique)
            clip_cursor_before = $clipBefore; clip_cursor_after = $clipAfter } }
}


$results = @{}
$ownsOverride = $false
try {
    if ($Native -or $Package) {
        $cfg = [IO.File]::Open($overrideFile, 'CreateNew', 'Write', 'None')
        $ownsOverride = $true
        $config = "[display]`n`nwindow/size/no_focus=true`nwindow/size/mode=0`n"
        if ($Package) {
            $config += @'
[application]
run/main_loop_type="GrandTourReplay"
run/main_scene="res://verify/focused/packed_chokepoint_native_entry.tscn"
'@
        }
        try { $cfg.Write([Text.Encoding]::ASCII.GetBytes($config)) }
        finally { $cfg.Dispose() }
    }
    foreach ($preset in @('normal','low')) {
        $dir = (New-Item -ItemType Directory -Path (Join-Path $evidence $preset)).FullName
        $log = Join-Path $dir 'godot.log'
        $resolution = if ($preset -eq 'normal') { '1920x1080' } else { '1280x720' }
        $options = @('--audio-driver','Dummy','--path',$ProjectRoot,'--script','res://verify/focused/drift_native.gd',
            '--',"--seed=$Seed","--out=$($dir -replace '\\','/')")
        if ($Tour) { $options[5] = "res://verify/focused/tour_scenes.gd" }
        if ($Package) { $options = @('--audio-driver','Dummy','--','--packaged-tour',"--out=$($dir -replace '\\','/')") }
        if ($Train) { $options += '--train' }
        if ($DenseEdge) { $options += '--dense-edge' }
        if ($preset -eq 'low') { $options += '--low' }
        if ($Native) {
            $argsList = @('--resolution',$resolution,'--log-file',$log) + $options + '--native-window'
            $run = Invoke-NativeWindow $argsList $dir $log
            $run.window | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $dir 'window.json')
            if ($run.reason -or $run.exit_code -ne 0 -or $run.body -match '(?m)^(SCRIPT ERROR|ERROR):') {
                throw "Window failed $($run.reason), exit $($run.exit_code). See $log"
            }
        } else {
            $argsList = @('--headless','--fixed-fps','60') + $options + '--rehearsal'
            $run = Run-GameProcess -Exe $editor -ArgsList $argsList -WorkingDirectory $launchDir -Log $log -TimeoutSeconds $TimeoutSeconds
        }
        $result = Get-Content (Join-Path $dir 'result.json') -Raw | ConvertFrom-Json -AsHashtable
        if ($Train) {
            if (!$result.pass -or (Get-Content $log -Raw) -notmatch 'TRAIN PASS') { throw "Train failed in $dir" }
            $results[$preset] = $result
            continue
        }
        if ($Tour) {
            if ($result.Count -ne 9 -or (Get-Content $log -Raw) -notmatch 'TOUR SCENES PASS') { throw "Tour failed in $dir" }
            $results[$preset] = $result
            continue
        }
        $snaps = if (-not $Native) { 0 } elseif ($preset -eq 'normal') { 15 } else { 6 }
        if ($result.status -ne 'pass' -or $result.mode -ne $mode -or $result.preset -ne $preset -or
            $result.seed -ne $Seed -or $result.edge -ne $DenseEdge.IsPresent -or $result.captures.Count -ne $snaps -or
            $result.stages.Count -ne 3 -or $result.stages.after.removed -lt 1) { throw "Bad receipt in $dir" }
        $results[$preset] = $result.stages
        # Preset-specific image hashes stay in each result.json. Compare only the simulation.
        foreach ($stage in $results[$preset].Values) { $null = $stage.Remove('front_sha256') }
        Write-Host "$preset passed $($result.checks) checks in $($run.runtime_ms) ms. Removed $($result.stages.after.removed) of $($result.initial)."
    }
} finally {
    if ($ownsOverride) { Remove-Item -LiteralPath $overrideFile -Force }
    if ($Package) { Remove-Item -LiteralPath $windowed -Force }
}
if ($Train) {
    $results | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $evidence 'summary.json')
    Write-Host 'Train motion measured in both presets.'
    return
}
if ($Tour) {
    for ($i=0; $i -lt 9; $i++) {
        if ($results.normal[$i].taken -ne $results.low[$i].taken) { throw "Tour preset mismatch $i" }
    }
    $results | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $evidence 'summary.json')
    Write-Host 'Nine tour rooms passed in both presets.'
    return
}
foreach ($stage in @('before','partial','after')) {
    foreach ($key in $results.normal[$stage].Keys) {
        if ($results.normal[$stage][$key] -ne $results.low[$stage][$key]) { throw "Preset mismatch at $stage $key" }
    }
}
[ordered]@{ status='pass'; revision=(git -C $ProjectRoot rev-parse HEAD); dirty=@(git -C $ProjectRoot status --short)
    seed=$Seed; edge=$DenseEdge.IsPresent; mode=$mode; matching_stages=$results.normal
} | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $evidence 'summary.json')
