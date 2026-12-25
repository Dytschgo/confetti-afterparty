<#
.SYNOPSIS
Opt-in benchmark of the recipe 4 fan-settlement frame (verify/focused/packed_chokepoint_native.gd).

.DESCRIPTION
Default: headless rehearsal only. Every case runs the unchanged 43-check chokepoint proof through
the real main scene with one frame per fixed fan tick, under --headless and Dummy audio, plus
fault checks for the gates. Nothing is drawn, nothing is audible, and no GPU number is produced.

-Native launches one visible window per preset (Normal 1920x1080, Low 1280x720) from the GUI
Godot build: no focus, mouse passthrough, Dummy audio, vsync off. The runner kills a case that
takes the Windows foreground, samples memory and the window style from outside, hit-tests for
passthrough without sending input, and checks the cursor clip. It never moves the pointer.
override.cfg is written for the native cases only and removed in a finally block.

Every case uses its own --save-dir under the evidence folder. The runner fails if the default
player shift changes or a case save holds anything but the proof's two child directories.

-Package runs the same harness inside an exact exported Windows release instead of the source
project. Release templates ignore --script, so the runner copies the candidate byte for byte into
the evidence folder and writes an override.cfg beside the copy. The override selects the harness
class as the main loop and an empty entry scene as the main scene. Every packaged launch is
headless with Dummy audio and its own --log-file, unless -Native is also given. The copy and its
override are removed in a finally block. The candidate itself is never launched or modified.

.EXAMPLE
pwsh -NoProfile -File ./scripts/verify-packed-chokepoint-native.ps1
.EXAMPLE
pwsh -NoProfile -File ./scripts/verify-packed-chokepoint-native.ps1 -Native -Presets normal
.EXAMPLE
pwsh -NoProfile -File ./scripts/verify-packed-chokepoint-native.ps1 -Package evidence/verify-<id>/candidate/ConfettiAfterparty.exe
#>
[CmdletBinding()]
param(
    [switch] $Native,
    [string] $Godot,
    [ValidateSet('normal', 'low')] [string[]] $Presets = @('normal', 'low'),
    [int] $TimeoutSeconds = 300,
    [switch] $SkipFaults,
    # Exact exported release to benchmark instead of the source project. See .DESCRIPTION.
    [string] $Package,
    # Optional expected SHA-256 of -Package, for example from verify.ps1's verification.json.
    [string] $PackageSha256
)

. "$PSScriptRoot/common.ps1"
$Harness = 'res://verify/focused/packed_chokepoint_native.gd'
$Proof = 'res://verify/focused/packed_chokepoint.gd'
$ExpectedProofChecks = 43
# Documented replay hashes for seed 4819 (docs/packed-pile.md, recipe 4).
$ExpectedSettled = '819ba08ae4caf6128ec3844b17f8c287b144bbe7309235e70d253e68d4e53536'
$ExpectedPaid = '9c37f4de1fa361aca4d123784ec765f0225fc00887f14d940a0d472cb603ddca'
$AllowedSaveChildren = @('packed-chokepoint-proof-v1', 'packed-trial-v1')
# Packaged entry: the harness's class_name and its empty main scene.
$EntryClass = 'PackedChokepointNativeBenchmark'
$EntryScene = 'res://verify/focused/packed_chokepoint_native_entry.tscn'

