param(
    [ValidateSet("Full", "MenuPreview", "InformationPreview")]
    [string]$Mode = "Full"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

switch ($Mode) {
    "InformationPreview" {
        # The panel preview is independent of glyph sequences and VPCF banks.
        & (Join-Path $PSScriptRoot "generate_particle_text_assets.ps1") -PreviewOnly
    }
    "MenuPreview" {
        & (Join-Path $PSScriptRoot "build_menu.ps1") -NoOpen -NoPreview
        & (Join-Path $PSScriptRoot "generate_menu_assets.ps1") -SkipParticleTextGeneration
    }
    default {
        # Full project generation remains the explicit Generate Project action.
        & (Join-Path $PSScriptRoot "build_menu.ps1") -NoOpen -NoPreview
        & (Join-Path $PSScriptRoot "generate_menu_assets.ps1")
    }
}
