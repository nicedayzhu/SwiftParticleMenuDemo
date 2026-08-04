param(
    [string]$ServerRoot = "F:\csgoserver_win\cs2",
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_blackjack_demo",
    [switch]$SkipAssetBuild,
    [Alias("SkipVpk")][switch]$SkipLocalVpk,
    [switch]$SkipGameInfo,
    [switch]$SkipServerVpk,
    [switch]$SkipServerGameInfo,
    [switch]$NoClean,
    [switch]$ForceAssetRebuild,
    [switch]$VerboseAssetCompiler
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

function Assert-PathExists {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Description
    )

    if (!(Test-Path -LiteralPath $Path)) {
        throw "$Description not found: $Path"
    }
}

function Assert-FileHashEqual {
    param(
        [Parameter(Mandatory = $true)][string]$ExpectedPath,
        [Parameter(Mandatory = $true)][string]$ActualPath,
        [Parameter(Mandatory = $true)][string]$Description
    )

    Assert-PathExists -Path $ExpectedPath -Description "$Description source"
    Assert-PathExists -Path $ActualPath -Description "$Description destination"
    $expectedHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $ExpectedPath).Hash
    $actualHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $ActualPath).Hash
    if ($expectedHash -ne $actualHash) {
        throw "$Description hash mismatch: $ExpectedPath <> $ActualPath"
    }
}

Push-Location $projectRoot
try {
    Write-Host "Publishing $pluginName..."
    dotnet publish .\SwiftParticleBlackjackDemo.csproj -c Release /p:SkipZip=true
    if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed with exit code $LASTEXITCODE" }
    Assert-PathExists -Path $publishDir -Description "Publish output"

    if (!$SkipAssetBuild) {
        Write-Host "Compiling Blackjack Source 2 assets..."
        & .\tools\build_source2_assets.ps1 `
            -Cs2Root $Cs2Root `
            -AddonName $AddonName `
            -ForceAssetRebuild:$ForceAssetRebuild `
            -VerboseAssetCompiler:$VerboseAssetCompiler
    }
    if (!$SkipLocalVpk) {
        Write-Host "Packing local Blackjack override VPK..."
        & .\tools\package_override_vpk.ps1 -Cs2Root $Cs2Root -AddonName $AddonName
    }
    if (!$SkipGameInfo) {
        Write-Host "Ensuring the client mounts the Blackjack VPK..."
        & .\tools\install_gameinfo_override.ps1 -Cs2Root $Cs2Root -AddonName $AddonName
    }

    if (!$SkipServerVpk) {
        Write-Host "Installing Blackjack VPK to the dedicated server..."
        Assert-PathExists -Path $localVpk -Description "Local Blackjack VPK"
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $serverVpk) | Out-Null

        $copyServerVpk = $true
        if (Test-Path -LiteralPath $serverVpk) {
            $copyServerVpk = (Get-FileHash -Algorithm SHA256 -LiteralPath $localVpk).Hash -ne
                (Get-FileHash -Algorithm SHA256 -LiteralPath $serverVpk).Hash
        }
        if ($copyServerVpk) {
            try {
                Copy-Item -LiteralPath $localVpk -Destination $serverVpk -Force
            }
            catch {
                throw "Failed to copy the server Blackjack VPK. Stop the server if it has the VPK locked, then retry. $($_.Exception.Message)"
            }
        }
        else {
            Write-Host "Server Blackjack VPK already matches the client copy."
        }
    }
    if (!$SkipServerGameInfo) {
        Write-Host "Ensuring the dedicated server mounts the Blackjack VPK..."
        & .\tools\install_gameinfo_override.ps1 -Cs2Root $ServerRoot -AddonName $AddonName
    }

    if ((Test-Path -LiteralPath $serverPluginDir) -and !$NoClean) {
        Remove-Item -LiteralPath $serverPluginDir -Recurse -Force
    }
    New-Item -ItemType Directory -Force -Path $serverPluginDir | Out-Null
    Copy-Item -Path (Join-Path $publishDir "*") -Destination $serverPluginDir -Recurse -Force

    Assert-FileHashEqual `
        -ExpectedPath (Join-Path $publishDir "$pluginName.dll") `
        -ActualPath (Join-Path $serverPluginDir "$pluginName.dll") `
        -Description "Server plugin DLL"
    if (!$SkipServerVpk) {
        Assert-FileHashEqual `
            -ExpectedPath $localVpk `
            -ActualPath $serverVpk `
            -Description "Client/server Blackjack VPK"
    }

    Write-Host "$pluginName deployed and release hashes verified."
    Write-Host "Client VPK: $localVpk"
    Write-Host "Server VPK: $serverVpk"
    Write-Host "Server plugin: $serverPluginDir"
}
finally {
    Pop-Location
}
