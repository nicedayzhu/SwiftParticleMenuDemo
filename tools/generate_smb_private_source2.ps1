param(
    [string]$SourceDir = (Join-Path $PSScriptRoot "..\smb_asset_source"),
    [string]$MaterialDir = (Join-Path $PSScriptRoot "..\resources_src\materials\swift_particle_menu"),
    [string]$ParticleDir = (Join-Path $PSScriptRoot "..\resources_src\particles\swift_particle_menu"),
    [string]$SoundDir = (
        Join-Path $PSScriptRoot "..\resources_src\sounds\dagou\smb_private"),
    [string]$SoundEventDir = (
        Join-Path $PSScriptRoot "..\resources_src\soundevents"),
    [string]$ManifestPath = (Join-Path $PSScriptRoot "..\smb_asset_manifest.local.json"),
    [string]$CampaignPath = (Join-Path $PSScriptRoot "..\smb_campaign.local.json")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    throw "PowerShell 7+ (pwsh) is required."
}

& (Join-Path $PSScriptRoot "validate_smb_asset_source.ps1") `
    -SourceDir ([System.IO.Path]::GetFullPath($SourceDir))

$python = Get-Command python -ErrorAction Stop
& $python.Source (Join-Path $PSScriptRoot "generate_smb_private_source2.py") `
    --source ([System.IO.Path]::GetFullPath($SourceDir)) `
    --materials ([System.IO.Path]::GetFullPath($MaterialDir)) `
    --particles ([System.IO.Path]::GetFullPath($ParticleDir)) `
    --sounds ([System.IO.Path]::GetFullPath($SoundDir)) `
    --soundevents ([System.IO.Path]::GetFullPath($SoundEventDir)) `
    --manifest ([System.IO.Path]::GetFullPath($ManifestPath)) `
    --campaign ([System.IO.Path]::GetFullPath($CampaignPath))
if ($LASTEXITCODE -ne 0) {
    throw "Private SMB Source 2 generation failed with exit code $LASTEXITCODE."
}

Write-Host "Private SMB Source 2 authoring resources generated."
