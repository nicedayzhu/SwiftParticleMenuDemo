<#
.SYNOPSIS
    One-command smoke verification for the menu tree API and particle pipeline.

.DESCRIPTION
    Does not deploy to CS2 or modify menu_definition.json. It validates both the
    checked-in menu and the nested-menu example, then builds the plugin.
    Menu and Blackjack asset generation is included by default, but the 3,000+
    Particle Text
    glyph PNGs are deliberately left untouched. Use
    -IncludeParticleTextAssetGeneration only after changing particle_text_ui.json.
    Use -SkipAssetGeneration for a faster code-and-authoring check.
#>
param(
    [switch]$SkipAssetGeneration,
    [switch]$IncludeParticleTextAssetGeneration
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    throw "PowerShell 7+ (pwsh) is required. Run this script with pwsh."
}

$projectRoot = Split-Path -Parent $PSScriptRoot
$buildMenu = Join-Path $PSScriptRoot "build_menu.ps1"
$generateAssets = Join-Path $PSScriptRoot "generate_menu_assets.ps1"
$projectFile = Join-Path $projectRoot "SwiftParticleMenuDemo.csproj"
$exampleDefinition = Join-Path $projectRoot "examples\submenu_menu_definition.json"
$temporaryRoot = Join-Path ([System.IO.Path]::GetTempPath()) "swift-particle-menu-verify-$PID"
$passed = [System.Collections.Generic.List[string]]::new()

function Invoke-VerificationStep {
    param([string]$Name, [scriptblock]$Action)

    Write-Host "`n==> $Name" -ForegroundColor Cyan
    & $Action
    $passed.Add($Name)
    Write-Host "PASS: $Name" -ForegroundColor Green
}

function Assert-Condition {
    param([bool]$Condition, [string]$Message)
    if (!$Condition) { throw "Verification failed: $Message" }
}

