param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_blackjack_demo",
    [switch]$SkipGenerate,
    [switch]$ForceAssetRebuild,
    [switch]$VerboseAssetCompiler
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    throw "PowerShell 7+ (pwsh) is required."
}

$projectRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))
$resourceCompiler = Join-Path $Cs2Root "game\bin\win64\resourcecompiler.exe"
$gameRoot = Join-Path $Cs2Root "game\csgo"
$contentRoot = Join-Path $Cs2Root "content\csgo_addons\$AddonName"
$compiledRoot = Join-Path $Cs2Root "game\csgo_addons\$AddonName"
$sourceMaterialDir = Join-Path $projectRoot "resources_src\materials\swift_particle_menu"
$sourceParticleDir = Join-Path $projectRoot "resources_src\particles\swift_particle_menu"
$sourceSoundDir = Join-Path $projectRoot "resources_src\sounds\dagou\blackjack"
$contentMaterialDir = Join-Path $contentRoot "materials\swift_particle_menu"
$contentParticleDir = Join-Path $contentRoot "particles\swift_particle_menu"
$contentSoundDir = Join-Path $contentRoot "sounds\dagou\blackjack"
$compiledMaterialDir = Join-Path $compiledRoot "materials\swift_particle_menu"
$compiledParticleDir = Join-Path $compiledRoot "particles\swift_particle_menu"
$compiledSoundDir = Join-Path $compiledRoot "sounds\dagou\blackjack"

foreach ($required in @($resourceCompiler, $sourceMaterialDir, $sourceParticleDir, $sourceSoundDir)) {
    if (!(Test-Path -LiteralPath $required)) {
        throw "Required path not found: $required"
    }
}

if (!$SkipGenerate) {
    & (Join-Path $PSScriptRoot "generate_blackjack_assets.ps1")
    if ($LASTEXITCODE -ne 0) {
        throw "Blackjack asset generation failed with exit code $LASTEXITCODE"
    }
}

function Sync-FilteredFiles {
    param(
        [string]$Source,
        [string]$Destination,
        [string]$Filter,
        [switch]$Recurse
    )

    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    $sourceFiles = if ($Recurse) {
        @(Get-ChildItem -LiteralPath $Source -File -Recurse -Filter $Filter)
    }
    else {
        @(Get-ChildItem -LiteralPath $Source -File -Filter $Filter)
    }
    $expected = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    foreach ($sourceFile in $sourceFiles) {
        $relative = [System.IO.Path]::GetRelativePath($Source, $sourceFile.FullName)
        [void]$expected.Add($relative)
        $destinationFile = Join-Path $Destination $relative
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destinationFile) | Out-Null
        Copy-Item -LiteralPath $sourceFile.FullName -Destination $destinationFile -Force
    }

    foreach ($destinationFile in @(Get-ChildItem -LiteralPath $Destination -File -Recurse -Filter $Filter)) {
        $relative = [System.IO.Path]::GetRelativePath($Destination, $destinationFile.FullName)
        if (!$expected.Contains($relative)) {
            Remove-Item -LiteralPath $destinationFile.FullName -Force
        }
    }

    return $sourceFiles
}

function Remove-ExtraneousCompiledOutputs {
    param(
        [Parameter(Mandatory = $true)][string[]]$ExpectedPaths,
        [Parameter(Mandatory = $true)][hashtable[]]$ManagedRoots
    )

    $expected = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    foreach ($path in $ExpectedPaths) {
        [void]$expected.Add([System.IO.Path]::GetFullPath($path))
    }

    $removed = 0
    foreach ($managedRoot in $ManagedRoots) {
        if (!(Test-Path -LiteralPath $managedRoot.Root)) { continue }
        foreach ($file in Get-ChildItem `
            -LiteralPath $managedRoot.Root `
            -File `
            -Recurse `
            -Filter $managedRoot.Filter) {
            $fullPath = [System.IO.Path]::GetFullPath($file.FullName)
            if (!$expected.Contains($fullPath)) {
                Remove-Item -LiteralPath $fullPath -Force
                $removed++
            }
        }
    }
    return $removed
}

function Write-CompiledAssetManifest {
    param(
        [Parameter(Mandatory = $true)][string]$CompiledRoot,
        [Parameter(Mandatory = $true)][string[]]$ExpectedPaths,
        [Parameter(Mandatory = $true)][string]$ManifestPath
    )

    $fullRoot = [System.IO.Path]::GetFullPath($CompiledRoot).TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar)
    $prefix = $fullRoot + [System.IO.Path]::DirectorySeparatorChar
    $entries = @(
        foreach ($path in $ExpectedPaths) {
            $fullPath = [System.IO.Path]::GetFullPath($path)
            if (!$fullPath.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "Compiled output is outside the Blackjack addon root: $fullPath"
            }
            if (!(Test-Path -LiteralPath $fullPath)) {
                throw "Expected compiled Blackjack output is missing: $fullPath"
            }
            [System.IO.Path]::GetRelativePath($fullRoot, $fullPath)
        })
    $entries = @($entries | Sort-Object -Unique)
    [System.IO.File]::WriteAllLines(
        $ManifestPath,
        [string[]]$entries,
        [System.Text.UTF8Encoding]::new($false))
    return $entries.Count
}

