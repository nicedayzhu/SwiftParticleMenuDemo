param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_blackjack_demo",
    [string]$VpkEditCli = "F:\cs2dev\SkinTools\VPKEdit-Windows-Standalone-msvc-Release\vpkeditcli.exe",
    [string]$OutputPath = "",
    [switch]$KeepStaging,
    [switch]$NoVerify
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $Cs2Root "game\csgo\overrides\$AddonName.vpk"
}

$compiledRoot = [System.IO.Path]::GetFullPath(
    (Join-Path $Cs2Root "game\csgo_addons\$AddonName"))
$stageParent = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
$stageRoot = Join-Path $stageParent (
    ".vpk_stage_blackjack_" + (Get-Date -Format "yyyyMMdd_HHmmss_ffff"))
$outputPath = [System.IO.Path]::GetFullPath($OutputPath)

foreach ($required in @($compiledRoot, $VpkEditCli)) {
    if (!(Test-Path -LiteralPath $required)) {
        throw "Required path not found: $required"
    }
}

try {
    New-Item -ItemType Directory -Force -Path $stageRoot | Out-Null
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $outputPath) | Out-Null
    & robocopy $compiledRoot $stageRoot /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -gt 7) {
        throw "robocopy failed with exit code $LASTEXITCODE"
    }

    & $VpkEditCli --no-progress --single-file --output $outputPath $stageRoot
    if (!(Test-Path -LiteralPath $outputPath)) {
        throw "VPK output was not created: $outputPath"
    }
    if (!$NoVerify) {
        & $VpkEditCli --verify-checksums all $outputPath
    }
    Write-Host "Blackjack VPK: $outputPath"
}
finally {
    if (!$KeepStaging -and (Test-Path -LiteralPath $stageRoot)) {
        $resolvedStage = [System.IO.Path]::GetFullPath($stageRoot)
        if (!$resolvedStage.StartsWith($stageParent, [System.StringComparison]::OrdinalIgnoreCase) -or
            !(Split-Path -Leaf $resolvedStage).StartsWith(".vpk_stage_blackjack_")) {
            throw "Refusing to remove unexpected staging path: $resolvedStage"
        }
        Remove-Item -LiteralPath $resolvedStage -Recurse -Force
    }
}
