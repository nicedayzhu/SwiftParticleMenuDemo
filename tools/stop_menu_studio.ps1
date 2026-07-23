param(
    [int]$Port = 41737
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$listener = Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($null -eq $listener) {
    Write-Host "Menu Studio is not running on port $Port."
    exit 0
}

$processInfo = Get-CimInstance Win32_Process -Filter "ProcessId = $($listener.OwningProcess)"
if ($null -eq $processInfo -or
    $processInfo.Name -notin @("node.exe", "node") -or
    $processInfo.CommandLine -notmatch "menu_designer[\\/]server\.mjs") {
    throw (
        "Port $Port belongs to process $($listener.OwningProcess), which is not " +
        "the Swift Particle Menu Studio server. It was left running."
    )
}

Stop-Process -Id $listener.OwningProcess -Force
Write-Host "Stopped Swift Particle Menu Studio (PID $($listener.OwningProcess), port $Port)."
