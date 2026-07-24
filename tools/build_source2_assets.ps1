param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_menu_demo",
    [string]$MenuConfigPath = (Join-Path $PSScriptRoot "..\menu_config.json"),
    [switch]$ForceAssetRebuild,
    [switch]$IncludeLegacyAssets,
    [switch]$VerboseAssetCompiler
)

$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwsh) {
        throw "PowerShell 7+ (pwsh) is required for stable menu asset builds."
    }

    $pwshArgs = @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $PSCommandPath,
        "-Cs2Root", $Cs2Root,
        "-AddonName", $AddonName,
        "-MenuConfigPath", $MenuConfigPath
    )
    if ($ForceAssetRebuild.IsPresent) { $pwshArgs += "-ForceAssetRebuild" }
    if ($IncludeLegacyAssets.IsPresent) { $pwshArgs += "-IncludeLegacyAssets" }
    if ($VerboseAssetCompiler.IsPresent) { $pwshArgs += "-VerboseAssetCompiler" }

    & $pwsh.Source @pwshArgs
    exit $LASTEXITCODE
}

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$sourceRoot = Join-Path $projectRoot "resources_src"
$sourceMaterialDir = Join-Path $sourceRoot "materials\swift_particle_menu"
$sourceParticleDir = Join-Path $sourceRoot "particles\swift_particle_menu"
$contentAddonRoot = Join-Path $Cs2Root "content\csgo_addons\$AddonName"
$contentMaterialDir = Join-Path $contentAddonRoot "materials\swift_particle_menu"
$contentParticleDir = Join-Path $contentAddonRoot "particles\swift_particle_menu"
$gameAddonRoot = Join-Path $Cs2Root "game\csgo_addons\$AddonName"
$gameMaterialDir = Join-Path $gameAddonRoot "materials\swift_particle_menu"
$gameParticleDir = Join-Path $gameAddonRoot "particles\swift_particle_menu"
$gameDir = Join-Path $Cs2Root "game\csgo"
$resourceCompiler = Join-Path $Cs2Root "game\bin\win64\resourcecompiler.exe"

function Assert-GeneratedDirectory {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$ExpectedParent
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $fullParent = [System.IO.Path]::GetFullPath($ExpectedParent).TrimEnd([System.IO.Path]::DirectorySeparatorChar)
    $expectedPrefix = $fullParent + [System.IO.Path]::DirectorySeparatorChar
    if (!$fullPath.StartsWith($expectedPrefix, [System.StringComparison]::OrdinalIgnoreCase) -or
        (Split-Path -Leaf $fullPath) -ne "swift_particle_menu") {
        throw "Refusing to modify unexpected generated directory: $fullPath"
    }
}

function Test-FileContentEqual {
    param(
        [Parameter(Mandatory = $true)][System.IO.FileInfo]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (!(Test-Path -LiteralPath $Destination)) {
        return $false
    }

    $destinationInfo = Get-Item -LiteralPath $Destination
    if ($Source.Length -ne $destinationInfo.Length) {
        return $false
    }

    $sourceHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Source.FullName).Hash
    $destinationHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Destination).Hash
    return $sourceHash -eq $destinationHash
}

