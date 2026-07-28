param(
    [string]$ServerRoot = "F:\csgoserver_win\cs2",
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_menu_demo",
    [switch]$SkipAssetBuild,
    [switch]$SkipLocalVpk,
    [switch]$SkipGameInfo,
    [switch]$SkipServerVpk,
    [switch]$SkipServerGameInfo,
    [switch]$NoClean,
    [switch]$ForceAssetRebuild,
    [switch]$IncludeLegacyAssets,
    [switch]$IncludePrivateSmb,
    [switch]$VerboseAssetCompiler,
    [string]$MenuConfigPath = (Join-Path $PSScriptRoot "menu_config.json")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwsh) {
        throw "PowerShell 7+ (pwsh) is required for stable menu build and deploy."
    }

    $pwshArgs = @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $PSCommandPath,
        "-ServerRoot", $ServerRoot,
        "-Cs2Root", $Cs2Root,
        "-AddonName", $AddonName,
        "-MenuConfigPath", $MenuConfigPath
    )

    if ($SkipAssetBuild.IsPresent) { $pwshArgs += "-SkipAssetBuild" }
    if ($SkipLocalVpk.IsPresent) { $pwshArgs += "-SkipLocalVpk" }
    if ($SkipGameInfo.IsPresent) { $pwshArgs += "-SkipGameInfo" }
    if ($SkipServerVpk.IsPresent) { $pwshArgs += "-SkipServerVpk" }
    if ($SkipServerGameInfo.IsPresent) { $pwshArgs += "-SkipServerGameInfo" }
    if ($NoClean.IsPresent) { $pwshArgs += "-NoClean" }
    if ($ForceAssetRebuild.IsPresent) { $pwshArgs += "-ForceAssetRebuild" }
    if ($IncludeLegacyAssets.IsPresent) { $pwshArgs += "-IncludeLegacyAssets" }
    if ($IncludePrivateSmb.IsPresent) { $pwshArgs += "-IncludePrivateSmb" }
    if ($VerboseAssetCompiler.IsPresent) { $pwshArgs += "-VerboseAssetCompiler" }

    & $pwsh.Source @pwshArgs
    exit $LASTEXITCODE
}

$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$PluginName = "SwiftParticleMenuDemo"
$ServerPluginDir = Join-Path $ServerRoot "game\csgo\addons\swiftlys2\plugins\$PluginName"
$PublishDir = Join-Path $ProjectRoot "build\publish\$PluginName"
$LocalOverrideVpk = Join-Path $Cs2Root "game\csgo\overrides\$AddonName.vpk"
$ServerOverrideVpk = Join-Path $ServerRoot "game\csgo\overrides\$AddonName.vpk"

