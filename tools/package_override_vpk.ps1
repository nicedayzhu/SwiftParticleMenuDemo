param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_menu_demo",
    [string]$VpkEditCli = "F:\cs2dev\SkinTools\VPKEdit-Windows-Standalone-msvc-Release\vpkeditcli.exe",
    [string]$OutputPath = "",
    [switch]$KeepStaging,
    [switch]$NoVerify,
    [switch]$IncludePrivateSmb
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

try {
    New-Item -ItemType Directory -Force -Path $stageRoot | Out-Null
    New-Item -ItemType Directory -Force -Path $overridesDir | Out-Null

    Write-Host "Preparing VPK staging directory..."
    Write-Host "Source: $compiledAddonRoot"
    Write-Host "Output: $outputFullPath"

    robocopy $compiledAddonRoot $stageRoot /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Host
    if ($LASTEXITCODE -gt 7) {
        throw "robocopy failed with exit code $LASTEXITCODE"
    }

    if (!$IncludePrivateSmb) {
        $privateResourceFiles = @(
            Get-ChildItem -LiteralPath $stageRoot -Recurse -File |
                Where-Object {
                    (
                        $_.FullName -like "*\materials\swift_particle_menu\smb_private_*"
                    ) -or (
                        $_.FullName -like "*\particles\swift_particle_menu\smb_*"
                    ) -or (
                        $_.FullName -like "*\sounds\dagou\smb_private\*"
                    ) -or (
                        $_.FullName -like (
                            "*\soundevents\swift_particle_menu\smb_private_*")
                    ) -or (
                        $_.FullName -like (
                            "*\soundevents\soundevents_addon.vsndevts_c")
                    ) -or (
                        $_.FullName -like (
                            "*\soundevents\" +
                            "soundevents_swift_particle_menu_smb.vsndevts_c")
                    ) -or (
                        # Exclude obsolete pre-SMB names if an old compiled
                        # addon has not been cleaned yet.
                        $_.FullName -like "*\materials\swift_particle_menu\platformer_private_*"
                    ) -or (
                        $_.FullName -like "*\particles\swift_particle_menu\platformer_*"
                    )
                })
        foreach ($privateResourceFile in $privateResourceFiles) {
            Remove-Item -LiteralPath $privateResourceFile.FullName -Force
        }
        Write-Host (
            "Private SMB resources excluded from distributable VPK: " +
            "$($privateResourceFiles.Count) file(s).")
    }
    else {
        Write-Warning (
            "Including private user-supplied SMB resources. " +
            "This VPK is for the user's local development environment only.")
    }

    Write-Host "Packing local override VPK..."
    & $VpkEditCli --no-progress --single-file --output $outputFullPath $stageRoot

    if (!(Test-Path -LiteralPath $outputFullPath)) {
        throw "VPKEdit finished, but output was not created: $outputFullPath"
    }

    if (!$NoVerify) {
        & $VpkEditCli --verify-checksums all $outputFullPath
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
