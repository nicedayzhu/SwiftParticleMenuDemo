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

Add-Type -AssemblyName System.Drawing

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
            Assert-Condition ($blackjackParticles.Count -eq 31) (
                "Blackjack must generate exactly 31 VPCF sources; found $($blackjackParticles.Count)")
            Assert-Condition ($blackjackSounds.Count -eq 9) (
                "Blackjack must include exactly 9 MP3 sources; found $($blackjackSounds.Count)")

            $dealCardRoot = Join-Path $particleRoot "blackjack_deal_card_root.vpcf"
            $dealCardRootContent = Get-Content -Raw -LiteralPath $dealCardRoot
            Assert-Condition (
                $dealCardRootContent -match 'm_flDepthSortBias\s*=\s*2\.000000') (
                "Blackjack deal-card root must render in front of hand and outcome roots")
            Assert-Condition (
                $dealCardRootContent.Contains('blackjack_deal_card.vpcf')) (
                "Blackjack deal-card root is missing its single-card child")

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

    Invoke-VerificationStep "Run deterministic Blackjack core smoke tests" {
        $blackjackTestProject = Join-Path $projectRoot (
            "tests\BlackjackCoreSmoke\BlackjackCoreSmoke.csproj")
        dotnet run --project $blackjackTestProject --nologo
        Assert-Condition ($LASTEXITCODE -eq 0) "Blackjack core smoke tests failed"
        $testExecutables = @(
            Get-ChildItem -LiteralPath (
                Join-Path $projectRoot "tests\BlackjackCoreSmoke") `
                -Recurse -File -Filter "*.exe" -ErrorAction SilentlyContinue)
        Assert-Condition ($testExecutables.Count -eq 0) (
            "Blackjack smoke tests must not emit a Windows EXE apphost")
    }

    Invoke-VerificationStep "Run deterministic smb core smoke tests" {
        $smbTestProject = Join-Path $projectRoot "tests\SmbCoreSmoke\SmbCoreSmoke.csproj"
        dotnet run --project $smbTestProject --nologo
        Assert-Condition ($LASTEXITCODE -eq 0) "smb core smoke tests failed"
        $testExecutables = @(
            Get-ChildItem -LiteralPath (
                Join-Path $projectRoot "tests\SmbCoreSmoke") `
                -Recurse -File -Filter "*.exe" -ErrorAction SilentlyContinue)
        Assert-Condition ($testExecutables.Count -eq 0) (
            "SMB smoke tests must not emit a Windows EXE apphost")
    }

    $localSmbManifest = Join-Path $projectRoot "smb_asset_manifest.local.json"
    if (Test-Path -LiteralPath $localSmbManifest -PathType Leaf) {
        Invoke-VerificationStep "Validate private local SMB integration" {
            & (Join-Path $projectRoot "tools\validate_smb_asset_source.ps1")
            Assert-Condition ($LASTEXITCODE -eq 0) "private SMB source validation failed"

            $assetManifest = Get-Content -Raw -LiteralPath $localSmbManifest |
                ConvertFrom-Json -Depth 100
            Assert-Condition ($assetManifest.installed -eq $true) (
                "private SMB manifest must set installed=true")
            $backgroundSequenceNames = @(
                $assetManifest.backgroundSequences.PSObject.Properties.Name)
            Assert-Condition (
                $backgroundSequenceNames.Count -eq 4 -and
                $backgroundSequenceNames -ccontains "Overworld" -and
                $backgroundSequenceNames -ccontains "Underground" -and
                $backgroundSequenceNames -ccontains "Water" -and
                $backgroundSequenceNames -ccontains "Castle") (
                "private SMB manifest must use canonical runtime background theme names")
            Assert-Condition (
                $assetManifest.renderContract.viewportTiles[0] -eq 16 -and
                $assetManifest.renderContract.viewportTiles[1] -eq 15 -and
                $assetManifest.renderContract.tileGroupsPerRow -eq 2 -and
                $assetManifest.renderContract.particleTileRows -eq 13 -and
                $assetManifest.renderContract.tilesPerRow -eq 17 -and
                $assetManifest.renderContract.scrollBufferColumns -eq 1 -and
                $assetManifest.renderContract.actorSlots -eq 48 -and
                $assetManifest.renderContract.actorGroups -eq 12 -and
                $assetManifest.renderContract.hudGroups -eq 1 -and
                $assetManifest.renderContract.worldHudGroups -eq 1 -and
                $assetManifest.renderContract.settlementGroups -eq 1 -and
                $assetManifest.renderContract.canvasPixels[0] -eq 256 -and
                $assetManifest.renderContract.canvasPixels[1] -eq 256 -and
                $assetManifest.renderContract.gamePixels[0] -eq 256 -and
                $assetManifest.renderContract.gamePixels[1] -eq 240 -and
                $assetManifest.renderContract.pixelScale -eq 4 -and
                $assetManifest.renderContract.backgroundFramePixels[0] -eq 1024 -and
                $assetManifest.renderContract.backgroundFramePixels[1] -eq 1024 -and
                $assetManifest.renderContract.tileFramePixels[0] -eq 32 -and
                $assetManifest.renderContract.tileFramePixels[1] -eq 32 -and
                $assetManifest.renderContract.actorFramePixels[0] -eq 128 -and
                $assetManifest.renderContract.actorFramePixels[1] -eq 128 -and
                $assetManifest.renderContract.hudDigitFramePixels[0] -eq 32 -and
                $assetManifest.renderContract.hudDigitFramePixels[1] -eq 32 -and
                $assetManifest.renderContract.settlementFramePixels[0] -eq 1024 -and
                $assetManifest.renderContract.settlementFramePixels[1] -eq 1024 -and
                $assetManifest.renderContract.settlementDigitFramePixels[0] -eq 32 -and
                $assetManifest.renderContract.settlementDigitFramePixels[1] -eq 32) (
                "private SMB manifest must use a 16x15 viewport plus one scroll-buffer column")
            Assert-Condition (
                @($assetManifest.tileFrameSequences.PSObject.Properties).Count -ge 132) (
                "private SMB manifest is missing exact metatile sequences")
            $spriteBoundsProperties = @(
                $assetManifest.spriteVisibleBounds.PSObject.Properties)
            Assert-Condition ($spriteBoundsProperties.Count -eq 147) (
                "private SMB manifest must contain 147 actor visible bounds")
            foreach ($spriteBoundsProperty in $spriteBoundsProperties) {
                $bounds = $spriteBoundsProperty.Value
                Assert-Condition (
                    $bounds.left -ge 0 -and
                    $bounds.top -ge 0 -and
                    $bounds.right -gt $bounds.left -and
                    $bounds.bottom -gt $bounds.top -and
                    $bounds.right -le 32 -and
                    $bounds.bottom -le 32) (
                    "private SMB actor '$($spriteBoundsProperty.Name)' " +
                    "has invalid visible bounds")
            }
            $tileEdgeClipProperties = @(
                $assetManifest.tileEdgeClips.PSObject.Properties)
            Assert-Condition ($tileEdgeClipProperties.Count -gt 0) (
                "private SMB manifest must contain at least one tile set")
            foreach ($tileSetProperty in $tileEdgeClipProperties) {
                $tileEdgeClip = $tileSetProperty.Value
                $baseTileSequenceCount =
                    [int]$tileEdgeClip.baseSequenceCount
                $edgeSequenceMapLength =
                    $baseTileSequenceCount * 16
                Assert-Condition (
                    $baseTileSequenceCount -gt 0 -and
                    $tileEdgeClip.baseSequences.Count -eq
                        $baseTileSequenceCount -and
                    $tileEdgeClip.maxSubTileOffset -eq 15 -and
                    $tileEdgeClip.transparentSequence -ge 0 -and
                    $tileEdgeClip.transparentSequence -lt
                        $tileEdgeClip.atlasSequenceCount -and
                    $tileEdgeClip.atlasSequenceCount -gt 0 -and
                    $tileEdgeClip.atlasSequenceCount -le 920 -and
                    $tileEdgeClip.leftSequences.Count -eq $edgeSequenceMapLength -and
                    $tileEdgeClip.rightSequences.Count -eq $edgeSequenceMapLength) (
                    "private SMB tile set '$($tileSetProperty.Name)' exceeds the edge-clip contract")
                foreach ($sequence in @(
                        $tileEdgeClip.baseSequences) + @(
                        $tileEdgeClip.leftSequences) + @(
                        $tileEdgeClip.rightSequences)) {
                    Assert-Condition (
                        $sequence -ge 0 -and
                        $sequence -lt $tileEdgeClip.atlasSequenceCount) (
                        "private SMB edge sequence map references an invalid atlas sequence")
                }
            }
            $eventSoundProperties = @(
                $assetManifest.eventSounds.PSObject.Properties)
            Assert-Condition ($eventSoundProperties.Count -eq 20) (
                "private SMB manifest must map exactly 20 event sounds")
            foreach ($eventSound in $eventSoundProperties) {
                Assert-Condition (
                    ([string]$eventSound.Value).StartsWith(
                        "sounds/dagou/smb_private/",
                        [System.StringComparison]::OrdinalIgnoreCase) -and
                    ([string]$eventSound.Value).EndsWith(
                        ".vsnd",
                        [System.StringComparison]::OrdinalIgnoreCase)) (
                    "private SMB event sound has an unsafe runtime path: " +
                    "$($eventSound.Name)")
            }
            $musicProperties = @(
                $assetManifest.musicTracks.PSObject.Properties)
            Assert-Condition ($musicProperties.Count -eq 16) (
                "private SMB manifest must contain exactly 16 music tracks")
            foreach ($music in $musicProperties) {
                Assert-Condition (
                    ([string]$music.Value.path).StartsWith(
                        "sounds/dagou/smb_private/",
                        [System.StringComparison]::OrdinalIgnoreCase) -and
                    ([string]$music.Value.path).EndsWith(
                        ".vsnd",
                        [System.StringComparison]::OrdinalIgnoreCase) -and
                    ([string]$music.Value.event) -eq (
                        "SwiftParticleMenu.SMB.Music." + $music.Name) -and
                    [double]$music.Value.durationSeconds -gt 0) (
                    "private SMB music track is invalid: $($music.Name)")
            }
            $musicSoundEventPath = Join-Path $projectRoot (
                "resources_src\soundevents\" +
                "soundevents_swift_particle_menu_smb.vsndevts")
            Assert-Condition (
                Test-Path -LiteralPath $musicSoundEventPath -PathType Leaf) (
                "private SMB sound-event resource was not generated")
            Assert-Condition (
                (Split-Path -Leaf $musicSoundEventPath) -eq
                    "soundevents_swift_particle_menu_smb.vsndevts") (
                "private SMB music must use its collision-safe resource name")
            $musicSoundEventText = Get-Content -Raw -LiteralPath (
                $musicSoundEventPath)
            $declaredMusicEvents = @(
                [regex]::Matches(
                    $musicSoundEventText,
                    "(?m)^\s*SwiftParticleMenu\.SMB\.Music\." +
                    "[A-Za-z][A-Za-z0-9]*\s*="))
            Assert-Condition ($declaredMusicEvents.Count -eq 16) (
                "private SMB music sound-event resource must define 16 events")
            $declaredMusicTypes = @(
                [regex]::Matches(
                    $musicSoundEventText,
                    '(?m)^\s*type\s*=\s*"csgo_mega"\s*$'))
            $declaredMusicTracks = @(
                [regex]::Matches(
                    $musicSoundEventText,
                    '(?m)^\s*vsnd_files_track_01\s*=\s*' +
                    '"sounds/dagou/smb_private/[^"]+\.vsnd"\s*$'))
            Assert-Condition (
                $declaredMusicTypes.Count -eq 1 -and
                $declaredMusicTracks.Count -eq 16 -and
                $musicSoundEventText.Contains(
                    "SwiftParticleMenu.SMB.Base",
                    [System.StringComparison]::Ordinal) -and
                @(
                    [regex]::Matches(
                        $musicSoundEventText,
                        '(?m)^\s*base\s*=\s*' +
                        '"SwiftParticleMenu\.SMB\.Base"\s*$')
                ).Count -eq 16 -and
                !$musicSoundEventText.Contains(
                    "core_start_simple_oneshot",
                    [System.StringComparison]::Ordinal) -and
                !$musicSoundEventText.Contains(
                    "vsnd_files =",
                    [System.StringComparison]::Ordinal)) (
                "private SMB music must use CS2's csgo_mega/" +
                "vsnd_files_track_01 contract")
            Assert-Condition (
                $musicSoundEventText.Contains(
                    'mixgroup = "UI"',
                    [System.StringComparison]::Ordinal) -and
                $musicSoundEventText.Contains(
                    "use_distance_unfiltered_stereo_mapping_curve = true",
                    [System.StringComparison]::Ordinal)) (
                "private SMB music must retain the recipient-local UI stereo stack")
            foreach ($music in $musicProperties) {
                Assert-Condition (
                    $musicSoundEventText.Contains(
                        ([string]$music.Value.event),
                        [System.StringComparison]::Ordinal) -and
                    $musicSoundEventText.Contains(
                        ([string]$music.Value.path),
                        [System.StringComparison]::Ordinal)) (
                    "private SMB sound-event mapping is missing: $($music.Name)")
            }

            $localCampaign = Join-Path $projectRoot "smb_campaign.local.json"
            Assert-Condition (Test-Path -LiteralPath $localCampaign -PathType Leaf) (
                "private WORLD 1-1 campaign was not generated")
            $campaign = Get-Content -Raw -LiteralPath $localCampaign |
                ConvertFrom-Json -Depth 100
            Assert-Condition ($campaign.levels.Count -eq 32) (
                "private campaign must contain all 32 main courses")
            Assert-Condition ($campaign.areas.Count -eq 13) (
                "private campaign must contain all 13 auxiliary areas")
            for ($world = 1; $world -le 8; $world++) {
                for ($stage = 1; $stage -le 4; $stage++) {
                    $index = (($world - 1) * 4) + $stage - 1
                    Assert-Condition (
                        $campaign.levels[$index].id -eq "$world-$stage") (
                        "private campaign order changed at WORLD $world-$stage")
                }
            }
            Assert-Condition (
                @($assetManifest.levelTileSets.PSObject.Properties).Count -eq 45) (
                "private manifest must map all 32 courses and 13 auxiliary areas")
            $world11 = $campaign.levels[0]
            Assert-Condition ($world11.id -eq "1-1") (
                "private campaign must begin with WORLD 1-1")
            Assert-Condition ($world11.metatileRows.Count -eq 15) (
                "private WORLD 1-1 must contain 15 render rows")
            Assert-Condition ($world11.metatileRows[0].Count -eq 223) (
                "private WORLD 1-1 must contain 223 columns")
            Assert-Condition ($world11.goalX -eq 198) (
                "private WORLD 1-1 flag must remain at column 198")
            Assert-Condition ($world11.timeLimitSeconds -eq 400) (
                "private WORLD 1-1 timer must remain 400 seconds")
            Assert-Condition ($world11.enemies.Count -eq 17) (
                "private WORLD 1-1 must contain 17 expanded enemy instances")
            Assert-Condition ($world11.enemies[0].xPixels -eq 352) (
                "private WORLD 1-1 first Goomba must include the initial NES screen offset")
            $world23 = $campaign.levels[6]
            Assert-Condition (
                $world23.metatileRows[10][15] -eq 99) (
                "private WORLD 2-3 bridge metatile was not restored")
            $world84 = $campaign.levels[31]
            Assert-Condition (
                @($world84.enemies | Where-Object type -eq "princess").Count -eq 1 -and
                @($world84.enemies | Where-Object type -eq "toad").Count -eq 0) (
                "private WORLD 8-4 must end with Princess Peach")
            $fullLevelPreview = Join-Path $projectRoot (
                "smb_asset_source\generated\previews\1-1-full.png")
            Assert-Condition (
                Test-Path -LiteralPath $fullLevelPreview -PathType Leaf) (
                "private WORLD 1-1 full-map preview was not generated")
            $fullLevelPreviewBytes = [System.IO.File]::ReadAllBytes(
                $fullLevelPreview)
            Assert-Condition ($fullLevelPreviewBytes.Length -ge 24) (
                "private WORLD 1-1 full-map preview is not a valid PNG")
            $fullLevelPreviewWidth =
                ([int]$fullLevelPreviewBytes[16] -shl 24) -bor
                ([int]$fullLevelPreviewBytes[17] -shl 16) -bor
                ([int]$fullLevelPreviewBytes[18] -shl 8) -bor
                [int]$fullLevelPreviewBytes[19]
            $fullLevelPreviewHeight =
                ([int]$fullLevelPreviewBytes[20] -shl 24) -bor
                ([int]$fullLevelPreviewBytes[21] -shl 16) -bor
                ([int]$fullLevelPreviewBytes[22] -shl 8) -bor
                [int]$fullLevelPreviewBytes[23]
            Assert-Condition (
                $fullLevelPreviewWidth -eq 3568 -and
                $fullLevelPreviewHeight -eq 240) (
                "private WORLD 1-1 full-map preview must be 3568x240")

            $particleDirectory = Join-Path $projectRoot (
                "resources_src\particles\swift_particle_menu")
            $tileGroupRoots = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_*_tile_r*_g*_root.vpcf")
            $actorGroupRoots = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_actor_group_*_root.vpcf")
            $actorLeaves = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_actor_??.vpcf")
            $hudRoots = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_hud_dynamic_root.vpcf")
            $hudLeaves = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_hud_digit_*.vpcf")
            $worldHudRoots = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_world_hud_dynamic_root.vpcf")
            $worldHudLeaves = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_world_hud_digit_*.vpcf")
            $settlementRoots = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_settlement_root.vpcf")
            $settlementLeaves = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_settlement_digit_*.vpcf")
            $tileLeaves = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_*_tile_r*_c*.vpcf")
            $tileSetCount = $tileEdgeClipProperties.Count
            Assert-Condition (
                $tileGroupRoots.Count -eq (26 * $tileSetCount) -and
                $tileLeaves.Count -eq (221 * $tileSetCount) -and
                $actorGroupRoots.Count -eq 12 -and
                $actorLeaves.Count -eq 48 -and
                $hudRoots.Count -eq 1 -and
                $hudLeaves.Count -eq 11 -and
                $worldHudRoots.Count -eq 1 -and
                $worldHudLeaves.Count -eq 2 -and
                $settlementRoots.Count -eq 1 -and
                $settlementLeaves.Count -eq 11) (
                "private SMB particle topology does not match its tile-set/actor/HUD contract")
            $depthSortContracts = @(
                @{
                    Name = "background"
                    Files = @(
                        Get-Item -LiteralPath (
                            Join-Path $particleDirectory "smb_background_root.vpcf"))
                    Expected = "10.000000"
                },
                @{
                    Name = "tile"
                    Files = $tileGroupRoots
                    Expected = "6.000000"
                },
                @{
                    Name = "actor"
                    Files = $actorGroupRoots
                    Expected = "3.000000"
                },
                @{
                    Name = "HUD"
                    Files = @($hudRoots) + @($worldHudRoots)
                    Expected = "0.000000"
                },
                @{
                    Name = "settlement"
                    Files = $settlementRoots
                    Expected = "-2.000000"
                }
            )
            foreach ($contract in $depthSortContracts) {
                foreach ($particleFile in $contract.Files) {
                    $particleText = Get-Content -Raw -LiteralPath (
                        $particleFile.FullName)
                    Assert-Condition (
                        $particleText -match (
                            'm_flDepthSortBias\s*=\s*' +
                            [regex]::Escape($contract.Expected))) (
                        "private SMB $($contract.Name) root has the wrong " +
                        "cross-entity depth sort bias: $($particleFile.Name)")
                }
            }
            $smbTextureDefinitions = @(
                Get-ChildItem -LiteralPath (
                    Join-Path $projectRoot (
                        "resources_src\materials\swift_particle_menu")) `
                    -File -Filter "smb_private_tiles_*.vtex")
            Assert-Condition (
                $smbTextureDefinitions.Count -eq $tileSetCount) (
                "private SMB tile-set VTEX count does not match the manifest")
            foreach ($textureDefinition in $smbTextureDefinitions) {
                $smbTextureDefinition = Get-Content -Raw -LiteralPath (
                    $textureDefinition.FullName)
                Assert-Condition (
                    $smbTextureDefinition -match
                        'm_outputFormat" "string" "RGBA8888"') (
                    "private SMB textures must use uncompressed RGBA8888 pixel data")
            }
            $tileAtlasFrames = @(
                Get-ChildItem -LiteralPath (
                    Join-Path $projectRoot (
                        "resources_src\materials\swift_particle_menu")) `
                    -File -Filter "smb_private_tiles_*.png")
            $expectedTileAtlasFrames = 0
            foreach ($tileSetProperty in $tileEdgeClipProperties) {
                $expectedTileAtlasFrames +=
                    [int]$tileSetProperty.Value.atlasSequenceCount
            }
            Assert-Condition (
                $tileAtlasFrames.Count -eq $expectedTileAtlasFrames) (
                "private SMB tile atlas frame count does not match its edge-clipping contract")
            $firstTileAtlasBitmap = [System.Drawing.Bitmap]::new(
                $tileAtlasFrames[0].FullName)
            $backgroundBitmap = [System.Drawing.Bitmap]::new(
                (Join-Path $projectRoot (
                    "resources_src\materials\swift_particle_menu\" +
                    "smb_private_background_000.png")))
            $actorBitmap = [System.Drawing.Bitmap]::new(
                (Join-Path $projectRoot (
                    "resources_src\materials\swift_particle_menu\" +
                    "smb_private_actors_000.png")))
            $hudDigitBitmap = [System.Drawing.Bitmap]::new(
                (Join-Path $projectRoot (
                    "resources_src\materials\swift_particle_menu\" +
                    "smb_private_hud_digits_000.png")))
            $settlementBitmap = [System.Drawing.Bitmap]::new(
                (Join-Path $projectRoot (
                    "resources_src\materials\swift_particle_menu\" +
                    "smb_private_settlement_001.png")))
            $settlementDigitBitmap = [System.Drawing.Bitmap]::new(
                (Join-Path $projectRoot (
                    "resources_src\materials\swift_particle_menu\" +
                    "smb_private_settlement_digits_000.png")))
            try {
                Assert-Condition (
                    $firstTileAtlasBitmap.Width -eq 32 -and
                    $firstTileAtlasBitmap.Height -eq 32 -and
                    $backgroundBitmap.Width -eq 1024 -and
                    $backgroundBitmap.Height -eq 1024 -and
                    $actorBitmap.Width -eq 128 -and
                    $actorBitmap.Height -eq 128 -and
                    $hudDigitBitmap.Width -eq 32 -and
                    $hudDigitBitmap.Height -eq 32 -and
                    $settlementBitmap.Width -eq 1024 -and
                    $settlementBitmap.Height -eq 1024 -and
                    $settlementDigitBitmap.Width -eq 32 -and
                    $settlementDigitBitmap.Height -eq 32) (
                    "private SMB pixel carriers must match the 2x tile / 4x screen sampling contract")
            }
            finally {
                $firstTileAtlasBitmap.Dispose()
                $backgroundBitmap.Dispose()
                $actorBitmap.Dispose()
                $hudDigitBitmap.Dispose()
                $settlementBitmap.Dispose()
                $settlementDigitBitmap.Dispose()
            }

            $world11TileSet = [string](
                $assetManifest.levelTileSets.PSObject.Properties["1-1"].Value)
            $tileEdgeClip = (
                $assetManifest.tileEdgeClips.PSObject.Properties[
                    $world11TileSet].Value)
            $groundSequence = [int]$assetManifest.tileSequences.Ground
            $leftClipSequence = [int]$tileEdgeClip.leftSequences[
                $groundSequence * 16 + 15]
            $rightClipSequence = [int]$tileEdgeClip.rightSequences[
                $groundSequence * 16 + 1]
            $leftClipPath = Join-Path $projectRoot (
                "resources_src\materials\swift_particle_menu\" +
                "smb_private_tiles_r2_$world11TileSet" +
                "_$($leftClipSequence.ToString('D3')).png")
            $rightClipPath = Join-Path $projectRoot (
                "resources_src\materials\swift_particle_menu\" +
                "smb_private_tiles_r2_$world11TileSet" +
                "_$($rightClipSequence.ToString('D3')).png")
            $leftClipBitmap = [System.Drawing.Bitmap]::new($leftClipPath)
            $rightClipBitmap = [System.Drawing.Bitmap]::new($rightClipPath)
            try {
                Assert-Condition (
                    $leftClipBitmap.GetPixel(29, 16).A -eq 0 -and
                    $leftClipBitmap.GetPixel(30, 16).A -gt 0) (
                    "left edge frame must discard the first 15 tile pixels")
                Assert-Condition (
                    $rightClipBitmap.GetPixel(1, 16).A -gt 0 -and
                    $rightClipBitmap.GetPixel(2, 16).A -eq 0) (
                    "right edge frame must retain only its first tile pixel")
            }
            finally {
                $leftClipBitmap.Dispose()
                $rightClipBitmap.Dispose()
            }
            $smbRendererSource = Get-Content -Raw -LiteralPath (
                Join-Path $projectRoot "src\SmbDemo.cs")
            Assert-Condition (
                $smbRendererSource -notmatch
                    'ServerControlPointAssignments\[(?:[4-9]|[1-9][0-9])\]') (
                "SMB renderer writes beyond SwiftlyS2's four networked control-point slots")
            $allSmbParticles = @(
                Get-ChildItem -LiteralPath $particleDirectory -File `
                    -Filter "smb_*.vpcf")
            foreach ($smbParticle in $allSmbParticles) {
                $particleText = Get-Content -Raw -LiteralPath (
                    $smbParticle.FullName)
                Assert-Condition (
                    $particleText -match 'C_OP_EndCapTimedDecay' -and
                    $particleText -match 'm_flDecayTime\s*=\s*0\.050000') (
                    "private SMB particle must remove its live sprite during StopPlayEndCap: " +
                    $smbParticle.Name)
            }
            $firstTileLeafText = Get-Content -Raw -LiteralPath (
                $tileLeaves[0].FullName)
            $firstActorLeafText = Get-Content -Raw -LiteralPath (
                $actorLeaves[0].FullName)
            $firstHudLeafText = Get-Content -Raw -LiteralPath (
                $hudLeaves[0].FullName)
            $firstSettlementLeafText = Get-Content -Raw -LiteralPath (
                $settlementLeaves[0].FullName)
            Assert-Condition (
                $firstTileLeafText -match
                    'm_flLiteralValue\s*=\s*0\.044444' -and
                $firstActorLeafText -match
                    'm_flLiteralValue\s*=\s*0\.088889' -and
                $firstHudLeafText -match
                    'm_flLiteralValue\s*=\s*0\.022222' -and
                $firstSettlementLeafText -match
                    'm_flLiteralValue\s*=\s*0\.022222') (
                "private SMB local carriers must use tile/actor/HUD/settlement-sized overlay sprites")

            $availableFrameKeys = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::OrdinalIgnoreCase)
            foreach ($property in $assetManifest.tileFrameSequences.PSObject.Properties) {
                [void]$availableFrameKeys.Add([string]$property.Name)
            }
            $missingFrameKeys = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::OrdinalIgnoreCase)
            foreach ($level in $campaign.levels) {
                foreach ($row in $level.metatileRows) {
                    foreach ($metatile in $row) {
                        $frameKey = "$($level.theme):$metatile"
                        if (!$availableFrameKeys.Contains($frameKey)) {
                            [void]$missingFrameKeys.Add($frameKey)
                        }
                    }
                }
            }
            Assert-Condition ($missingFrameKeys.Count -eq 0) (
                "private SMB campaign references missing exact frames: " +
                (($missingFrameKeys | Sort-Object) -join ", "))
        }
    }

    Invoke-VerificationStep "Build the SwiftlyS2 plugin" {
        dotnet build $projectFile --nologo --no-restore
        Assert-Condition ($LASTEXITCODE -eq 0) "dotnet build failed with exit code $LASTEXITCODE"
        $assembly = Join-Path $projectRoot "build\net10.0\SwiftParticleMenuDemo.dll"
        Assert-Condition (Test-Path -LiteralPath $assembly) "plugin assembly was not produced"
        $pluginExecutables = @(
            Get-ChildItem -LiteralPath (Join-Path $projectRoot "build\net10.0") `
                -File -Filter "*.exe" -ErrorAction SilentlyContinue)
        Assert-Condition ($pluginExecutables.Count -eq 0) (
            "SwiftlyS2 plugin build must not produce an EXE")

        dotnet publish $projectFile --nologo --no-restore /p:SkipZip=true
        Assert-Condition ($LASTEXITCODE -eq 0) (
            "dotnet publish failed with exit code $LASTEXITCODE")
        $publishDirectory = Join-Path $projectRoot "build\publish\SwiftParticleMenuDemo"
        Assert-Condition (
            !(Test-Path -LiteralPath (
                Join-Path $publishDirectory "smb_campaign.local.json"))) (
                "private SMB campaign leaked into publish output")
        Assert-Condition (
            !(Test-Path -LiteralPath (
                Join-Path $publishDirectory "smb_asset_manifest.local.json"))) (
                "private SMB asset manifest leaked into publish output")
        $publishExecutables = @(
            Get-ChildItem -LiteralPath $publishDirectory `
                -File -Filter "*.exe" -ErrorAction SilentlyContinue)
        Assert-Condition ($publishExecutables.Count -eq 0) (
            "SwiftlyS2 plugin publish must not contain an EXE")
    }

    Write-Host "`nVerification passed ($($passed.Count) steps):" -ForegroundColor Green
    $passed | ForEach-Object { Write-Host "  [OK] $_" -ForegroundColor Green }
    if (Test-Path -LiteralPath $localSmbManifest -PathType Leaf) {
        Write-Host "`nNext: restart the local server, run smb_core_test, then test the 32-course campaign with !smb (F closes)." -ForegroundColor Yellow
    }
    else {
        Write-Host "`nNext: run smb_core_test in-game. !smb remains asset-gated until a local installed manifest is generated." -ForegroundColor Yellow
    }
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
