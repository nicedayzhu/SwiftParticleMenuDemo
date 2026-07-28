param(
    [string]$RomPath = (Join-Path $PSScriptRoot "..\smb_asset_source\rom\smb.nes"),
    [string]$ReferencePath = (Join-Path $PSScriptRoot "..\.external\super-mario-bros-in-godot"),
    [string]$OutputPath = (Join-Path $PSScriptRoot "..\smb_asset_source"),
    [string]$CampaignPath = (Join-Path $PSScriptRoot "..\smb_campaign.local.json"),
    [string]$SoundZipPath = (
        Join-Path $PSScriptRoot (
            "..\..\res_sound\NES - Super Mario Bros. - Miscellaneous - Sound Effects.zip"))
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    throw "PowerShell 7+ (pwsh) is required."
}

$python = Get-Command python -ErrorAction Stop
$extractor = Join-Path $PSScriptRoot "extract_smb_private_assets.py"
& $python.Source $extractor `
    --rom ([System.IO.Path]::GetFullPath($RomPath)) `
    --reference ([System.IO.Path]::GetFullPath($ReferencePath)) `
    --output ([System.IO.Path]::GetFullPath($OutputPath)) `
    --campaign ([System.IO.Path]::GetFullPath($CampaignPath))
if ($LASTEXITCODE -ne 0) {
    throw "Private SMB extraction failed with exit code $LASTEXITCODE."
}

if (Test-Path -LiteralPath $SoundZipPath -PathType Leaf) {
    & (Join-Path $PSScriptRoot "import_smb_private_sounds.ps1") `
        -ZipPath ([System.IO.Path]::GetFullPath($SoundZipPath)) `
        -SourceDir ([System.IO.Path]::GetFullPath($OutputPath))
}
else {
    Write-Warning "Optional private SMB sound ZIP was not found: $SoundZipPath"
}

& (Join-Path $PSScriptRoot "validate_smb_asset_source.ps1") `
    -SourceDir ([System.IO.Path]::GetFullPath($OutputPath))
if ($LASTEXITCODE -ne 0) {
    throw "Extracted SMB pack validation failed with exit code $LASTEXITCODE."
}

Write-Host "Private SMB extraction and validation completed."