function Sync-GeneratedDirectory {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination,
        [Parameter(Mandatory = $true)][string]$ExpectedParent
    )

    Assert-GeneratedDirectory -Path $Destination -ExpectedParent $ExpectedParent
    $sourceRoot = [System.IO.Path]::GetFullPath($Source)
    $destinationRoot = [System.IO.Path]::GetFullPath($Destination)
    New-Item -ItemType Directory -Force -Path $destinationRoot | Out-Null

    $expected = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    $copied = 0
    $unchanged = 0
    foreach ($sourceFile in Get-ChildItem -LiteralPath $sourceRoot -File -Recurse) {
        $relativePath = [System.IO.Path]::GetRelativePath($sourceRoot, $sourceFile.FullName)
        [void]$expected.Add($relativePath)
        $destinationPath = Join-Path $destinationRoot $relativePath

        if (Test-FileContentEqual -Source $sourceFile -Destination $destinationPath) {
            $unchanged++
            continue
        }

        $destinationParent = Split-Path -Parent $destinationPath
        New-Item -ItemType Directory -Force -Path $destinationParent | Out-Null
        Copy-Item -LiteralPath $sourceFile.FullName -Destination $destinationPath -Force
        $copied++
    }

    $removed = 0
    foreach ($destinationFile in Get-ChildItem -LiteralPath $destinationRoot -File -Recurse) {
        $relativePath = [System.IO.Path]::GetRelativePath($destinationRoot, $destinationFile.FullName)
        if (!$expected.Contains($relativePath)) {
            Remove-Item -LiteralPath $destinationFile.FullName -Force
            $removed++
        }
    }

    foreach ($directory in Get-ChildItem -LiteralPath $destinationRoot -Directory -Recurse |
        Sort-Object { $_.FullName.Length } -Descending) {
        if ($null -eq (Get-ChildItem -LiteralPath $directory.FullName -Force | Select-Object -First 1)) {
            Remove-Item -LiteralPath $directory.FullName -Force
        }
    }

    return [pscustomobject]@{
        Copied = $copied
        Removed = $removed
        Unchanged = $unchanged
        Changed = $copied + $removed
    }
}

function Test-IsLegacyResource {
    param([Parameter(Mandatory = $true)][System.IO.FileInfo]$File)

    $stem = [System.IO.Path]::GetFileNameWithoutExtension($File.Name)
    return $stem -eq "menu_header" -or
        $stem -eq "menu_panel" -or
        $stem -match '^menu_panel_[0-9]+$'
}

function Get-CompiledOutputPath {
    param(
        [Parameter(Mandatory = $true)][System.IO.FileInfo]$SourceFile,
        [Parameter(Mandatory = $true)][string]$MaterialInputRoot,
        [Parameter(Mandatory = $true)][string]$MaterialOutputRoot,
        [Parameter(Mandatory = $true)][string]$ParticleOutputRoot
    )

    $outputRoot = if ($SourceFile.DirectoryName.Equals(
            [System.IO.Path]::GetFullPath($MaterialInputRoot),
            [System.StringComparison]::OrdinalIgnoreCase)) {
        $MaterialOutputRoot
    }
    else {
        $ParticleOutputRoot
    }
    return Join-Path $outputRoot ($SourceFile.Name + "_c")
}

function Assert-ParticleTextAssetContract {
    param(
        [Parameter(Mandatory = $true)][string]$SourceParticleDir,
        [Parameter(Mandatory = $true)][string]$ContentParticleDir,
        [Parameter(Mandatory = $true)][string]$GameParticleDir
    )

    # Particle text has a three-part release contract: generator output,
    # content source, and the game-loadable VPCF_C.  A stale member of this
    # set changes the CP33/CP34 interpretation without changing the resource
    # name, which is indistinguishable from a layout bug at runtime.
    $particleTextSources = @(
        Get-ChildItem -LiteralPath $SourceParticleDir -File -Filter "particle_text_runtime*.vpcf")
    if ($particleTextSources.Count -eq 0) {
        throw "Particle text generator produced no VPCF sources under $SourceParticleDir"
    }

    foreach ($sourceFile in $particleTextSources) {
        $contentPath = Join-Path $ContentParticleDir $sourceFile.Name
        if (!(Test-FileContentEqual -Source $sourceFile -Destination $contentPath)) {
            throw "Particle text content source is stale or missing: $contentPath"
        }

        $compiledPath = Join-Path $GameParticleDir ($sourceFile.Name + "_c")
        if (!(Test-Path -LiteralPath $compiledPath)) {
            throw "Particle text compiled resource is missing: $compiledPath"
        }

        $compiledFile = Get-Item -LiteralPath $compiledPath
        if ($compiledFile.LastWriteTimeUtc -lt $sourceFile.LastWriteTimeUtc) {
            throw "Particle text compiled resource is older than its source: $compiledPath"
        }
    }

    Write-Host "Particle text asset contract verified: $($particleTextSources.Count) VPCF source/compiled pairs."
}

