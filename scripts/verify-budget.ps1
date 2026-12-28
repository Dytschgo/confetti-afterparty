param([string] $Runner, [int] $CpuPercent, [hashtable] $Options, [string] $EncodedOptions)

$ErrorActionPreference = 'Stop'
if ($EncodedOptions) {
    # Mark the child shell so verify.ps1 can call verify-focused.ps1 without nesting jobs.
    $env:CONFETTI_VERIFY_PID = "$PID"
    $xml = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($EncodedOptions))
    $Options = [Management.Automation.PSSerializer]::Deserialize($xml)
    & $Runner @Options
    exit $LASTEXITCODE
}

# -File in Windows PowerShell cannot directly forward arrays or explicit false switches.
$xml = [Management.Automation.PSSerializer]::Serialize($Options)
$payload = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($xml))
$shell = if ($PSVersionTable.PSEdition -eq 'Desktop') { "$PSHOME/powershell.exe" } else { "$PSHOME/pwsh.exe" }
$PSNativeCommandUseErrorActionPreference = $false
& python -B "$PSScriptRoot/check_budget.py" --cpu-percent $CpuPercent -- $shell -NoProfile -File $PSCommandPath -Runner $Runner -EncodedOptions $payload
exit $LASTEXITCODE
