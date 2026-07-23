param(
    [ValidateSet("Full", "MenuPreview", "InformationPreview")]
    [string]$Mode = "Full",
    [string]$MenuDefinitionPath = (Join-Path $PSScriptRoot "..\menu_definition.json"),
    [string]$MenuConfigPath = (Join-Path $PSScriptRoot "..\menu_config.json"),
    [string]$ParticleTextDefinitionPath = (Join-Path $PSScriptRoot "..\particle_text_ui.json"),
    [string]$OutputDir = (Join-Path $PSScriptRoot "..\resources_src\materials\swift_particle_menu"),
    [string]$PreviewDir = (Join-Path $PSScriptRoot "..\build\previews"),
    [string]$ActionStubPath = (Join-Path $PSScriptRoot "..\build\menu-authoring\MenuActions.generated.cs.txt")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

switch ($Mode) {
    "InformationPreview" {
        # The panel preview is independent of glyph sequences and VPCF banks.
        & (Join-Path $PSScriptRoot "generate_particle_text_assets.ps1") `
            -PreviewOnly `
            -DefinitionPath $ParticleTextDefinitionPath `
            -OutputDir $OutputDir `
            -PreviewPath (Join-Path $PreviewDir "particle_text_runtime.png")
    }
    "MenuPreview" {
        & (Join-Path $PSScriptRoot "build_menu.ps1") `
            -DefinitionPath $MenuDefinitionPath `
            -OutputPath $MenuConfigPath `
            -ActionStubPath $ActionStubPath `
            -NoOpen -NoPreview
        & (Join-Path $PSScriptRoot "generate_menu_assets.ps1") `
            -OutputDir $OutputDir `
            -ConfigPath $MenuConfigPath `
            -ParticleTextDefinitionPath $ParticleTextDefinitionPath `
            -PreviewDir $PreviewDir `
            -SkipParticleTextGeneration
    }
    default {
        # Full project generation remains the explicit Generate Project action.
        & (Join-Path $PSScriptRoot "build_menu.ps1") -NoOpen -NoPreview
        & (Join-Path $PSScriptRoot "generate_menu_assets.ps1")
    }
}