if ($Native -and -not [Environment]::UserInteractive) { throw 'The native chokepoint benchmark needs an interactive Windows desktop session.' }
$packageSource = $null; $packageHash = $null
if ($Package) {
    $packageSource = (Resolve-Path -LiteralPath $Package).Path
    $packageHash = (Get-FileHash -LiteralPath $packageSource -Algorithm SHA256).Hash
    if ($PackageSha256 -and $packageHash -ne $PackageSha256.ToUpperInvariant()) { throw "Package SHA-256 $packageHash does not match $PackageSha256" }
    $editor = $null
} else {
    $editor = Get-GameTool $Godot
}
$windowed = $null
if ($Native -and -not $Package) {
    # The *_console.exe build starts the GUI build as a child. Watch the process that draws.
    $windowed = $editor -replace '_console\.exe$', '.exe'
    if ($windowed -eq $editor -or -not (Test-Path -LiteralPath $windowed)) { throw "Need the GUI Godot build next to $editor" }
}
$label = 'packed-chokepoint-' + $(if ($Package) { 'package-' } else { '' }) + $(if ($Native) { 'native' } else { 'rehearsal' })
$evidence = New-Evidence $label
$revision = git -C $ProjectRoot rev-parse HEAD
$dirty = @(git -C $ProjectRoot status --porcelain --untracked-files=normal)
$overrideFile = Join-Path $ProjectRoot 'override.cfg'
# Every launch goes through $launchExe in $launchDir. Source: the console editor on the project.
$launchExe = $editor; $launchDir = $ProjectRoot; $launchBase = @('--path', $ProjectRoot)
$packageExe = $null; $packageOverride = $null
if ($Package) {
    # A byte-identical copy in the evidence folder: the override beside it never reaches the candidate.
    $packageDir = (New-Item -ItemType Directory -Path (Join-Path $evidence 'package')).FullName
    $packageExe = Join-Path $packageDir 'ConfettiAfterparty.exe'
    $packageOverride = Join-Path $packageDir 'override.cfg'
    Copy-Item -LiteralPath $packageSource -Destination $packageExe
    if ((Get-FileHash -LiteralPath $packageExe -Algorithm SHA256).Hash -ne $packageHash) { throw 'Package copy hash differs.' }
    $launchExe = $packageExe; $launchDir = $packageDir; $launchBase = @()
    if ($Native) { $windowed = $packageExe }
}
Write-Host "Packed chokepoint $(if ($Package) { 'PACKAGE ' })$(if ($Native) { 'NATIVE' } else { 'headless rehearsal' }) evidence: $evidence"

