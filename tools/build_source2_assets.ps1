param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_menu_demo",
    [string]$MenuConfigPath = (Join-Path $PSScriptRoot "..\menu_config.json")
)

$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwsh) {
        throw "PowerShell 7+ (pwsh) is required for stable menu asset builds."
    }

    & $pwsh.Source `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -File $PSCommandPath `
        -Cs2Root $Cs2Root `
        -AddonName $AddonName `
        -MenuConfigPath $MenuConfigPath
    exit $LASTEXITCODE
}

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$sourceRoot = Join-Path $projectRoot "resources_src"
$sourceMaterialDir = Join-Path $sourceRoot "materials\swift_particle_menu"
$sourceParticleDir = Join-Path $sourceRoot "particles\swift_particle_menu"
$contentAddonRoot = Join-Path $Cs2Root "content\csgo_addons\$AddonName"
$contentMaterialDir = Join-Path $contentAddonRoot "materials\swift_particle_menu"
$contentParticleDir = Join-Path $contentAddonRoot "particles\swift_particle_menu"
$gameDir = Join-Path $Cs2Root "game\csgo"
$resourceCompiler = Join-Path $Cs2Root "game\bin\win64\resourcecompiler.exe"

if (!(Test-Path $resourceCompiler)) {
    throw "resourcecompiler.exe not found: $resourceCompiler"
}

& (Join-Path $PSScriptRoot "generate_menu_assets.ps1") -OutputDir $sourceMaterialDir -ConfigPath $MenuConfigPath

New-Item -ItemType Directory -Force -Path $contentMaterialDir | Out-Null
New-Item -ItemType Directory -Force -Path $contentParticleDir | Out-Null
Copy-Item -Path (Join-Path $sourceMaterialDir "*") -Destination $contentMaterialDir -Force
Copy-Item -Path (Join-Path $sourceParticleDir "*") -Destination $contentParticleDir -Force

$vtexs = Get-ChildItem -LiteralPath $contentMaterialDir -Filter "*.vtex"
foreach ($vtex in $vtexs) {
    & $resourceCompiler -game $gameDir -i $vtex.FullName -f -nop4 -v
    if ($LASTEXITCODE -ne 0) {
        throw "resourcecompiler failed for $($vtex.FullName)"
    }
}

$vmats = Get-ChildItem -LiteralPath $contentMaterialDir -Filter "*.vmat"
foreach ($vmat in $vmats) {
    & $resourceCompiler -game $gameDir -i $vmat.FullName -f -nop4 -v
    if ($LASTEXITCODE -ne 0) {
        throw "resourcecompiler failed for $($vmat.FullName)"
    }
}

$vpcfs = Get-ChildItem -LiteralPath $contentParticleDir -Filter "*.vpcf"
foreach ($vpcf in $vpcfs) {
    & $resourceCompiler -game $gameDir -i $vpcf.FullName -f -nop4 -v
    if ($LASTEXITCODE -ne 0) {
        throw "resourcecompiler failed for $($vpcf.FullName)"
    }
}

Write-Host "Compiled Source 2 assets for addon '$AddonName'."
Write-Host "Content source: $contentAddonRoot"
Write-Host "Compiled game assets are under: $(Join-Path $Cs2Root "game\csgo_addons\$AddonName")"
