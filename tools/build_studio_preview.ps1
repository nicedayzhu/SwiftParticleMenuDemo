param(
    [ValidateSet("Full", "MenuOnly", "InformationOnly", "DefinitionsOnly", "MenuPreview", "InformationPreview")]
    [string]$Mode = "Full",
    [string]$MenuDefinitionPath = (Join-Path $PSScriptRoot "..\config\authoring\menu_definition.json"),
    [string]$MenuConfigPath = (Join-Path $PSScriptRoot "..\config\runtime\menu_config.json"),
    [string]$ParticleTextDefinitionPath = (Join-Path $PSScriptRoot "..\config\authoring\particle_text_ui.json"),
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
    "MenuOnly" {
        # A formal Studio export whose menu changed but whose Particle Text
        # definition did not. Keep the existing 3,000+ glyph bank intact.
        & (Join-Path $PSScriptRoot "build_menu.ps1") -NoOpen -NoPreview
        & (Join-Path $PSScriptRoot "generate_menu_assets.ps1") `
            -SkipParticleTextGeneration
    }
    "InformationOnly" {
        # Menu source assets do not depend on the Information Panel.
        & (Join-Path $PSScriptRoot "generate_particle_text_assets.ps1")
    }
    "DefinitionsOnly" {
        # The server already wrote the JSON definitions and binding stubs.
        Write-Host "Definitions are unchanged; skipped resource generation."
    }
    default {
        # Full project generation remains the explicit Generate Project action.
        & (Join-Path $PSScriptRoot "build_menu.ps1") -NoOpen -NoPreview
        & (Join-Path $PSScriptRoot "generate_menu_assets.ps1")
    }
}