if (!(Test-Path $resourceCompiler)) {
    throw "resourcecompiler.exe not found: $resourceCompiler"
}

& (Join-Path $PSScriptRoot "generate_menu_assets.ps1") -OutputDir $sourceMaterialDir -ConfigPath $MenuConfigPath

# Preserve unchanged content files and compiled outputs. Resourcecompiler can
# then use its dependency timestamps instead of rebuilding every asset.
$materialSync = Sync-GeneratedDirectory `
    -Source $sourceMaterialDir `
    -Destination $contentMaterialDir `
    -ExpectedParent (Join-Path $contentAddonRoot "materials")
$particleSync = Sync-GeneratedDirectory `
    -Source $sourceParticleDir `
    -Destination $contentParticleDir `
    -ExpectedParent (Join-Path $contentAddonRoot "particles")

Write-Host (
    "Content sync: {0} copied, {1} removed, {2} unchanged." -f
    ($materialSync.Copied + $particleSync.Copied),
    ($materialSync.Removed + $particleSync.Removed),
    ($materialSync.Unchanged + $particleSync.Unchanged))

# These exact files belong to retired pagination, diagnostic, or legacy
# particle sources. They are not compiler sidecars and no active resource
# references them. Remove only these known outputs so a freshly packed VPK
# cannot retain stale particles.
$obsoleteCompiledOutputs = @(
    (Join-Path $gameMaterialDir "menu_page_status.vtex_c"),
    (Join-Path $gameParticleDir "menu_page_status.vpcf_c"),
    (Join-Path $gameMaterialDir "menu_navigation_highlight.vtex_c"),
    (Join-Path $gameParticleDir "menu_navigation_highlight.vpcf_c"),
    (Join-Path $gameParticleDir "menu_header.vpcf_c"),
    (Join-Path $gameParticleDir "menu_panel.vpcf_c"),
    (Join-Path $gameParticleDir "menu_item_1_overlay_test.vpcf_c"),
    (Join-Path $gameParticleDir "menu_item_1_overlay_lifetime_test.vpcf_c"),
    (Join-Path $gameMaterialDir "particle_text_runtime_glyphs.vtex_c"),
    (Join-Path $gameMaterialDir "particle_text_runtime_anchor.vtex_c"),
    (Join-Path $gameParticleDir "particle_text_runtime_text_root.vpcf_c")
)
for ($legacyParticleTextSlot = 1; $legacyParticleTextSlot -le 7; $legacyParticleTextSlot++) {
    $obsoleteCompiledOutputs += Join-Path $gameParticleDir (
        "particle_text_runtime_slot_{0}.vpcf_c" -f $legacyParticleTextSlot)
    for ($legacyParticleTextBank = 1; $legacyParticleTextBank -le 5; $legacyParticleTextBank++) {
        $obsoleteCompiledOutputs += Join-Path $gameParticleDir (
            "particle_text_runtime_slot_{0}_bank_{1}.vpcf_c" -f
            $legacyParticleTextSlot,
            $legacyParticleTextBank)
    }
}
for ($retiredDigit = 0; $retiredDigit -le 9; $retiredDigit++) {
    $obsoleteCompiledOutputs += Join-Path $gameMaterialDir (
        "menu_speed_digit_{0}.vtex_c" -f $retiredDigit)
}
$obsoleteCompiledOutputs += Join-Path $gameMaterialDir "menu_speed_label.vtex_c"
$obsoleteCompiledOutputs += Join-Path $gameParticleDir "menu_speed_root.vpcf_c"
for ($retiredSlot = 1; $retiredSlot -le 4; $retiredSlot++) {
    for ($retiredDigit = 0; $retiredDigit -le 9; $retiredDigit++) {
        $obsoleteCompiledOutputs += Join-Path $gameParticleDir (
            "menu_speed_slot_{0}_digit_{1}.vpcf_c" -f $retiredSlot, $retiredDigit)
    }
}
for ($legacyPanelIndex = 1; $legacyPanelIndex -le 6; $legacyPanelIndex++) {
    $obsoleteCompiledOutputs += Join-Path $gameParticleDir ("menu_panel_{0}.vpcf_c" -f $legacyPanelIndex)
}
foreach ($obsoletePath in $obsoleteCompiledOutputs) {
    if (Test-Path -LiteralPath $obsoletePath) {
        Remove-Item -LiteralPath $obsoletePath -Force
        Write-Host "Removed obsolete compiled output: $obsoletePath"
    }
}

