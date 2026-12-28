# Query the existing -Changed map without starting Godot. One JSON array per path.
. "$PSScriptRoot/verify-focused.ps1" -List 6>$null
foreach ($path in (ConvertFrom-Json -InputObject ([Console]::In.ReadToEnd()))) {
    $names = Get-FocusedPathCases $path
    # Unmapped game files and shared infrastructure can expand to 'all'.
    if ($names.Count -eq $Cases.Count) { $names = @() }
    ConvertTo-Json -Compress -InputObject @(
        foreach ($name in $names) {
            $name.Replace('-', '_')
            [IO.Path]::GetFileNameWithoutExtension($Cases[$name].Script)
        }
    )
}