function Assert-PathExists {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [Parameter(Mandatory = $true)]
        [string]$Description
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

Push-Location $ProjectRoot
try {
    Write-Host "Publishing $PluginName..."
    dotnet publish -c Release /p:SkipZip=true

    Assert-PathExists -Path $PublishDir -Description "Publish output"

    if (!$SkipAssetBuild) {
        Write-Host "Compiling Source 2 menu assets..."
        $assetBuildArgs = @{
            Cs2Root = $Cs2Root
            AddonName = $AddonName
            MenuConfigPath = $MenuConfigPath
            ForceAssetRebuild = $ForceAssetRebuild
            IncludeLegacyAssets = $IncludeLegacyAssets
            VerboseAssetCompiler = $VerboseAssetCompiler
        }
        & (Join-Path $ProjectRoot "tools\build_source2_assets.ps1") @assetBuildArgs
    }

    if (!$SkipLocalVpk) {
        Write-Host "Packing local override VPK..."
        $packageArguments = @{
            Cs2Root = $Cs2Root
            AddonName = $AddonName
            IncludePrivateSmb = $IncludePrivateSmb
        }
        & (Join-Path $ProjectRoot "tools\package_override_vpk.ps1") @packageArguments
    }

    if (!$SkipGameInfo) {
        Write-Host "Ensuring gameinfo.gi mounts the local override VPK..."
        & (Join-Path $ProjectRoot "tools\install_gameinfo_override.ps1") -Cs2Root $Cs2Root -AddonName $AddonName
    }

    if (!$SkipServerVpk) {
        Write-Host "Installing override VPK to dedicated server..."
        Assert-PathExists -Path $LocalOverrideVpk -Description "Local override VPK"

        $serverOverrideDir = Split-Path -Parent $ServerOverrideVpk
        New-Item -ItemType Directory -Force -Path $serverOverrideDir | Out-Null

        $copyServerVpk = $true
        if (Test-Path -LiteralPath $ServerOverrideVpk) {
            $localHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $LocalOverrideVpk).Hash
            $serverHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $ServerOverrideVpk).Hash
            if ($localHash -eq $serverHash) {
                $copyServerVpk = $false
                Write-Host "Server override VPK already matches local VPK; skipping copy."
            }
        }

        if ($copyServerVpk) {
            try {
                Copy-Item -LiteralPath $LocalOverrideVpk -Destination $ServerOverrideVpk -Force
            }
            catch {
                throw "Failed to copy server override VPK. Stop the dedicated server if it has the VPK mounted, then rerun this script. Original error: $($_.Exception.Message)"
            }
        }

        Write-Host "Server override VPK: $ServerOverrideVpk"
    }

    if (!$SkipServerGameInfo) {
        Write-Host "Ensuring dedicated server gameinfo.gi mounts the override VPK..."
        & (Join-Path $ProjectRoot "tools\install_gameinfo_override.ps1") -Cs2Root $ServerRoot -AddonName $AddonName
    }

    # Do not replace the server plugin until the VPCF_C batch and VPK have
    # completed.  The plugin manifest and client particles share a coordinate
    # contract; deploying either one first can leave a live server on a mixed
    # release if a later build step fails.
    if ((Test-Path -LiteralPath $ServerPluginDir) -and !$NoClean) {
        Remove-Item -LiteralPath $ServerPluginDir -Recurse -Force
    }

    New-Item -ItemType Directory -Force -Path $ServerPluginDir | Out-Null
    Copy-Item -Path (Join-Path $PublishDir "*") -Destination $ServerPluginDir -Recurse -Force
    if ($IncludePrivateSmb) {
        Write-Warning (
            "Installing private user-supplied SMB manifests for local development only.")
        foreach ($privateManifestName in @(
                "smb_asset_manifest.local.json",
                "smb_campaign.local.json")) {
            $privateManifest = Join-Path $ProjectRoot $privateManifestName
            Assert-PathExists -Path $privateManifest -Description "Private SMB manifest"
            Copy-Item -LiteralPath $privateManifest -Destination $ServerPluginDir -Force
            Assert-FileHashEqual `
                -ExpectedPath $privateManifest `
                -ActualPath (Join-Path $ServerPluginDir $privateManifestName) `
                -Description "Private SMB manifest"
        }
    }
    Assert-FileHashEqual `
        -ExpectedPath (Join-Path $PublishDir "SwiftParticleMenuDemo.dll") `
        -ActualPath (Join-Path $ServerPluginDir "SwiftParticleMenuDemo.dll") `
        -Description "Server plugin DLL"
    Assert-FileHashEqual `
        -ExpectedPath (Join-Path $PublishDir "particle_text_ui_manifest.json") `
        -ActualPath (Join-Path $ServerPluginDir "particle_text_ui_manifest.json") `
        -Description "Particle text manifest"
    if (!$SkipServerVpk) {
        Assert-FileHashEqual `
            -ExpectedPath $LocalOverrideVpk `
            -ActualPath $ServerOverrideVpk `
            -Description "Server override VPK"
    }
    Write-Host "$PluginName deployed and release hashes verified at $ServerPluginDir"

    Write-Host "Done."
}
finally {
    Pop-Location
}
