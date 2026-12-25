# Prepare a new Windows PC to build Confetti Afterparty: Godot 4.6.3 and its export templates.
# Run once: pwsh -NoProfile -File scripts/setup_pc.ps1   Each download is checked against Godot's own list.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$base = 'https://github.com/godotengine/godot/releases/download/4.6.3-stable'
$tools = Join-Path $env:LOCALAPPDATA 'ConfettiBuildTools'
$templates = Join-Path $env:APPDATA 'Godot/export_templates/4.6.3.stable'
$work = Join-Path ([IO.Path]::GetTempPath()) "confetti-setup-$([guid]::NewGuid())"
New-Item -ItemType Directory -Force $tools, $templates, $work | Out-Null
try {
    $sums = (Invoke-WebRequest "$base/SHA512-SUMS.txt").Content
    if ($sums -is [byte[]]) { $sums = [Text.Encoding]::UTF8.GetString($sums) }
    function Get-Checked($name) {
        $file = Join-Path $work $name
        Invoke-WebRequest "$base/$name" -OutFile $file
        $line = $sums -split "`n" | Where-Object { $_.Trim().EndsWith(" $name") } | Select-Object -First 1
        if (-not $line -or $line.Trim().Split(' ')[0] -ne (Get-FileHash $file -Algorithm SHA512).Hash) { throw "$name does not match Godot's checksum" }
        $file
    }
    if (-not (Test-Path "$tools/Godot_v4.6.3-stable_win64_console.exe")) {
        Expand-Archive (Get-Checked 'Godot_v4.6.3-stable_win64.exe.zip') $tools -Force
    }
    if (-not (Test-Path "$templates/windows_release_x86_64.exe")) {
        $zip = [IO.Compression.ZipFile]::OpenRead((Get-Checked 'Godot_v4.6.3-stable_export_templates.tpz'))
        try {
            foreach ($e in $zip.Entries | Where-Object Name -match '^(windows_(debug|release)_x86_64|version\.txt)') {
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $templates $e.Name), $true)
            }
        } finally { $zip.Dispose() }
    }
    "Ready. Godot is in $tools"
} finally { Remove-Item $work -Recurse -Force }
