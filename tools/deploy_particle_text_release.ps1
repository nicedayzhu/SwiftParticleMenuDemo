param(
    [string]$ServerRoot = "F:\csgoserver_win\cs2",
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_menu_demo",
    [string]$VpkEditCli = "F:\cs2dev\SkinTools\VPKEdit-Windows-Standalone-msvc-Release\vpkeditcli.exe"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwsh) {
        throw "PowerShell 7+ (pwsh) is required for particle-text deployment."
    }
    & $pwsh.Source -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath `
        -ServerRoot $ServerRoot -Cs2Root $Cs2Root -AddonName $AddonName -VpkEditCli $VpkEditCli
    exit $LASTEXITCODE
}

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$sourceMaterialDir = Join-Path $projectRoot "resources_src\materials\swift_particle_menu"
$sourceParticleDir = Join-Path $projectRoot "resources_src\particles\swift_particle_menu"
$contentAddonRoot = Join-Path $Cs2Root "content\csgo_addons\$AddonName"
$contentMaterialDir = Join-Path $contentAddonRoot "materials\swift_particle_menu"
$contentParticleDir = Join-Path $contentAddonRoot "particles\swift_particle_menu"
$gameAddonRoot = Join-Path $Cs2Root "game\csgo_addons\$AddonName"
$gameMaterialDir = Join-Path $gameAddonRoot "materials\swift_particle_menu"
$gameParticleDir = Join-Path $gameAddonRoot "particles\swift_particle_menu"
$resourceCompiler = Join-Path $Cs2Root "game\bin\win64\resourcecompiler.exe"
$gameDir = Join-Path $Cs2Root "game\csgo"
$localVpk = Join-Path $Cs2Root "game\csgo\overrides\$AddonName.vpk"
$serverVpk = Join-Path $ServerRoot "game\csgo\overrides\$AddonName.vpk"
$publishDir = Join-Path $projectRoot "build\publish\SwiftParticleMenuDemo"
$serverPluginDir = Join-Path $ServerRoot "game\csgo\addons\swiftlys2\plugins\SwiftParticleMenuDemo"
$manifestName = "particle_text_ui_manifest.json"

function Assert-PathExists {
    param([string]$Path, [string]$Description)
    if (!(Test-Path -LiteralPath $Path)) {
        throw "$Description not found: $Path"
    }
}

function Get-FileSha256 {
    param([string]$Path)
    return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash
}

function Assert-FileHashEqual {
    param([string]$ExpectedPath, [string]$ActualPath, [string]$Description)
    Assert-PathExists -Path $ExpectedPath -Description "$Description source"
    Assert-PathExists -Path $ActualPath -Description "$Description destination"
    if ((Get-FileSha256 $ExpectedPath) -ne (Get-FileSha256 $ActualPath)) {
        throw "$Description hash mismatch: $ExpectedPath <> $ActualPath"
    }
}

function Sync-ParticleTextDirectory {
    param([string]$Source, [string]$Destination)

    New-Item -ItemType Directory -Force -Path $Destination | Out-Null
    $expected = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    $copied = 0
    foreach ($sourceFile in Get-ChildItem -LiteralPath $Source -File -Filter "particle_text_runtime*" -Recurse) {
        $relativePath = [System.IO.Path]::GetRelativePath($Source, $sourceFile.FullName)
        [void]$expected.Add($relativePath)
        $destinationPath = Join-Path $Destination $relativePath
        $matches = (Test-Path -LiteralPath $destinationPath) -and
            ((Get-Item -LiteralPath $destinationPath).Length -eq $sourceFile.Length) -and
            ((Get-FileSha256 $destinationPath) -eq (Get-FileSha256 $sourceFile.FullName))
        if (!$matches) {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destinationPath) | Out-Null
            Copy-Item -LiteralPath $sourceFile.FullName -Destination $destinationPath -Force
            $copied++
        }
    }

    # Generated ptext resources are exclusively named particle_text_runtime*.
    # Restrict deletion to that prefix so this command cannot affect menu or
    # pspeed assets.
    foreach ($destinationFile in Get-ChildItem -LiteralPath $Destination -File -Filter "particle_text_runtime*" -Recurse) {
        $relativePath = [System.IO.Path]::GetRelativePath($Destination, $destinationFile.FullName)
        if (!$expected.Contains($relativePath)) {
            Remove-Item -LiteralPath $destinationFile.FullName -Force
        }
    }
    return $copied
}

function Assert-ParticleTextArtifacts {
    param([string]$SourceParticleDir, [string]$ContentParticleDir, [string]$GameParticleDir)

    $sources = @(Get-ChildItem -LiteralPath $SourceParticleDir -File -Filter "particle_text_runtime*.vpcf")
    if ($sources.Count -eq 0) {
        throw "No particle-text VPCF files were generated."
    }
    foreach ($source in $sources) {
        $content = Join-Path $ContentParticleDir $source.Name
        Assert-FileHashEqual -ExpectedPath $source.FullName -ActualPath $content -Description "Particle-text VPCF source"
        $compiled = Join-Path $GameParticleDir ($source.Name + "_c")
        Assert-PathExists -Path $compiled -Description "Particle-text VPCF_C"
        if ((Get-Item -LiteralPath $compiled).LastWriteTimeUtc -lt $source.LastWriteTimeUtc) {
            throw "Particle-text VPCF_C is stale: $compiled"
        }
    }
    Write-Host "Verified $($sources.Count) particle-text VPCF/VPCF_C pairs."
}

Assert-PathExists -Path $resourceCompiler -Description "resourcecompiler.exe"
Assert-PathExists -Path $VpkEditCli -Description "VPKEdit CLI"
Assert-PathExists -Path $serverPluginDir -Description "Server plugin directory"

Push-Location $projectRoot
try {
    # The generator owns the manifest, atlas materials, root and all 7 x 57
    # glyph-bank VPCFs. Regenerate them as one contract before copying any.
    & (Join-Path $PSScriptRoot "generate_particle_text_assets.ps1")

    $materialCopied = Sync-ParticleTextDirectory -Source $sourceMaterialDir -Destination $contentMaterialDir
    $particleCopied = Sync-ParticleTextDirectory -Source $sourceParticleDir -Destination $contentParticleDir
    Write-Host "Particle-text content sync: $($materialCopied + $particleCopied) files updated."

    $compilerInputs = @(
        Get-ChildItem -LiteralPath $contentMaterialDir -File -Filter "particle_text_runtime*.vtex"
        Get-ChildItem -LiteralPath $contentParticleDir -File -Filter "particle_text_runtime*.vpcf"
    ) | Sort-Object FullName
    if ($compilerInputs.Count -eq 0) {
        throw "No particle-text compiler inputs were found."
    }
    $fileList = Join-Path $projectRoot "build\particle_text_compile_inputs.txt"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $fileList) | Out-Null
    [System.IO.File]::WriteAllLines($fileList, [string[]]$compilerInputs.FullName, [System.Text.UTF8Encoding]::new($false))
    & $resourceCompiler -game $gameDir -filelist $fileList -f -nop4
    if ($LASTEXITCODE -ne 0) {
        throw "resourcecompiler failed with exit code $LASTEXITCODE"
    }
    Assert-ParticleTextArtifacts -SourceParticleDir $sourceParticleDir -ContentParticleDir $contentParticleDir -GameParticleDir $gameParticleDir

    # Build the exact plugin that interprets this v2 manifest. Only copy the
    # runtime binary files below: menu_config.json and all other plugin data
    # remain untouched on the server.
    dotnet publish -c Release /p:SkipZip=true

    & (Join-Path $PSScriptRoot "package_override_vpk.ps1") `
        -Cs2Root $Cs2Root -AddonName $AddonName -VpkEditCli $VpkEditCli
    Assert-PathExists -Path $localVpk -Description "Local override VPK"
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $serverVpk) | Out-Null
    Copy-Item -LiteralPath $localVpk -Destination $serverVpk -Force
    Assert-FileHashEqual -ExpectedPath $localVpk -ActualPath $serverVpk -Description "Server override VPK"

    $localManifest = Join-Path $projectRoot $manifestName
    $serverManifest = Join-Path $serverPluginDir $manifestName
    foreach ($runtimeFileName in @(
            "SwiftParticleMenuDemo.dll",
            "SwiftParticleMenuDemo.deps.json",
            "SwiftParticleMenuDemo.runtimeconfig.json",
            "SwiftParticleMenuDemo.pdb")) {
        $sourceRuntimeFile = Join-Path $publishDir $runtimeFileName
        if (Test-Path -LiteralPath $sourceRuntimeFile) {
            Copy-Item -LiteralPath $sourceRuntimeFile -Destination (Join-Path $serverPluginDir $runtimeFileName) -Force
        }
    }
    Assert-FileHashEqual `
        -ExpectedPath (Join-Path $publishDir "SwiftParticleMenuDemo.dll") `
        -ActualPath (Join-Path $serverPluginDir "SwiftParticleMenuDemo.dll") `
        -Description "Server plugin DLL"
    Copy-Item -LiteralPath $localManifest -Destination $serverManifest -Force
    Assert-FileHashEqual -ExpectedPath $localManifest -ActualPath $serverManifest -Description "Particle-text manifest"

    Write-Host "Particle-text release deployed as one verified contract. Restart the dedicated server before testing."
}
finally {
    Pop-Location
}