# Pagination originally used menu_page_N as child containers. The root is now
# deliberately flat so its server-controlled CP values reach every HUD layer.
# Remove compiled containers left by older builds before packaging the VPK.
if (Test-Path -LiteralPath $gameParticleDir) {
    foreach ($obsoletePageContainer in Get-ChildItem -LiteralPath $gameParticleDir -File -Filter "menu_page_*.vpcf_c" |
        Where-Object { $_.Name -match '^menu_page_[0-9]+\.vpcf_c$' }) {
        Remove-Item -LiteralPath $obsoletePageContainer.FullName -Force
        Write-Host "Removed obsolete nested page container: $($obsoletePageContainer.FullName)"
    }
}

$compilerInputs = @()
$compilerInputs += @(
    Get-ChildItem -LiteralPath $contentMaterialDir -File |
        Where-Object { $_.Extension -eq ".vtex" })
$compilerInputs += @(Get-ChildItem -LiteralPath $contentParticleDir -File -Filter "*.vpcf")
$compilerInputs = @($compilerInputs | Where-Object {
    $IncludeLegacyAssets.IsPresent -or !(Test-IsLegacyResource -File $_)
} | Sort-Object FullName)

if ($compilerInputs.Count -eq 0) {
    throw "No Source 2 compiler inputs were found under $contentAddonRoot"
}

$missingOutputs = @(
    foreach ($inputFile in $compilerInputs) {
        $outputPath = Get-CompiledOutputPath `
            -SourceFile $inputFile `
            -MaterialInputRoot $contentMaterialDir `
            -MaterialOutputRoot $gameMaterialDir `
            -ParticleOutputRoot $gameParticleDir
        if (!(Test-Path -LiteralPath $outputPath)) {
            $outputPath
        }
    }
)

$contentChanges = $materialSync.Changed + $particleSync.Changed
$needsCompiler = $ForceAssetRebuild.IsPresent -or
    $contentChanges -gt 0 -or
    $missingOutputs.Count -gt 0

if ($needsCompiler) {
    $buildDir = Join-Path $projectRoot "build"
    New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
    $fileListPath = Join-Path $buildDir "source2_compile_inputs.txt"
    [System.IO.File]::WriteAllLines(
        $fileListPath,
        [string[]]$compilerInputs.FullName,
        [System.Text.UTF8Encoding]::new($false))

    $compilerArgs = @(
        "-game", $gameDir,
        "-filelist", $fileListPath,
        "-nop4"
    )
    if ($ForceAssetRebuild.IsPresent) { $compilerArgs += "-f" }
    if ($VerboseAssetCompiler.IsPresent) { $compilerArgs += "-v" }

    $mode = if ($ForceAssetRebuild.IsPresent) { "forced" } else { "incremental" }
    Write-Host "Running one $mode resourcecompiler batch for $($compilerInputs.Count) inputs..."
    & $resourceCompiler @compilerArgs
    if ($LASTEXITCODE -ne 0) {
        throw "resourcecompiler batch failed with exit code $LASTEXITCODE"
    }
}
else {
    Write-Host "Source 2 inputs are unchanged and all compiled outputs exist; skipping resourcecompiler."
}

Assert-ParticleTextAssetContract `
    -SourceParticleDir $sourceParticleDir `
    -ContentParticleDir $contentParticleDir `
    -GameParticleDir $gameParticleDir

Write-Host "Compiled Source 2 assets for addon '$AddonName'."
Write-Host "Content source: $contentAddonRoot"
Write-Host "Compiled game assets are under: $(Join-Path $Cs2Root "game\csgo_addons\$AddonName")"
