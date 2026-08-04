param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_blackjack_demo",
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
    if (!(Test-Path -LiteralPath $Path)) { throw "$Description not found: $Path" }
}

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $Cs2Root "game\csgo\overrides\$AddonName.vpk"
}

$compiledRoot = Resolve-FullPath (Join-Path $Cs2Root "game\csgo_addons\$AddonName")
$compiledPrefix = $compiledRoot.TrimEnd([System.IO.Path]::DirectorySeparatorChar) +
    [System.IO.Path]::DirectorySeparatorChar
$stageParent = Resolve-FullPath ([System.IO.Path]::GetTempPath())
$stageRoot = Join-Path $stageParent (
    ".vpk_stage_blackjack_" + (Get-Date -Format "yyyyMMdd_HHmmss_ffff"))
$outputPath = Resolve-FullPath $OutputPath

Assert-PathExists -Path $compiledRoot -Description "Compiled addon directory"
Assert-PathExists -Path $VpkEditCli -Description "VPKEdit CLI"
Assert-PathExists -Path $AssetManifestPath -Description "Compiled asset manifest; run build_source2_assets.ps1 first"

try {
    New-Item -ItemType Directory -Force -Path $stageRoot | Out-Null
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $outputPath) | Out-Null

    $manifestEntries = @(
        Get-Content -LiteralPath $AssetManifestPath |
            ForEach-Object { $_.Trim() } |
            Where-Object { ![string]::IsNullOrWhiteSpace($_) })
    if ($manifestEntries.Count -eq 0) { throw "Compiled asset manifest is empty: $AssetManifestPath" }

    $seen = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    foreach ($relativePath in $manifestEntries) {
        if ([System.IO.Path]::IsPathRooted($relativePath)) {
            throw "Manifest entry must be relative: $relativePath"
        }
        if ($relativePath -match '(?i)smb') {
            throw "SMB asset is forbidden in the Blackjack VPK manifest: $relativePath"
        }

        $sourcePath = Resolve-FullPath (Join-Path $compiledRoot $relativePath)
        if (!$sourcePath.StartsWith($compiledPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Manifest entry escapes the compiled addon root: $relativePath"
        }
        if (!$seen.Add($sourcePath)) { throw "Duplicate manifest entry: $relativePath" }
        Assert-PathExists -Path $sourcePath -Description "Compiled Blackjack asset"

        $destinationPath = Join-Path $stageRoot $relativePath
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destinationPath) | Out-Null
        Copy-Item -LiteralPath $sourcePath -Destination $destinationPath -Force
    }
    Write-Host "Staged $($seen.Count) Blackjack assets from the exact build manifest."

    & $VpkEditCli --no-progress --single-file --output $outputPath $stageRoot
    if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $outputPath)) {
        throw "Blackjack VPK creation failed: $outputPath"
    }
    if (!$NoVerify) {
        & $VpkEditCli --verify-checksums all $outputPath
        if ($LASTEXITCODE -ne 0) { throw "Blackjack VPK checksum verification failed." }
        $tree = @(& $VpkEditCli --file-tree $outputPath)
        if ($LASTEXITCODE -ne 0) { throw "Blackjack VPK file-tree verification failed." }
        $foreign = @($tree | Where-Object { $_ -match '(?i)smb' })
        if ($foreign.Count -gt 0) { throw "SMB entry found in Blackjack VPK: $($foreign[0])" }
    }
    Write-Host "Blackjack VPK: $outputPath"
}
finally {
    if (!$KeepStaging -and (Test-Path -LiteralPath $stageRoot)) {
        $resolvedStage = Resolve-FullPath $stageRoot
        if (!$resolvedStage.StartsWith($stageParent, [System.StringComparison]::OrdinalIgnoreCase) -or
            !(Split-Path -Leaf $resolvedStage).StartsWith(".vpk_stage_blackjack_")) {
            throw "Refusing to remove unexpected staging path: $resolvedStage"
        }
        Remove-Item -LiteralPath $resolvedStage -Recurse -Force
    }
}