# Packaged entry override. 'entry' runs the benchmark; 'main' keeps the live game's main scene (a fault).
function Set-PackageOverride([ValidateSet('none', 'entry', 'main')] [string] $Kind, [switch] $Window) {
    if ($Kind -eq 'none') { Remove-Item -LiteralPath $packageOverride -Force -ErrorAction SilentlyContinue; return }
    $scene = if ($Kind -eq 'entry') { $EntryScene } else { 'res://main.tscn' }
    $lines = @('[application]', '', "run/main_loop_type=`"$EntryClass`"", "run/main_scene=`"$scene`"")
    if ($Window) { $lines += @('', '[display]', '', 'window/size/no_focus=true', 'window/size/mode=0') }
    Set-Content -LiteralPath $packageOverride -Value ($lines -join "`n") -Encoding ascii
}

function Get-PlayerSaveState {
    $userData = Join-Path $env:APPDATA 'Godot/app_userdata/Confetti Afterparty/shift-v2'
    if (-not (Test-Path -LiteralPath $userData)) { return 'absent' }
    @(Get-ChildItem -LiteralPath $userData -Recurse -File | Sort-Object FullName | ForEach-Object {
        '{0} {1}' -f $_.FullName, (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash
    }) -join "`n"
}

# Headless process with a timeout. Returns its exit code and combined output; never throws on exit code.
# Packaged launches also keep a separate engine log, so user:// logs are never written.
function Invoke-Headless([string[]] $ArgsList, [string] $Log, [int] $Timeout) {
    $info = [System.Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $launchExe
    $info.WorkingDirectory = $launchDir
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $engineLog = if ($Package) { @('--log-file', ($Log -replace '\.log$', '.engine.log')) } else { @() }
    foreach ($arg in @('--headless', '--audio-driver', 'Dummy') + $engineLog + $launchBase + $ArgsList) { $info.ArgumentList.Add($arg) }
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    $process = [System.Diagnostics.Process]::Start($info)
    $stdout = $process.StandardOutput.ReadToEndAsync()
    $stderr = $process.StandardError.ReadToEndAsync()
    $peak = 0L
    $timedOut = $false
    while (-not $process.WaitForExit(100)) {
        try { $process.Refresh(); $peak = [math]::Max($peak, $process.PeakWorkingSet64) } catch [System.InvalidOperationException] {}
        if ($timer.Elapsed.TotalSeconds -gt $Timeout) {
            $timedOut = $true
            try { $process.Kill($true) } catch [System.InvalidOperationException] {}
            $null = $process.WaitForExit(5000)
            break
        }
    }
    $process.WaitForExit()
    $body = $stdout.Result + $stderr.Result
    Set-Content -LiteralPath $Log -Value $body -Encoding utf8
    [pscustomobject]@{ exit_code = $process.ExitCode; timed_out = $timedOut; runtime_ms = [int]$timer.ElapsedMilliseconds
        peak_working_set_mib = [math]::Round($peak / 1MB, 1); body = $body }
}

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

function Test-SaveIsolation([string] $SaveDir) {
    if (-not (Test-Path -LiteralPath $SaveDir)) { return 'save directory missing' }
    $children = @(Get-ChildItem -LiteralPath $SaveDir -Force | ForEach-Object Name)
    $stray = @($children | Where-Object { $_ -notin $AllowedSaveChildren })
    if ($stray.Count -gt 0) { return "unexpected save entries: $($stray -join ', ')" }
    if ('packed-chokepoint-proof-v1' -notin $children) { return 'proof save directory missing' }
    $null
}

$playerBefore = Get-PlayerSaveState
if ($Native -and -not $Package -and (Test-Path -LiteralPath $overrideFile)) { throw "override.cfg already exists in $ProjectRoot; refusing to launch a window that may take focus." }
if (-not $Package) {
    $import = Invoke-Headless @('--editor', '--import', '--quit') (Join-Path $evidence 'import.log') 180
    if ($import.exit_code -ne 0) { throw "Import failed. Log: $(Join-Path $evidence 'import.log')" }
}

# Fault checks: every gate refuses in a headless, silent process. None of these draws or plays audio.
$faults = [System.Collections.Generic.List[object]]::new()
$cases = [System.Collections.Generic.List[object]]::new()
try {
    if (-not $SkipFaults) {
        $faultDir = (New-Item -ItemType Directory -Path (Join-Path $evidence 'faults')).FullName
        $reused = Join-Path $faultDir 'reused-save'
        New-Item -ItemType Directory -Path (Join-Path $reused 'packed-chokepoint-proof-v1') -Force | Out-Null
        $gate = 'FAIL: headless Dummy, explicit opt-in and fresh experiment save'
        # Package faults run the exact export. Its entry needs the override; --script is never used there.
        $packageFaults = @(
            @{ name = 'package-default-rejects-native-flag'; override = 'none'; expect = 'is reserved for res://verify/focused/packed_chokepoint_native.gd'; exit = 2
                args = @('--', '--packed-chokepoint-proof', '--packed-chokepoint-native', "--save-dir=$faultDir/game-save")
                about = 'without the runner override the exact package starts main.tscn, which refuses the native flag' },
            @{ name = 'package-entry-rejects-live-main-scene'; override = 'main'; expect = 'is not the benchmark entry'; exit = 1
                args = @('--', '--packed-chokepoint-proof', '--packed-chokepoint-native', '--rehearsal', '--preset=normal', "--out=$faultDir/live", "--save-dir=$faultDir/live/save")
                about = 'an override that selects the harness but keeps main.tscn as the main scene is refused' },
            @{ name = 'package-entry-requires-native-flag'; override = 'entry'; expect = $gate; exit = 1
                args = @('--', '--packed-chokepoint-proof', '--rehearsal', '--preset=normal', "--out=$faultDir/no-flag", "--save-dir=$faultDir/no-flag/save")
                about = 'the packaged entry requires --packed-chokepoint-native' },
            @{ name = 'package-entry-rejects-window-flag-headless'; override = 'entry'; expect = "needs the runner's no-focus override.cfg"; exit = 1
                args = @('--', '--packed-chokepoint-proof', '--packed-chokepoint-native', '--native-window', '--preset=normal', "--out=$faultDir/mode", "--save-dir=$faultDir/mode/save")
                about = '--native-window on a headless display without the no-focus override fails instead of silently rehearsing' },
            @{ name = 'package-entry-requires-preset'; override = 'entry'; expect = $gate; exit = 1
                args = @('--', '--packed-chokepoint-proof', '--packed-chokepoint-native', '--rehearsal', "--out=$faultDir/preset", "--save-dir=$faultDir/preset/save")
                about = 'a missing --preset is refused' },
            @{ name = 'package-entry-requires-fresh-save'; override = 'entry'; expect = $gate; exit = 1
                args = @('--', '--packed-chokepoint-proof', '--packed-chokepoint-native', '--rehearsal', '--preset=normal', "--out=$faultDir/reused", "--save-dir=$reused")
                about = 'an existing proof save directory is refused' }
        )
        $faultCases = if ($Package) { $packageFaults } else { @(
            @{ name = 'game-rejects-native-flag'; expect = 'is reserved for res://verify/focused/packed_chokepoint_native.gd'; exit = 2
                args = @('--', '--packed-chokepoint-proof', '--packed-chokepoint-native', "--save-dir=$faultDir/game-save")
                about = 'the main scene, started directly, refuses the native flag even with the proof flag and a separate save' },
            @{ name = 'proof-rejects-native-flag'; expect = 'FAIL: headless Dummy, explicit opt-in and fresh experiment save'; exit = 1
                args = @('--script', $Proof, '--', '--packed-chokepoint-proof', '--packed-chokepoint-native', "--save-dir=$faultDir/proof-save")
                about = 'the headless proof does not accept the native flag, so it cannot be promoted by an argument' },
            @{ name = 'harness-requires-native-flag'; expect = 'FAIL: headless Dummy, explicit opt-in and fresh experiment save'; exit = 1
                args = @('--script', $Harness, '--', '--packed-chokepoint-proof', '--rehearsal', '--preset=normal', "--out=$faultDir/no-flag", "--save-dir=$faultDir/no-flag/save")
                about = 'the benchmark harness requires --packed-chokepoint-native' },
            @{ name = 'harness-rejects-window-flag-headless'; expect = 'FAIL: headless Dummy, explicit opt-in and fresh experiment save'; exit = 1
                args = @('--script', $Harness, '--', '--packed-chokepoint-proof', '--packed-chokepoint-native', '--native-window', '--preset=normal', "--out=$faultDir/mode", "--save-dir=$faultDir/mode/save")
                about = '--native-window on a headless display fails instead of silently rehearsing' },
            @{ name = 'harness-requires-preset'; expect = 'FAIL: headless Dummy, explicit opt-in and fresh experiment save'; exit = 1
                args = @('--script', $Harness, '--', '--packed-chokepoint-proof', '--packed-chokepoint-native', '--rehearsal', "--out=$faultDir/preset", "--save-dir=$faultDir/preset/save")
                about = 'a missing --preset is refused' },
            @{ name = 'harness-requires-fresh-save'; expect = 'FAIL: headless Dummy, explicit opt-in and fresh experiment save'; exit = 1
                args = @('--script', $Harness, '--', '--packed-chokepoint-proof', '--packed-chokepoint-native', '--rehearsal', '--preset=normal', "--out=$faultDir/reused", "--save-dir=$reused")
                about = 'an existing proof save directory is refused' }
        ) }
        foreach ($fault in $faultCases) {
            if ($Package) { Set-PackageOverride $fault.override }
            $run = Invoke-Headless $fault.args (Join-Path $faultDir "$($fault.name).log") $(if ($Package) { 60 } else { 120 })
            $ok = -not $run.timed_out -and $run.exit_code -eq $fault.exit -and $run.body.Contains($fault.expect) -and $run.body -notmatch 'FOCUSED packed-chokepoint(-native)? PASS'
            $faults.Add([ordered]@{ name = $fault.name; status = if ($ok) { 'pass' } else { 'fail' }; exit_code = $run.exit_code; override = $fault.override
                expected_exit = $fault.exit; expected_text = $fault.expect; about = $fault.about; runtime_ms = $run.runtime_ms })
            Write-Host ('fault {0,-38} {1}' -f $fault.name, $(if ($ok) { 'refused as expected' } else { "UNEXPECTED (exit $($run.exit_code))" })) -ForegroundColor $(if ($ok) { 'Green' } else { 'Red' })
        }
    }

    if ($Package) { Set-PackageOverride 'entry' -Window:$Native }
    elseif ($Native) { Set-Content -LiteralPath $overrideFile -Value "[display]`n`nwindow/size/no_focus=true`nwindow/size/mode=0" -Encoding ascii }
    foreach ($preset in $Presets) {
        $resolution = if ($preset -eq 'low') { '1280x720' } else { '1920x1080' }
        $dir = (New-Item -ItemType Directory -Path (Join-Path $evidence $preset)).FullName
        $out = $dir -replace '\\', '/'
        $log = Join-Path $dir 'godot.log'
        $user = @('--packed-chokepoint-proof', '--packed-chokepoint-native', "--preset=$preset", "--out=$out", "--save-dir=$out/save")
        # The package selects the harness through its override; the source project through --script.
        $entry = @(if ($Package) { '--' } else { '--script', $Harness, '--' })
        if ($Native) {
            $argsList = @('--audio-driver', 'Dummy') + $launchBase + @('--resolution', $resolution, '--log-file', $log) + $entry +
                $user + @('--native-window', "--render=$resolution")
            $run = Invoke-NativeWindow $argsList $dir $log
        } else {
            $run = Invoke-Headless ($entry + $user + @('--rehearsal')) $log $TimeoutSeconds
        }
        $resultPath = Join-Path $dir 'result.json'
        $result = if (Test-Path -LiteralPath $resultPath) { Get-Content -LiteralPath $resultPath -Raw | ConvertFrom-Json -AsHashtable } else { @{ status = 'missing' } }
        $errors = @(($run.body -split "`n") | Where-Object { $_ -match '^(SCRIPT ERROR|ERROR):' })
        $reason = $run.reason
        if (-not $reason -and $run.timed_out) { $reason = 'timed out' }
        if (-not $reason -and $run.exit_code -ne 0) { $reason = "exit code $($run.exit_code)" }
        if (-not $reason -and $result.status -ne 'pass') { $reason = "result status $($result.status)" }
        if (-not $reason -and $result.gameplay.proof_checks -ne $ExpectedProofChecks) { $reason = "proof ran $($result.gameplay.proof_checks) checks, expected $ExpectedProofChecks" }
        if (-not $reason -and $errors.Count -gt 0) { $reason = "runtime error: $($errors[0])" }
        if (-not $reason -and $Package -and -not ($result.runtime.exported -and $result.runtime.entry_scene -eq $EntryScene -and $result.runtime.main_loop_type -eq $EntryClass)) {
            $reason = 'harness did not run as the exported package entry'
        }
        $measured = @($result.performance.replays | Where-Object { $_.measured })
        if (-not $reason -and ($measured.Count -ne 1 -or $measured[0].settlement.tick -ne $result.gameplay.replays[0].ticks)) {
            $reason = 'measured settlement tick does not match the proof tick'
        }
        if (-not $reason) { $reason = Test-SaveIsolation (Join-Path $dir 'save') }
        $receipt = [ordered]@{ case = $preset; resolution = $(if ($Native) { $resolution } else { 'headless' }); status = if ($reason) { 'fail' } else { 'pass' }
            reason = $reason; exit_code = $run.exit_code; runtime_ms = $run.runtime_ms; result = $resultPath
            proof_checks = $result.gameplay.proof_checks; proof_failures = $result.gameplay.proof_failures
            native_checks = $result.native_checks.count; native_failures = $result.native_checks.failures
            settled_sha256 = $result.ids.settled_sha256; paid_sha256 = $result.ids.paid_sha256
            settlement = if ($measured.Count -eq 1) { $measured[0].settlement } else { $null }
            process = if ($Native) { $run.window } else { [ordered]@{ peak_working_set_mib = $run.peak_working_set_mib } } }
        $cases.Add($receipt)
        Write-Host ('{0,-7} {1} in {2:N1} s: {3}/{4} proof checks, {5} native checks{6}' -f $preset, $receipt.status, ($run.runtime_ms / 1000),
            ($receipt.proof_checks - $receipt.proof_failures), $ExpectedProofChecks, $receipt.native_checks, $(if ($reason) { ": $reason" } else { '' })) -ForegroundColor $(if ($reason) { 'Red' } else { 'Green' })
    }
} finally {
    if ($Native -and -not $Package) { Remove-Item -LiteralPath $overrideFile -Force -ErrorAction SilentlyContinue }
    if ($Package) {
        foreach ($temporaryFile in @($packageOverride, $packageExe)) {
            if (Test-Path -LiteralPath $temporaryFile) { Remove-Item -LiteralPath $temporaryFile -Force -ErrorAction Continue }
        }
    }
}

$hashes = [ordered]@{
    settled = @($cases | ForEach-Object settled_sha256 | Sort-Object -Unique)
    paid = @($cases | ForEach-Object paid_sha256 | Sort-Object -Unique)
}
$hashesOk = $hashes.settled.Count -eq 1 -and $hashes.settled[0] -eq $ExpectedSettled -and $hashes.paid.Count -eq 1 -and $hashes.paid[0] -eq $ExpectedPaid
$playerAfter = Get-PlayerSaveState
$overrideLeft = (Test-Path -LiteralPath $overrideFile) -or ($Package -and ((Test-Path -LiteralPath $packageOverride) -or (Test-Path -LiteralPath $packageExe)))
$failed = @($cases | Where-Object status -ne 'pass').Count + @($faults | Where-Object status -ne 'pass').Count +
    [int](-not $hashesOk) + [int]($playerBefore -ne $playerAfter) + [int]$overrideLeft
$summary = [ordered]@{
    schema = 'confetti.packed-chokepoint-native-receipt/1'
    mode = if ($Native) { 'native' } else { 'headless-rehearsal' }
    gpu_evidence = if ($Native) { 'see each case result.json performance block' } else { 'none: headless dummy rasterizer, nothing drawn' }
    revision = $revision; working_tree_dirty = $dirty.Count -gt 0; dirty_paths = $dirty
    godot = if ($Package) { $null } else { [ordered]@{ console = $editor; console_sha256 = (Get-FileHash -LiteralPath $editor -Algorithm SHA256).Hash
        gui = $windowed; gui_sha256 = if ($windowed) { (Get-FileHash -LiteralPath $windowed -Algorithm SHA256).Hash } else { $null } } }
    package = if ($Package) { [ordered]@{ candidate = $packageSource; sha256 = $packageHash; expected_sha256 = $PackageSha256
        entry = "override.cfg beside a byte-identical copy: application/run/main_loop_type=$EntryClass, run/main_scene=$EntryScene"
        script_argument_used = $false; copy_and_override_removed = -not $overrideLeft } } else { $null }
    status = if ($failed -eq 0 -and $cases.Count -gt 0) { 'pass' } else { 'fail' }
    cases = @($cases); faults = @($faults)
    replay_hashes = [ordered]@{ match_documented = $hashesOk; settled = $hashes.settled; paid = $hashes.paid }
    isolation = [ordered]@{ player_save_unchanged = $playerBefore -eq $playerAfter; override_cfg_removed = -not $overrideLeft
        save_children_allowed = $AllowedSaveChildren }
    host = [ordered]@{ cpu = @(Get-CimInstance Win32_Processor | ForEach-Object Name)
        gpus = @(Get-CimInstance Win32_VideoController | ForEach-Object { '{0} (driver {1})' -f $_.Name, $_.DriverVersion })
        os = (Get-CimInstance Win32_OperatingSystem).Caption }
    reproduce = "pwsh -NoProfile -File ./scripts/verify-packed-chokepoint-native.ps1$(if ($Native) { ' -Native' })$(if ($Package) { " -Package $packageSource -PackageSha256 $packageHash" }) -Presets $($Presets -join ',')"
}
$summary | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $evidence 'summary.json') -Encoding utf8
Write-Host ("{0}: {1} cases, {2} fault checks, replay hashes {3}. Receipt: {4}" -f $summary.status.ToUpperInvariant(), $cases.Count, $faults.Count,
    $(if ($hashesOk) { 'match docs' } else { 'MISMATCH' }), (Join-Path $evidence 'summary.json')) -ForegroundColor $(if ($summary.status -eq 'pass') { 'Green' } else { 'Red' })
if ($summary.status -ne 'pass') { exit 1 }
exit 0
