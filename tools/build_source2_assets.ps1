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
$sourceSoundDir = Join-Path $sourceRoot "sounds\dagou"
$sourceSoundEventDir = Join-Path $sourceRoot "soundevents"
$contentAddonRoot = Join-Path $Cs2Root "content\csgo_addons\$AddonName"
$contentMaterialDir = Join-Path $contentAddonRoot "materials\swift_particle_menu"
$contentParticleDir = Join-Path $contentAddonRoot "particles\swift_particle_menu"
$contentSoundDir = Join-Path $contentAddonRoot "sounds\dagou"
$contentSoundEventDir = Join-Path $contentAddonRoot "soundevents"
$gameAddonRoot = Join-Path $Cs2Root "game\csgo_addons\$AddonName"
$gameMaterialDir = Join-Path $gameAddonRoot "materials\swift_particle_menu"
$gameParticleDir = Join-Path $gameAddonRoot "particles\swift_particle_menu"
$gameSoundDir = Join-Path $gameAddonRoot "sounds\dagou"
$gameSoundEventDir = Join-Path $gameAddonRoot "soundevents"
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
        [Parameter(Mandatory = $true)][string]$SoundOutputRoot,
        [Parameter(Mandatory = $true)][string]$SoundEventInputRoot,
        [Parameter(Mandatory = $true)][string]$SoundEventOutputRoot
    )

    $sourcePath = [System.IO.Path]::GetFullPath($SourceFile.FullName)
    $materialRoot = [System.IO.Path]::GetFullPath($MaterialInputRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar)
    $particleRoot = [System.IO.Path]::GetFullPath($ParticleInputRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar)
    $soundRoot = [System.IO.Path]::GetFullPath($SoundInputRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar)
    $soundEventRoot = [System.IO.Path]::GetFullPath(
        $SoundEventInputRoot).TrimEnd(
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
        },
        @{
            Input = $soundEventRoot
            Output = $SoundEventOutputRoot
            Extension = $null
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
        Get-ChildItem -LiteralPath $SourceSoundDir -File -Filter "*.mp3")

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

function Assert-BlackjackAssetContract {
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
        Get-ChildItem -LiteralPath $SourceMaterialDir -File -Filter "blackjack_*.vtex")
    $particleSources = @(
        Get-ChildItem -LiteralPath $SourceParticleDir -File -Filter "blackjack_*.vpcf")
    $blackjackSourceSoundDir = Join-Path $SourceSoundDir "blackjack"
    $blackjackContentSoundDir = Join-Path $ContentSoundDir "blackjack"
    $blackjackGameSoundDir = Join-Path $GameSoundDir "blackjack"
    $soundSources = @(
        Get-ChildItem -LiteralPath $blackjackSourceSoundDir -File -Filter "blackjack_*.mp3")
    if ($materialSources.Count -ne 7 -or
        $particleSources.Count -ne 31 -or
        $soundSources.Count -ne 9) {
        throw (
            "Blackjack source contract is incomplete: " +
            "$($materialSources.Count)/7 VTEX, " +
            "$($particleSources.Count)/31 VPCF, " +
            "$($soundSources.Count)/9 MP3.")
    }

    foreach ($sourceFile in $materialSources) {
        $contentPath = Join-Path $ContentMaterialDir $sourceFile.Name
        if (!(Test-FileContentEqual -Source $sourceFile -Destination $contentPath)) {
            throw "Blackjack material source is stale or missing: $contentPath"
        }

        $compiledPath = Join-Path $GameMaterialDir ($sourceFile.Name + "_c")
        if (!(Test-Path -LiteralPath $compiledPath)) {
            throw "Blackjack compiled material is missing: $compiledPath"
        }
    }

    foreach ($sourceFile in $particleSources) {
        $contentPath = Join-Path $ContentParticleDir $sourceFile.Name
        if (!(Test-FileContentEqual -Source $sourceFile -Destination $contentPath)) {
            throw "Blackjack particle source is stale or missing: $contentPath"
        }

        $compiledPath = Join-Path $GameParticleDir ($sourceFile.Name + "_c")
        if (!(Test-Path -LiteralPath $compiledPath)) {
            throw "Blackjack compiled particle is missing: $compiledPath"
        }
    }

    foreach ($sourceFile in $soundSources) {
        $contentPath = Join-Path $blackjackContentSoundDir $sourceFile.Name
        if (!(Test-FileContentEqual -Source $sourceFile -Destination $contentPath)) {
            throw "Blackjack MP3 source is stale or missing: $contentPath"
        }

        $compiledPath = Join-Path $blackjackGameSoundDir (
            [System.IO.Path]::ChangeExtension($sourceFile.Name, ".vsnd_c"))
        if (!(Test-Path -LiteralPath $compiledPath)) {
            throw "Blackjack compiled audio is missing: $compiledPath"
        }

        $compiledFile = Get-Item -LiteralPath $compiledPath
        if ($compiledFile.LastWriteTimeUtc -lt $sourceFile.LastWriteTimeUtc) {
            throw "Blackjack compiled audio is older than its source: $compiledPath"
        }
    }

    Write-Host (
        "Blackjack asset contract verified: {0} VTEX, {1} VPCF, and {2} VSND outputs." -f
        $materialSources.Count,
        $particleSources.Count,
        $soundSources.Count)
}

