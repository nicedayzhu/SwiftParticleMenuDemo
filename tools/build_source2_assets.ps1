param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_menu_demo",
    [string]$MenuConfigPath = (Join-Path $PSScriptRoot "..\config\runtime\menu_config.json"),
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
$sourceSoundDir = Join-Path $sourceRoot "sounds\dagou"
$contentAddonRoot = Join-Path $Cs2Root "content\csgo_addons\$AddonName"
$contentMaterialDir = Join-Path $contentAddonRoot "materials\swift_particle_menu"
$contentParticleDir = Join-Path $contentAddonRoot "particles\swift_particle_menu"
$contentSoundDir = Join-Path $contentAddonRoot "sounds\dagou"
$gameAddonRoot = Join-Path $Cs2Root "game\csgo_addons\$AddonName"
$gameMaterialDir = Join-Path $gameAddonRoot "materials\swift_particle_menu"
$gameParticleDir = Join-Path $gameAddonRoot "particles\swift_particle_menu"
$gameSoundDir = Join-Path $gameAddonRoot "sounds\dagou"
$gameDir = Join-Path $Cs2Root "game\csgo"
$resourceCompiler = Join-Path $Cs2Root "game\bin\win64\resourcecompiler.exe"

function Assert-GeneratedDirectory {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$ExpectedParent,
        [Parameter(Mandatory = $true)][string]$ExpectedLeaf
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $fullParent = [System.IO.Path]::GetFullPath($ExpectedParent).TrimEnd([System.IO.Path]::DirectorySeparatorChar)
    $expectedPrefix = $fullParent + [System.IO.Path]::DirectorySeparatorChar
    if (!$fullPath.StartsWith($expectedPrefix, [System.StringComparison]::OrdinalIgnoreCase) -or
        (Split-Path -Leaf $fullPath) -ne $ExpectedLeaf) {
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
        [Parameter(Mandatory = $true)][string]$ExpectedParent,
        [Parameter(Mandatory = $true)][string]$ExpectedLeaf,
        [switch]$PreserveExtraneous
    )

    Assert-GeneratedDirectory `
        -Path $Destination `
        -ExpectedParent $ExpectedParent `
        -ExpectedLeaf $ExpectedLeaf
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
    if (!$PreserveExtraneous.IsPresent) {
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
        [Parameter(Mandatory = $true)][string]$ParticleInputRoot,
        [Parameter(Mandatory = $true)][string]$ParticleOutputRoot,
        [Parameter(Mandatory = $true)][string]$SoundInputRoot,
        [Parameter(Mandatory = $true)][string]$SoundOutputRoot
    )

    $sourcePath = [System.IO.Path]::GetFullPath($SourceFile.FullName)
    $materialRoot = [System.IO.Path]::GetFullPath($MaterialInputRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar)
    $particleRoot = [System.IO.Path]::GetFullPath($ParticleInputRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar)
    $soundRoot = [System.IO.Path]::GetFullPath($SoundInputRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar)

    $roots = @(
        @{
            Input = $materialRoot
            Output = $MaterialOutputRoot
            Extension = $null
        },
        @{
            Input = $particleRoot
            Output = $ParticleOutputRoot
            Extension = $null
        },
        @{
            Input = $soundRoot
            Output = $SoundOutputRoot
            Extension = ".vsnd_c"
        }
    )

    foreach ($root in $roots) {
        $prefix = $root.Input + [System.IO.Path]::DirectorySeparatorChar
        if (!$sourcePath.StartsWith(
                $prefix,
                [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }

        $relativePath = [System.IO.Path]::GetRelativePath(
            $root.Input,
            $sourcePath)
        if ($null -ne $root.Extension) {
            $relativePath = [System.IO.Path]::ChangeExtension(
                $relativePath,
                $root.Extension)
        }
        else {
            $relativePath += "_c"
        }

        return Join-Path $root.Output $relativePath
    }

    throw "Cannot determine compiled output location for $sourcePath"
}

function Remove-ExtraneousCompiledOutputs {
    param(
        [Parameter(Mandatory = $true)][string[]]$ExpectedPaths,
        [Parameter(Mandatory = $true)][string]$MaterialOutputRoot,
        [Parameter(Mandatory = $true)][string]$ParticleOutputRoot,
        [Parameter(Mandatory = $true)][string]$SoundOutputRoot
    )

    $expected = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    foreach ($expectedPath in $ExpectedPaths) {
        [void]$expected.Add([System.IO.Path]::GetFullPath($expectedPath))
    }

    $managedOutputs = @(
        @{ Root = $MaterialOutputRoot; Filter = "*.vtex_c" },
        @{ Root = $ParticleOutputRoot; Filter = "*.vpcf_c" },
        @{ Root = $SoundOutputRoot; Filter = "*.vsnd_c" }
    )

    $removed = 0
    foreach ($managedOutput in $managedOutputs) {
        if (!(Test-Path -LiteralPath $managedOutput.Root)) {
            continue
        }

        foreach ($compiledFile in Get-ChildItem `
            -LiteralPath $managedOutput.Root `
            -File `
            -Recurse `
            -Filter $managedOutput.Filter) {
            $fullPath = [System.IO.Path]::GetFullPath($compiledFile.FullName)
            if (!$expected.Contains($fullPath)) {
                Remove-Item -LiteralPath $fullPath -Force
                $removed++
            }
        }

        foreach ($directory in Get-ChildItem -LiteralPath $managedOutput.Root -Directory -Recurse |
            Sort-Object { $_.FullName.Length } -Descending) {
            if ($null -eq (Get-ChildItem -LiteralPath $directory.FullName -Force | Select-Object -First 1)) {
                Remove-Item -LiteralPath $directory.FullName -Force
            }
        }
    }

    return $removed
}

function Write-CompiledAssetManifest {
    param(
        [Parameter(Mandatory = $true)][string]$GameAddonRoot,
        [Parameter(Mandatory = $true)][string[]]$CompiledPaths,
        [Parameter(Mandatory = $true)][string]$ManifestPath
    )

    $fullGameAddonRoot = [System.IO.Path]::GetFullPath($GameAddonRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar)
    $expectedPrefix = $fullGameAddonRoot + [System.IO.Path]::DirectorySeparatorChar
    $relativePaths = @(
        foreach ($compiledPath in $CompiledPaths) {
            $fullPath = [System.IO.Path]::GetFullPath($compiledPath)
            if (!$fullPath.StartsWith(
                    $expectedPrefix,
                    [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "Compiled output is outside the addon root: $fullPath"
            }
            if (!(Test-Path -LiteralPath $fullPath)) {
                throw "Expected compiled output is missing: $fullPath"
            }

            [System.IO.Path]::GetRelativePath($fullGameAddonRoot, $fullPath)
        }
    )

    $relativePaths = @($relativePaths | Sort-Object -Unique)
    if ($relativePaths.Count -eq 0) {
        throw "Refusing to write an empty compiled asset manifest."
    }

    $manifestParent = Split-Path -Parent $ManifestPath
    New-Item -ItemType Directory -Force -Path $manifestParent | Out-Null
    [System.IO.File]::WriteAllLines(
        $ManifestPath,
        [string[]]$relativePaths,
        [System.Text.UTF8Encoding]::new($false))

    return $relativePaths.Count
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

function Assert-BoxSoundAssetContract {
    param(
        [Parameter(Mandatory = $true)][string]$SourceMaterialDir,
        [Parameter(Mandatory = $true)][string]$ContentMaterialDir,
        [Parameter(Mandatory = $true)][string]$GameMaterialDir,
        [Parameter(Mandatory = $true)][string]$SourceParticleDir,
        [Parameter(Mandatory = $true)][string]$ContentParticleDir,
        [Parameter(Mandatory = $true)][string]$GameParticleDir,
        [Parameter(Mandatory = $true)][string]$SourceSoundDir,
        [Parameter(Mandatory = $true)][string]$ContentSoundDir,
        [Parameter(Mandatory = $true)][string]$GameSoundDir
    )

    $materialSources = @(
        Get-ChildItem -LiteralPath $SourceMaterialDir -File -Filter "box_sound_*.vtex")
    $particleSources = @(
        Get-ChildItem -LiteralPath $SourceParticleDir -File -Filter "box_sound_*.vpcf")
    $soundSources = @(
        Get-ChildItem -LiteralPath $SourceSoundDir -File -Recurse -Filter "*.mp3")

    if ($materialSources.Count -ne 9 -or
        $particleSources.Count -ne 10 -or
        $soundSources.Count -ne 4) {
        throw (
            "Box sound source contract is incomplete: " +
            "$($materialSources.Count)/9 VTEX, " +
            "$($particleSources.Count)/10 VPCF, " +
            "$($soundSources.Count)/4 MP3.")
    }

    foreach ($sourceFile in $materialSources) {
        $contentPath = Join-Path $ContentMaterialDir $sourceFile.Name
        if (!(Test-FileContentEqual -Source $sourceFile -Destination $contentPath)) {
            throw "Box sound material source is stale or missing: $contentPath"
        }

        $compiledPath = Join-Path $GameMaterialDir ($sourceFile.Name + "_c")
        if (!(Test-Path -LiteralPath $compiledPath)) {
            throw "Box sound compiled material is missing: $compiledPath"
        }
    }

    foreach ($sourceFile in $particleSources) {
        $contentPath = Join-Path $ContentParticleDir $sourceFile.Name
        if (!(Test-FileContentEqual -Source $sourceFile -Destination $contentPath)) {
            throw "Box sound particle source is stale or missing: $contentPath"
        }

        $compiledPath = Join-Path $GameParticleDir ($sourceFile.Name + "_c")
        if (!(Test-Path -LiteralPath $compiledPath)) {
            throw "Box sound compiled particle is missing: $compiledPath"
        }
    }

    $sourceSoundRoot = [System.IO.Path]::GetFullPath($SourceSoundDir)
    foreach ($sourceFile in $soundSources) {
        $relativePath = [System.IO.Path]::GetRelativePath(
            $sourceSoundRoot,
            $sourceFile.FullName)
        $contentPath = Join-Path $ContentSoundDir $relativePath
        if (!(Test-FileContentEqual -Source $sourceFile -Destination $contentPath)) {
            throw "Box sound MP3 source is stale or missing: $contentPath"
        }

        $compiledRelativePath = [System.IO.Path]::ChangeExtension(
            $relativePath,
            ".vsnd_c")
        $compiledPath = Join-Path $GameSoundDir $compiledRelativePath
        if (!(Test-Path -LiteralPath $compiledPath)) {
            throw "Box sound compiled audio is missing: $compiledPath"
        }
    }

    Write-Host (
        "Box sound asset contract verified: {0} VTEX, {1} VPCF, {2} VSND outputs." -f
        $materialSources.Count,
        $particleSources.Count,
        $soundSources.Count)
}

if (!(Test-Path $resourceCompiler)) {
    throw "resourcecompiler.exe not found: $resourceCompiler"
}

$compilePendingMarker = Join-Path $contentAddonRoot ".swift_particle_menu_compile_pending"
$previousBuildWasInterrupted = Test-Path -LiteralPath $compilePendingMarker
New-Item -ItemType Directory -Force -Path $contentAddonRoot | Out-Null
[System.IO.File]::WriteAllText(
    $compilePendingMarker,
    [System.DateTimeOffset]::UtcNow.ToString("O"),
    [System.Text.UTF8Encoding]::new($false))
if ($previousBuildWasInterrupted) {
    Write-Host "Detected an unfinished prior asset build; Resource Compiler will run for recovery."
}

& (Join-Path $PSScriptRoot "generate_menu_assets.ps1") -OutputDir $sourceMaterialDir -ConfigPath $MenuConfigPath
& (Join-Path $PSScriptRoot "generate_box_sound_resources.ps1") -ProjectRoot $projectRoot

# Preserve unchanged content files and compiled outputs. Resourcecompiler can
# then use its dependency timestamps instead of rebuilding every asset.
$materialSync = Sync-GeneratedDirectory `
    -Source $sourceMaterialDir `
    -Destination $contentMaterialDir `
    -ExpectedParent (Join-Path $contentAddonRoot "materials") `
    -ExpectedLeaf "swift_particle_menu"
$particleSync = Sync-GeneratedDirectory `
    -Source $sourceParticleDir `
    -Destination $contentParticleDir `
    -ExpectedParent (Join-Path $contentAddonRoot "particles") `
    -ExpectedLeaf "swift_particle_menu"
$soundSync = Sync-GeneratedDirectory `
    -Source $sourceSoundDir `
    -Destination $contentSoundDir `
    -ExpectedParent (Join-Path $contentAddonRoot "sounds") `
    -ExpectedLeaf "dagou"

Write-Host (
    "Content sync: {0} copied, {1} removed, {2} unchanged." -f
    ($materialSync.Copied + $particleSync.Copied + $soundSync.Copied),
    ($materialSync.Removed + $particleSync.Removed + $soundSync.Removed),
    ($materialSync.Unchanged + $particleSync.Unchanged + $soundSync.Unchanged))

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
    (Join-Path $gameParticleDir "particle_text_runtime_text_root.vpcf_c"),
    (Join-Path $gameMaterialDir "box_sound_highlight.vtex_c"),
    (Join-Path $gameParticleDir "box_sound_highlight.vpcf_c"),
    (Join-Path $gameMaterialDir "box_sound_cursor.vtex_c"),
    (Join-Path $gameParticleDir "box_sound_cursor.vpcf_c"),
    (Join-Path $gameAddonRoot "soundevents\soundevents_swift_particle_menu_smb.vsndevts_c")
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

$obsoleteContentOutputs = @(
    (Join-Path $contentAddonRoot "soundevents\soundevents_swift_particle_menu_smb.vsndevts")
)
foreach ($obsoletePath in $obsoleteContentOutputs) {
    if (Test-Path -LiteralPath $obsoletePath) {
        Remove-Item -LiteralPath $obsoletePath -Force
        Write-Host "Removed obsolete content source: $obsoletePath"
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
$sourceSoundRoot = [System.IO.Path]::GetFullPath($sourceSoundDir)
$compilerInputs += @(
    foreach ($sourceSoundFile in Get-ChildItem -LiteralPath $sourceSoundDir -File -Recurse -Filter "*.mp3") {
        $relativePath = [System.IO.Path]::GetRelativePath(
            $sourceSoundRoot,
            $sourceSoundFile.FullName)
        Get-Item -LiteralPath (Join-Path $contentSoundDir $relativePath)
    })
$compilerInputs = @($compilerInputs | Where-Object {
    $IncludeLegacyAssets.IsPresent -or !(Test-IsLegacyResource -File $_)
} | Sort-Object FullName)

if ($compilerInputs.Count -eq 0) {
    throw "No Source 2 compiler inputs were found under $contentAddonRoot"
}

$expectedCompiledOutputs = @(
    foreach ($inputFile in $compilerInputs) {
        Get-CompiledOutputPath `
            -SourceFile $inputFile `
            -MaterialInputRoot $contentMaterialDir `
            -MaterialOutputRoot $gameMaterialDir `
            -ParticleInputRoot $contentParticleDir `
            -ParticleOutputRoot $gameParticleDir `
            -SoundInputRoot $contentSoundDir `
            -SoundOutputRoot $gameSoundDir
    }
)

