param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_menu_demo",
    [string]$VpkEditCli = "F:\cs2dev\SkinTools\VPKEdit-Windows-Standalone-msvc-Release\vpkeditcli.exe",
    [string]$OutputPath = "",
    [string]$AssetManifestPath = (Join-Path $PSScriptRoot "..\build\source2_compiled_manifest.txt"),
    [switch]$KeepStaging,
    [switch]$NoVerify
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

function Resolve-FullPath {
    param([Parameter(Mandatory = $true)][string]$Path)
    return [System.IO.Path]::GetFullPath($Path)
}

function Assert-PathExists {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Description
    )

    if (!(Test-Path -LiteralPath $Path)) {
        throw "$Description not found: $Path"
    }
}

function Assert-SafeStagePath {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Parent
    )

    $fullPath = Resolve-FullPath $Path
    $fullParent = Resolve-FullPath $Parent
    $leaf = Split-Path -Leaf $fullPath

    if (!$fullPath.StartsWith($fullParent, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to remove staging path outside temp: $fullPath"
    }

    if (!$leaf.StartsWith(".vpk_stage_particle_menu_", [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to remove unexpected staging path: $fullPath"
    }
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $Cs2Root "game\csgo\overrides\$AddonName.vpk"
}

$compiledAddonRoot = Join-Path $Cs2Root "game\csgo_addons\$AddonName"
$overridesDir = Join-Path $Cs2Root "game\csgo\overrides"
$outputFullPath = Resolve-FullPath $OutputPath
$stageParent = Resolve-FullPath ([System.IO.Path]::GetTempPath())
$stamp = Get-Date -Format "yyyyMMdd_HHmmss"
$stageRoot = Join-Path $stageParent ".vpk_stage_particle_menu_$stamp"

Assert-PathExists -Path $compiledAddonRoot -Description "Compiled addon directory"
Assert-PathExists -Path $VpkEditCli -Description "VPKEdit CLI"
Assert-PathExists -Path $AssetManifestPath -Description "Compiled asset manifest; run build_source2_assets.ps1 first"

try {
    New-Item -ItemType Directory -Force -Path $stageRoot | Out-Null
    New-Item -ItemType Directory -Force -Path $overridesDir | Out-Null

    Write-Host "Preparing VPK staging directory..."
    Write-Host "Source: $compiledAddonRoot"
    Write-Host "Output: $outputFullPath"

    $compiledRoot = Resolve-FullPath $compiledAddonRoot
    $compiledPrefix = $compiledRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar) +
        [System.IO.Path]::DirectorySeparatorChar
    $manifestEntries = @(
        Get-Content -LiteralPath $AssetManifestPath |
            ForEach-Object { $_.Trim() } |
            Where-Object { ![string]::IsNullOrWhiteSpace($_) }
    )
    if ($manifestEntries.Count -eq 0) {
        throw "Compiled asset manifest is empty: $AssetManifestPath"
    }

    $seen = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    $stagedCount = 0
    foreach ($relativePath in $manifestEntries) {
        if ([System.IO.Path]::IsPathRooted($relativePath)) {
            throw "Manifest entry must be relative: $relativePath"
        }
        if ($relativePath -match '(?i)(blackjack|smb)') {
            throw "Game asset is forbidden in the menu VPK manifest: $relativePath"
        }

        $sourcePath = Resolve-FullPath (Join-Path $compiledRoot $relativePath)
        if (!$sourcePath.StartsWith(
                $compiledPrefix,
                [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Manifest entry escapes the compiled addon root: $relativePath"
        }
        if (!$seen.Add($sourcePath)) {
            throw "Duplicate compiled asset manifest entry: $relativePath"
        }
        Assert-PathExists -Path $sourcePath -Description "Compiled asset"

        $destinationPath = Join-Path $stageRoot $relativePath
        $destinationParent = Split-Path -Parent $destinationPath
        New-Item -ItemType Directory -Force -Path $destinationParent | Out-Null
        Copy-Item -LiteralPath $sourcePath -Destination $destinationPath -Force
        $stagedCount++
    }
    Write-Host "Staged $stagedCount compiled assets from the exact build manifest."

    $forbiddenStageFiles = @(
        Get-ChildItem -LiteralPath $stageRoot -File -Recurse |
            Where-Object { $_.FullName -match '(?i)(blackjack|smb)' })
    if ($forbiddenStageFiles.Count -gt 0) {
        throw "Game assets reached VPK staging: $($forbiddenStageFiles[0].FullName)"
    }

    Write-Host "Packing local override VPK..."
    & $VpkEditCli --no-progress --single-file --output $outputFullPath $stageRoot

    if (!(Test-Path -LiteralPath $outputFullPath)) {
        throw "VPKEdit finished, but output was not created: $outputFullPath"
    }

    if (!$NoVerify) {
        & $VpkEditCli --verify-checksums all $outputFullPath
        if ($LASTEXITCODE -ne 0) {
            throw "VPK checksum verification failed with exit code $LASTEXITCODE"
        }

        $vpkTree = @(& $VpkEditCli --file-tree $outputFullPath)
        if ($LASTEXITCODE -ne 0) {
            throw "VPK file-tree verification failed with exit code $LASTEXITCODE"
        }
        $forbiddenVpkEntries = @($vpkTree | Where-Object { $_ -match '(?i)(blackjack|smb)' })
        if ($forbiddenVpkEntries.Count -gt 0) {
            throw "Game assets were found in the packed menu VPK: $($forbiddenVpkEntries[0])"
        }
        Write-Host "VPK purity verified: no Blackjack or SMB entries."
    }

    $result = Get-Item -LiteralPath $outputFullPath
    Write-Host "Done: $($result.FullName)"
    Write-Host "Size: $($result.Length) bytes"
}
finally {
    if (!$KeepStaging -and (Test-Path -LiteralPath $stageRoot)) {
        Assert-SafeStagePath -Path $stageRoot -Parent $stageParent
        Remove-Item -LiteralPath $stageRoot -Recurse -Force
    }
}