function Assert-SmbSoundAssetContract {
    param(
        [Parameter(Mandatory = $true)][string]$SourceSoundDir,
        [Parameter(Mandatory = $true)][string]$ContentSoundDir,
        [Parameter(Mandatory = $true)][string]$GameSoundDir,
        [Parameter(Mandatory = $true)][string]$SourceSoundEventDir,
        [Parameter(Mandatory = $true)][string]$ContentSoundEventDir,
        [Parameter(Mandatory = $true)][string]$GameSoundEventDir
    )

    $sourceDir = Join-Path $SourceSoundDir "smb_private"
    if (!(Test-Path -LiteralPath $sourceDir -PathType Container)) {
        Write-Host "Private SMB sound pack is not installed; skipping its asset contract."
        return
    }

    $contentDir = Join-Path $ContentSoundDir "smb_private"
    $gameDir = Join-Path $GameSoundDir "smb_private"
    $wavSources = @(
        Get-ChildItem -LiteralPath $sourceDir -File -Filter "*.wav")
    $mp3Sources = @(
        Get-ChildItem -LiteralPath $sourceDir -File -Filter "*.mp3")
    $soundSources = @($wavSources + $mp3Sources)
    if ($soundSources.Count -eq 0) {
        Write-Host "Private SMB sound pack is empty; skipping its asset contract."
        return
    }
    if ($wavSources.Count -ne 19 -or $mp3Sources.Count -ne 16) {
        throw (
            "Private SMB sound source contract is incomplete: " +
            "$($wavSources.Count)/19 event WAV and " +
            "$($mp3Sources.Count)/16 music MP3.")
    }

    foreach ($sourceFile in $soundSources) {
        $contentPath = Join-Path $contentDir $sourceFile.Name
        if (!(Test-FileContentEqual -Source $sourceFile -Destination $contentPath)) {
            throw "Private SMB sound source is stale or missing: $contentPath"
        }

        $compiledPath = Join-Path $gameDir (
            [System.IO.Path]::ChangeExtension($sourceFile.Name, ".vsnd_c"))
        if (!(Test-Path -LiteralPath $compiledPath)) {
            throw "Private SMB compiled audio is missing: $compiledPath"
        }
    }

    $soundEventName = "soundevents_swift_particle_menu_smb.vsndevts"
    $sourceSoundEvent = Join-Path $SourceSoundEventDir $soundEventName
    $contentSoundEvent = Join-Path $ContentSoundEventDir $soundEventName
    $compiledSoundEvent = Join-Path $GameSoundEventDir (
        $soundEventName + "_c")
    if (!(Test-Path -LiteralPath $sourceSoundEvent -PathType Leaf)) {
        throw "Private SMB music sound-event source is missing: $sourceSoundEvent"
    }
    if (!(Test-FileContentEqual `
            -Source (Get-Item -LiteralPath $sourceSoundEvent) `
            -Destination $contentSoundEvent)) {
        throw "Private SMB music sound-event content is stale: $contentSoundEvent"
    }
    if (!(Test-Path -LiteralPath $compiledSoundEvent -PathType Leaf)) {
        throw "Private SMB compiled music sound event is missing: $compiledSoundEvent"
    }
    $legacyCompiledSoundEvent = Join-Path $GameSoundEventDir (
        "swift_particle_menu\smb_private_music.vsndevts_c")
    if (Test-Path -LiteralPath $legacyCompiledSoundEvent) {
        throw "Legacy undiscoverable SMB sound event remains: $legacyCompiledSoundEvent"
    }
    $legacyAddonSoundEvent = Join-Path $GameSoundEventDir (
        "soundevents_addon.vsndevts_c")
    if (Test-Path -LiteralPath $legacyAddonSoundEvent) {
        throw "Legacy collision-prone SMB sound event remains: $legacyAddonSoundEvent"
    }

    Write-Host (
        "Private SMB sound asset contract verified: " +
        "{0} event WAV, {1} music MP3/VSND, and 1 VSNDEVTS output." -f
        $wavSources.Count,
        $mp3Sources.Count)
}

