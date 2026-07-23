param()

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

# Studio must regenerate both authoring products before showing its "exact"
# preview. build_menu.ps1 creates menu_config.json; generate_menu_assets.ps1
# then creates the menu layers *and* the Particle Text panel preview.
& (Join-Path $PSScriptRoot "build_menu.ps1") -NoOpen -NoPreview
& (Join-Path $PSScriptRoot "generate_menu_assets.ps1")
