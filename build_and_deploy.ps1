param(
    [string]$ServerRoot = "F:\csgoserver_win\cs2",
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_blackjack_demo",
    [switch]$SkipAssetBuild,
    [switch]$SkipVpk,
    [switch]$SkipServerVpk,
    [switch]$NoClean,
    [switch]$ForceAssetRebuild
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    throw "PowerShell 7+ (pwsh) is required."
}

$projectRoot = [System.IO.Path]::GetFullPath($PSScriptRoot)
$pluginName = "SwiftParticleBlackjackDemo"
$publishDir = Join-Path $projectRoot "build\publish\$pluginName"
$serverPluginDir = Join-Path $ServerRoot "game\csgo\addons\swiftlys2\plugins\$pluginName"
$localVpk = Join-Path $Cs2Root "game\csgo\overrides\$AddonName.vpk"
$serverVpk = Join-Path $ServerRoot "game\csgo\overrides\$AddonName.vpk"

Push-Location $projectRoot
try {
    dotnet publish .\SwiftParticleBlackjackDemo.csproj -c Release /p:SkipZip=true
    if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed" }

    if (!$SkipAssetBuild) {
        & .\tools\build_source2_assets.ps1 `
            -Cs2Root $Cs2Root `
            -AddonName $AddonName `
            -ForceAssetRebuild:$ForceAssetRebuild
    }
    if (!$SkipVpk) {
        & .\tools\package_override_vpk.ps1 -Cs2Root $Cs2Root -AddonName $AddonName
    }

    if ((Test-Path -LiteralPath $serverPluginDir) -and !$NoClean) {
        Remove-Item -LiteralPath $serverPluginDir -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $serverPluginDir | Out-Null
    Copy-Item -Path (Join-Path $publishDir "*") -Destination $serverPluginDir -Recurse -Force

    if (!$SkipServerVpk) {
        if (!(Test-Path -LiteralPath $localVpk)) { throw "Local VPK not found: $localVpk" }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $serverVpk) | Out-Null
        Copy-Item -LiteralPath $localVpk -Destination $serverVpk -Force
    }

    $sourceDll = Join-Path $publishDir "$pluginName.dll"
    $serverDll = Join-Path $serverPluginDir "$pluginName.dll"
    if ((Get-FileHash -LiteralPath $sourceDll -Algorithm SHA256).Hash -ne
        (Get-FileHash -LiteralPath $serverDll -Algorithm SHA256).Hash) {
        throw "Deployed DLL hash mismatch."
    }
    Write-Host "$pluginName deployed to $serverPluginDir"
}
finally {
    Pop-Location
}