function Remove-StaleSmbCompiledSounds {
    param(
        [Parameter(Mandatory = $true)][string]$SourceSoundDir,
        [Parameter(Mandatory = $true)][string]$GameSoundDir
    )

    $sourceDir = Join-Path $SourceSoundDir "smb_private"
    if (!(Test-Path -LiteralPath $sourceDir -PathType Container)) {
        return
    }

    $gameDir = Join-Path $GameSoundDir "smb_private"
    Assert-GeneratedDirectory `
        -Path $gameDir `
        -ExpectedParent $GameSoundDir `
        -ExpectedLeaf "smb_private"
    if (!(Test-Path -LiteralPath $gameDir -PathType Container)) {
        return
    }

    $expected = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    foreach ($sourceFile in Get-ChildItem -LiteralPath $sourceDir -File |
        Where-Object { $_.Extension -in @(".mp3", ".wav") }) {
        [void]$expected.Add(
            [System.IO.Path]::ChangeExtension($sourceFile.Name, ".vsnd_c"))
    }

    foreach ($compiledFile in Get-ChildItem -LiteralPath $gameDir -File -Filter "*.vsnd_c") {
        if (!$expected.Contains($compiledFile.Name)) {
            Remove-Item -LiteralPath $compiledFile.FullName -Force
            Write-Host "Removed stale SMB compiled sound: $($compiledFile.Name)"
        }
    }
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
New-Item -ItemType Directory -Force -Path $sourceSoundEventDir | Out-Null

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
$soundEventSync = Sync-GeneratedDirectory `
    -Source $sourceSoundEventDir `
    -Destination $contentSoundEventDir `
    -ExpectedParent $contentAddonRoot `
    -ExpectedLeaf "soundevents"

Write-Host (
    "Content sync: {0} copied, {1} removed, {2} unchanged." -f
    ($materialSync.Copied + $particleSync.Copied + $soundSync.Copied +
        $soundEventSync.Copied),
    ($materialSync.Removed + $particleSync.Removed + $soundSync.Removed +
        $soundEventSync.Removed),
    ($materialSync.Unchanged + $particleSync.Unchanged + $soundSync.Unchanged +
        $soundEventSync.Unchanged))

Remove-StaleSmbCompiledSounds `
    -SourceSoundDir $sourceSoundDir `
    -GameSoundDir $gameSoundDir

$sourceSmbMusicSoundEvent = Join-Path $sourceSoundEventDir (
    "soundevents_swift_particle_menu_smb.vsndevts")
$compiledSmbMusicSoundEvent = Join-Path $gameSoundEventDir (
    "soundevents_swift_particle_menu_smb.vsndevts_c")
if (!(Test-Path -LiteralPath $sourceSmbMusicSoundEvent -PathType Leaf) -and
    (Test-Path -LiteralPath $compiledSmbMusicSoundEvent -PathType Leaf)) {
    Remove-Item -LiteralPath $compiledSmbMusicSoundEvent -Force
    Write-Host "Removed stale SMB compiled music sound event."
}
$legacyCompiledSmbMusicSoundEvent = Join-Path $gameSoundEventDir (
    "swift_particle_menu\smb_private_music.vsndevts_c")
if (Test-Path -LiteralPath $legacyCompiledSmbMusicSoundEvent -PathType Leaf) {
    Remove-Item -LiteralPath $legacyCompiledSmbMusicSoundEvent -Force
    Write-Host "Removed legacy undiscoverable SMB compiled music sound event."
}
$legacyAddonSmbMusicSoundEvent = Join-Path $gameSoundEventDir (
    "soundevents_addon.vsndevts_c")
if (Test-Path -LiteralPath $legacyAddonSmbMusicSoundEvent -PathType Leaf) {
    Remove-Item -LiteralPath $legacyAddonSmbMusicSoundEvent -Force
    Write-Host "Removed legacy collision-prone SMB compiled music sound event."
}

# Generated SMB atlases use revisioned logical names so a client cannot keep a
# stale texture/sequence table after a VPK update. Reconcile only SMB-owned
# compiled outputs whose matching source no longer exists; otherwise retired
# revisions would stay in the packed VPK indefinitely.
if (Test-Path -LiteralPath $gameMaterialDir) {
    foreach ($compiledMaterial in Get-ChildItem -LiteralPath $gameMaterialDir `
        -File -Filter "smb_private_*.vtex_c") {
        $sourceName = $compiledMaterial.Name -replace '_c$', ''
        if (Test-Path -LiteralPath (Join-Path $contentMaterialDir $sourceName)) {
            continue
        }
        Remove-Item -LiteralPath $compiledMaterial.FullName -Force
        Write-Host "Removed stale SMB compiled material: $($compiledMaterial.Name)"
    }
}
if (Test-Path -LiteralPath $gameParticleDir) {
    foreach ($compiledParticle in Get-ChildItem -LiteralPath $gameParticleDir `
        -File -Filter "smb_*.vpcf_c") {
        $sourceName = $compiledParticle.Name -replace '_c$', ''
        if (Test-Path -LiteralPath (Join-Path $contentParticleDir $sourceName)) {
            continue
        }
        Remove-Item -LiteralPath $compiledParticle.FullName -Force
        Write-Host "Removed stale SMB compiled particle: $($compiledParticle.Name)"
    }
}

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
    (Join-Path $gameParticleDir "smb_actors_root.vpcf_c"),
    (Join-Path $gameParticleDir "smb_hud_root.vpcf_c"),
    (Join-Path $gameParticleDir "smb_hud_group_00_root.vpcf_c"),
    (Join-Path $gameParticleDir "smb_hud_group_01_root.vpcf_c"),
    (Join-Path $gameParticleDir "smb_hud_digit_11.vpcf_c"),
    (Join-Path $gameParticleDir "smb_hud_digit_12.vpcf_c"),
    (Join-Path $gameMaterialDir "smb_private_hud.vtex_c")
)
for ($legacySmbRow = 0; $legacySmbRow -lt 15; $legacySmbRow++) {
    $obsoleteCompiledOutputs += Join-Path $gameParticleDir (
        "smb_tile_row_{0:D2}_root.vpcf_c" -f $legacySmbRow)
}
for ($retiredSmbRow = 0; $retiredSmbRow -lt 15; $retiredSmbRow++) {
    foreach ($retiredSmbColumn in @(
            if ($retiredSmbRow -lt 2) { 0..17 } else { @(17) })) {
        $obsoleteCompiledOutputs += Join-Path $gameParticleDir (
            "smb_tile_r{0:D2}_c{1:D2}.vpcf_c" -f
            $retiredSmbRow,
            $retiredSmbColumn)
    }
    if ($retiredSmbRow -lt 2) {
        for ($retiredSmbGroup = 0; $retiredSmbGroup -lt 2; $retiredSmbGroup++) {
            $obsoleteCompiledOutputs += Join-Path $gameParticleDir (
                "smb_tile_r{0:D2}_g{1:D2}_root.vpcf_c" -f
                $retiredSmbRow,
                $retiredSmbGroup)
        }
    }
}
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
$sourceSoundRoot = [System.IO.Path]::GetFullPath($sourceSoundDir)
$compilerInputs += @(
    foreach ($sourceSoundFile in @(
            Get-ChildItem -LiteralPath $sourceSoundDir -File -Recurse |
                Where-Object { $_.Extension -in @(".mp3", ".wav") })) {
        $relativePath = [System.IO.Path]::GetRelativePath(
            $sourceSoundRoot,
            $sourceSoundFile.FullName)
        Get-Item -LiteralPath (Join-Path $contentSoundDir $relativePath)
    })
$compilerInputs += @(
    Get-ChildItem -LiteralPath $contentSoundEventDir -File -Recurse `
        -Filter "*.vsndevts")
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
            -ParticleInputRoot $contentParticleDir `
            -ParticleOutputRoot $gameParticleDir `
            -SoundInputRoot $contentSoundDir `
            -SoundOutputRoot $gameSoundDir `
            -SoundEventInputRoot $contentSoundEventDir `
            -SoundEventOutputRoot $gameSoundEventDir
        if (!(Test-Path -LiteralPath $outputPath)) {
            $outputPath
        }
    }
)

$contentChanges =
    $materialSync.Changed +
    $particleSync.Changed +
    $soundSync.Changed +
    $soundEventSync.Changed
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

Assert-BlackjackAssetContract `
    -SourceMaterialDir $sourceMaterialDir `
    -ContentMaterialDir $contentMaterialDir `
    -GameMaterialDir $gameMaterialDir `
    -SourceParticleDir $sourceParticleDir `
    -ContentParticleDir $contentParticleDir `
    -GameParticleDir $gameParticleDir `
    -SourceSoundDir $sourceSoundDir `
    -ContentSoundDir $contentSoundDir `
    -GameSoundDir $gameSoundDir

Assert-SmbSoundAssetContract `
    -SourceSoundDir $sourceSoundDir `
    -ContentSoundDir $contentSoundDir `
    -GameSoundDir $gameSoundDir `
    -SourceSoundEventDir $sourceSoundEventDir `
    -ContentSoundEventDir $contentSoundEventDir `
    -GameSoundEventDir $gameSoundEventDir

Remove-Item -LiteralPath $compilePendingMarker -Force -ErrorAction SilentlyContinue

Write-Host "Compiled Source 2 assets for addon '$AddonName'."
Write-Host "Content source: $contentAddonRoot"
Write-Host "Compiled game assets are under: $(Join-Path $Cs2Root "game\csgo_addons\$AddonName")"