$materialFiles = @(Sync-FilteredFiles $sourceMaterialDir $contentMaterialDir "blackjack_*")
$particleFiles = @(Sync-FilteredFiles $sourceParticleDir $contentParticleDir "blackjack_*.vpcf")
$soundFiles = @(Sync-FilteredFiles $sourceSoundDir $contentSoundDir "blackjack_*.mp3")

$compilerInputs = @(
    @(Get-ChildItem -LiteralPath $contentMaterialDir -File -Filter "blackjack_*.vtex")
    @(Get-ChildItem -LiteralPath $contentParticleDir -File -Filter "blackjack_*.vpcf")
    @(Get-ChildItem -LiteralPath $contentSoundDir -File -Filter "blackjack_*.mp3")
) | Sort-Object FullName

if ($compilerInputs.Count -eq 0) {
    throw "No Blackjack Source 2 compiler inputs were found."
}

$expectedOutputs = @()
$expectedOutputs += @(
    Get-ChildItem -LiteralPath $contentMaterialDir -File -Filter "blackjack_*.vtex" |
        ForEach-Object { Join-Path $compiledMaterialDir ($_.Name + "_c") })
$expectedOutputs += @(
    Get-ChildItem -LiteralPath $contentParticleDir -File -Filter "blackjack_*.vpcf" |
        ForEach-Object { Join-Path $compiledParticleDir ($_.Name + "_c") })
$expectedOutputs += @(
    Get-ChildItem -LiteralPath $contentSoundDir -File -Filter "blackjack_*.mp3" |
        ForEach-Object {
            Join-Path $compiledSoundDir ([System.IO.Path]::ChangeExtension($_.Name, ".vsnd_c"))
        })

$removedCompiled = Remove-ExtraneousCompiledOutputs `
    -ExpectedPaths $expectedOutputs `
    -ManagedRoots @(
        @{ Root = $compiledMaterialDir; Filter = "*.vtex_c" },
        @{ Root = $compiledParticleDir; Filter = "*.vpcf_c" },
        @{ Root = $compiledSoundDir; Filter = "*.vsnd_c" })
if ($removedCompiled -gt 0) {
    Write-Host "Removed $removedCompiled stale Blackjack compiled outputs."
}

$buildDir = Join-Path $projectRoot "build"
New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
$fileListPath = Join-Path $buildDir "blackjack_source2_compile_inputs.txt"
[System.IO.File]::WriteAllLines(
    $fileListPath,
    [string[]]$compilerInputs.FullName,
    [System.Text.UTF8Encoding]::new($false))

$compilerArgs = @("-game", $gameRoot, "-filelist", $fileListPath, "-nop4")
if ($ForceAssetRebuild) { $compilerArgs += "-f" }
if ($VerboseAssetCompiler) { $compilerArgs += "-v" }
& $resourceCompiler @compilerArgs
if ($LASTEXITCODE -ne 0) {
    throw "resourcecompiler failed with exit code $LASTEXITCODE"
}

$missing = @($expectedOutputs | Where-Object { !(Test-Path -LiteralPath $_) })
if ($missing.Count -ne 0) {
    throw "Missing compiled Blackjack resources: $($missing -join ', ')"
}

$vtexCount = @(Get-ChildItem -LiteralPath $contentMaterialDir -File -Filter "blackjack_*.vtex").Count
$vpcfCount = @(Get-ChildItem -LiteralPath $contentParticleDir -File -Filter "blackjack_*.vpcf").Count
$soundCount = @(Get-ChildItem -LiteralPath $contentSoundDir -File -Filter "blackjack_*.mp3").Count
if ($vtexCount -ne 7 -or $vpcfCount -ne 31 -or $soundCount -ne 9) {
    throw "Blackjack asset contract mismatch: $vtexCount/7 VTEX, $vpcfCount/31 VPCF, $soundCount/9 MP3."
}

$manifestPath = Join-Path $buildDir "source2_compiled_manifest.txt"
$manifestCount = Write-CompiledAssetManifest `
    -CompiledRoot $compiledRoot `
    -ExpectedPaths $expectedOutputs `
    -ManifestPath $manifestPath

Write-Host "Blackjack assets compiled: $vtexCount VTEX, $vpcfCount VPCF, $soundCount audio files."
Write-Host "Compiled asset manifest: $manifestCount files at $manifestPath"
Write-Host "Compiled addon: $compiledRoot"