try {
    New-Item -ItemType Directory -Path $temporaryRoot -Force | Out-Null
    $defaultConfig = Join-Path $temporaryRoot "default-menu-config.json"
    $defaultStub = Join-Path $temporaryRoot "default-actions.cs.txt"
    $submenuConfig = Join-Path $temporaryRoot "submenu-menu-config.json"
    $submenuStub = Join-Path $temporaryRoot "submenu-actions.cs.txt"

    Invoke-VerificationStep "Generate the checked-in menu definition" {
        & $buildMenu -OutputPath $defaultConfig -ActionStubPath $defaultStub -NoOpen -NoPreview
        Assert-Condition (Test-Path -LiteralPath $defaultConfig) "default menu config was not generated"
        Assert-Condition (Test-Path -LiteralPath $defaultStub) "default action stub was not generated"
    }

    Invoke-VerificationStep "Generate and inspect the nested-menu example" {
        & $buildMenu -DefinitionPath $exampleDefinition -OutputPath $submenuConfig -ActionStubPath $submenuStub -NoOpen -NoPreview
        $config = Get-Content -Raw -LiteralPath $submenuConfig | ConvertFrom-Json -Depth 100
        Assert-Condition ($config.pages.Count -eq 4) "submenu example must expand to exactly four pages"

        $rootItems = @($config.pages[0].items)
        $loadout = $rootItems | Where-Object id -eq "loadout" | Select-Object -First 1
        $preferences = $rootItems | Where-Object id -eq "preferences" | Select-Object -First 1
        Assert-Condition ($null -ne $loadout -and $loadout.targetPage -eq 2) "loadout must navigate to page 2"
        Assert-Condition ($null -ne $preferences -and $preferences.targetPage -eq 4) "preferences must navigate to page 4"
        Assert-Condition ($config.pages[1].previousPage -eq 1) "first submenu must return to its parent page"
        $presets = @($config.pages[1].items) | Where-Object id -eq "loadout.presets" | Select-Object -First 1
        Assert-Condition ($null -ne $presets -and $presets.targetPage -eq 3) "second-level submenu must navigate to page 3"
        Assert-Condition ($config.pages[2].previousPage -eq 2) "second-level submenu must return to its direct parent page"
        Assert-Condition ($config.pages[3].previousPage -eq 1) "sibling submenu must return to its parent page"

        $stub = Get-Content -Raw -LiteralPath $submenuStub
        Assert-Condition ($stub.Contains('RegisterMenuAction("loadout.rifle"')) "leaf callback is missing from generated stub"
        Assert-Condition (!$stub.Contains('RegisterMenuAction("loadout"')) "submenu must not generate a callback"
        Assert-Condition (!$stub.Contains('RegisterMenuAction("loadout.presets"')) "nested submenu must not generate a callback"
        Assert-Condition (!$stub.Contains('RegisterMenuAction("preferences"')) "submenu must not generate a callback"
    }

    if (!$SkipAssetGeneration) {
        Invoke-VerificationStep "Update generated menu configuration for the current definition" {
            & $buildMenu -NoOpen -NoPreview
            $generatedConfig = Join-Path $projectRoot "menu_config.json"
            $config = Get-Content -Raw -LiteralPath $generatedConfig | ConvertFrom-Json -Depth 100
            # The default menu is editable through Studio, so its page count is
            # intentionally data-driven. Compare the checked-in generated
            # configuration to the isolated generation above rather than
            # keeping a stale, hard-coded number of pages here.
            $expectedConfig = Get-Content -Raw -LiteralPath $defaultConfig | ConvertFrom-Json -Depth 100
            Assert-Condition ($config.pages.Count -eq $expectedConfig.pages.Count) (
                "current definition page count ($($config.pages.Count)) does not match " +
                "the isolated generator result ($($expectedConfig.pages.Count))")
        }

        Invoke-VerificationStep "Regenerate menu and Blackjack resource sources" {
            $assetArguments = @{}
            if (!$IncludeParticleTextAssetGeneration) {
                $assetArguments.SkipParticleTextGeneration = $true
            }
            & $generateAssets @assetArguments
            $rootParticle = Join-Path $projectRoot "resources_src\particles\swift_particle_menu\menu_hud_root.vpcf"
            Assert-Condition (Test-Path -LiteralPath $rootParticle) "menu root VPCF was not generated"

            $materialRoot = Join-Path $projectRoot "resources_src\materials\swift_particle_menu"
            $particleRoot = Join-Path $projectRoot "resources_src\particles\swift_particle_menu"
            $soundRoot = Join-Path $projectRoot "resources_src\sounds\dagou\blackjack"
            $blackjackMaterials = @(
                Get-ChildItem -LiteralPath $materialRoot -File -Filter "blackjack_*.vtex")
            $blackjackParticles = @(
                Get-ChildItem -LiteralPath $particleRoot -File -Filter "blackjack_*.vpcf")
            $blackjackSounds = @(
                Get-ChildItem -LiteralPath $soundRoot -File -Filter "blackjack_*.mp3")
            Assert-Condition ($blackjackMaterials.Count -eq 7) (
                "Blackjack must generate exactly 7 VTEX sources; found $($blackjackMaterials.Count)")
            Assert-Condition ($blackjackParticles.Count -eq 29) (
                "Blackjack must generate exactly 29 VPCF sources; found $($blackjackParticles.Count)")
            Assert-Condition ($blackjackSounds.Count -eq 9) (
                "Blackjack must include exactly 9 MP3 sources; found $($blackjackSounds.Count)")

            foreach ($previewName in @(
                    "blackjack_demo.png",
                    "blackjack_result_demo.png",
                    "blackjack_loss_demo.png")) {
                $previewPath = Join-Path $projectRoot "build\previews\$previewName"
                Assert-Condition (Test-Path -LiteralPath $previewPath) (
                    "Blackjack preview was not generated: $previewName")
            }
        }
    }

    Invoke-VerificationStep "Build the SwiftlyS2 plugin" {
        dotnet build $projectFile --nologo --no-restore
        Assert-Condition ($LASTEXITCODE -eq 0) "dotnet build failed with exit code $LASTEXITCODE"
        $assembly = Join-Path $projectRoot "build\net10.0\SwiftParticleMenuDemo.dll"
        Assert-Condition (Test-Path -LiteralPath $assembly) "plugin assembly was not produced"
    }

    Write-Host "`nVerification passed ($($passed.Count) steps):" -ForegroundColor Green
    $passed | ForEach-Object { Write-Host "  [OK] $_" -ForegroundColor Green }
    Write-Host "`nNext: deploy/reload the plugin, test !bj -> Hit -> Stand -> New Round -> Close, then smoke-test !pmenu and !ptext in-game." -ForegroundColor Yellow
}
catch {
    Write-Host "`nVerification FAILED: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
finally {
    if (Test-Path -LiteralPath $temporaryRoot) {
        Remove-Item -LiteralPath $temporaryRoot -Recurse -Force
    }
}