$removedExtraneousCompiled = Remove-ExtraneousCompiledOutputs `
    -ExpectedPaths $expectedCompiledOutputs `
    -MaterialOutputRoot $gameMaterialDir `
    -ParticleOutputRoot $gameParticleDir `
    -SoundOutputRoot $gameSoundDir
if ($removedExtraneousCompiled -gt 0) {
    Write-Host "Removed $removedExtraneousCompiled compiled outputs not backed by current menu sources."
}

$missingOutputs = @(
    foreach ($outputPath in $expectedCompiledOutputs) {
        if (!(Test-Path -LiteralPath $outputPath)) {
            $outputPath
        }
    }
)

$contentChanges = $materialSync.Changed + $particleSync.Changed + $soundSync.Changed
$needsCompiler = $ForceAssetRebuild.IsPresent -or
    $previousBuildWasInterrupted -or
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

Assert-BoxSoundAssetContract `
    -SourceMaterialDir $sourceMaterialDir `
    -ContentMaterialDir $contentMaterialDir `
    -GameMaterialDir $gameMaterialDir `
    -SourceParticleDir $sourceParticleDir `
    -ContentParticleDir $contentParticleDir `
    -GameParticleDir $gameParticleDir `
    -SourceSoundDir $sourceSoundDir `
    -ContentSoundDir $contentSoundDir `
    -GameSoundDir $gameSoundDir

$compiledManifestPath = Join-Path $projectRoot "build\source2_compiled_manifest.txt"
$manifestCount = Write-CompiledAssetManifest `
    -GameAddonRoot $gameAddonRoot `
    -CompiledPaths $expectedCompiledOutputs `
    -ManifestPath $compiledManifestPath
Write-Host "Compiled asset manifest: $manifestCount files at $compiledManifestPath"

Remove-Item -LiteralPath $compilePendingMarker -Force

Write-Host "Compiled Source 2 assets for addon '$AddonName'."
Write-Host "Content source: $contentAddonRoot"
Write-Host "Compiled game assets are under: $(Join-Path $Cs2Root "game\csgo_addons\$AddonName")"
