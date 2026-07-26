#Requires -Version 7.0

param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot ".."))
)

$ErrorActionPreference = "Stop"

& (Join-Path $PSScriptRoot "prepare_box_sound_images.ps1") -ProjectRoot $ProjectRoot

$materialDirectory = Join-Path $ProjectRoot "resources_src\materials\swift_particle_menu"
$particleDirectory = Join-Path $ProjectRoot "resources_src\particles\swift_particle_menu"
$templateDirectory = Join-Path $PSScriptRoot "templates"
New-Item -ItemType Directory -Force -Path $materialDirectory, $particleDirectory | Out-Null

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$vtexTemplate = [System.IO.File]::ReadAllText(
    (Join-Path $templateDirectory "materials\texture.vtex.tmpl"))
$singleFrameTemplate = [System.IO.File]::ReadAllText(
    (Join-Path $templateDirectory "materials\sequence_single.mks.tmpl"))
$baseParticlePath = Join-Path $particleDirectory "menu_shell.vpcf"
$hoverVisibilityTemplate = [System.IO.File]::ReadAllText(
    (Join-Path $templateDirectory "particles\hover_visibility.vpcf.fragment"))

if (!(Test-Path -LiteralPath $baseParticlePath)) {
    throw "Verified menu shell particle template is missing: $baseParticlePath"
}

$itemStems = @(
    "box_sound_big_dog_bark",
    "box_sound_hakimi",
    "box_sound_genshin_start",
    "box_sound_spike"
)
$highlightStems = 1..4 | ForEach-Object { "box_sound_highlight_$_" }
$materialStems = @("box_sound_shell") + $itemStems + $highlightStems

function Save-Utf8Text {
    param(
        [string]$Path,
        [string]$Content
    )

    $normalized = $Content.Replace("`r`n", "`n").Replace("`r", "`n")
    $normalized = $normalized.Replace("`n", [System.Environment]::NewLine).TrimEnd("`r", "`n")
    [System.IO.File]::WriteAllText($Path, $normalized, $utf8NoBom)
}

function New-BoxSoundMaterialSet {
    param([string]$Stem)

    $vtex = $vtexTemplate.Replace("{{TEXTURE_NAME}}", $Stem)
    $mks = $singleFrameTemplate.Replace("{{FRAME_NAME}}", "$Stem.png")
    Save-Utf8Text -Path (Join-Path $materialDirectory "$Stem.vtex") -Content $vtex
    Save-Utf8Text -Path (Join-Path $materialDirectory "$Stem.mks") -Content $mks
}

function New-BoxSoundSpriteParticle {
    param(
        [string]$Stem,
        [int]$VisibleHover = 0
    )

    $content = [System.IO.File]::ReadAllText($baseParticlePath).Replace(
        'materials/swift_particle_menu/menu_shell.vtex',
        "materials/swift_particle_menu/$Stem.vtex")

    if ($VisibleHover -gt 0) {
        $culture = [System.Globalization.CultureInfo]::InvariantCulture
        $visibility = $hoverVisibilityTemplate.Replace(
            "{{HOVER_TARGET}}",
            $VisibleHover.ToString("0.000000", $culture)).Replace(
            "{{HOVER_MIN}}",
            ($VisibleHover - 0.25).ToString("0.000000", $culture)).Replace(
            "{{HOVER_MAX}}",
            ($VisibleHover + 0.25).ToString("0.000000", $culture))

        $decayClassIndex = $content.IndexOf(
            '_class = "C_OP_Decay"',
            [System.StringComparison]::Ordinal)
        if ($decayClassIndex -lt 0) {
            throw "Verified sprite particle has no decay operator: $baseParticlePath"
        }
        $operatorStart = $content.LastIndexOf("`t`t{", $decayClassIndex)
        if ($operatorStart -lt 0) {
            throw "Could not locate decay operator block in $baseParticlePath"
        }
        $content = $content.Insert($operatorStart, $visibility)
    }

    Save-Utf8Text -Path (Join-Path $particleDirectory "$Stem.vpcf") -Content $content
}

function New-BoxSoundHudRoot {
    param([string]$Path)

    $content = [System.IO.File]::ReadAllText($baseParticlePath).Replace(
        'materials/swift_particle_menu/menu_shell.vtex',
        'materials/swift_particle_menu/box_sound_shell.vtex')
    $children = @(
        $itemStems
        $highlightStems
        "menu_cursor"
    )
    $childLines = @(
        foreach ($child in $children) {
            "`t`t{`n`t`t`tm_ChildRef = resource:`"particles/swift_particle_menu/$child.vpcf`"`n`t`t},"
        }
    ) -join [System.Environment]::NewLine
    $childrenBlock = @"
	m_Children =
	[
$childLines
	]
"@

    $lastBrace = $content.LastIndexOf('}')
    if ($lastBrace -lt 0) {
        throw "Verified sprite particle has no closing brace: $baseParticlePath"
    }
    $content = $content.Insert($lastBrace, $childrenBlock + [System.Environment]::NewLine)
    Save-Utf8Text -Path $Path -Content $content
}

foreach ($stem in $materialStems) {
    New-BoxSoundMaterialSet -Stem $stem
}

New-BoxSoundSpriteParticle -Stem "box_sound_shell"
foreach ($stem in $itemStems) {
    New-BoxSoundSpriteParticle -Stem $stem
}
for ($index = 0; $index -lt $highlightStems.Count; $index++) {
    New-BoxSoundSpriteParticle `
        -Stem $highlightStems[$index] `
        -VisibleHover ($index + 1)
}
New-BoxSoundHudRoot -Path (Join-Path $particleDirectory "box_sound_hud_root.vpcf")

# Remove resources produced by the superseded independent-sprite layout. The
# box HUD now reuses the existing menu_cursor child at the root panel scale.
$obsoletePaths = @(
    (Join-Path $materialDirectory "box_sound_highlight.png"),
    (Join-Path $materialDirectory "box_sound_highlight.mks"),
    (Join-Path $materialDirectory "box_sound_highlight.vtex"),
    (Join-Path $particleDirectory "box_sound_highlight.vpcf"),
    (Join-Path $materialDirectory "box_sound_cursor.png"),
    (Join-Path $materialDirectory "box_sound_cursor.mks"),
    (Join-Path $materialDirectory "box_sound_cursor.vtex"),
    (Join-Path $particleDirectory "box_sound_cursor.vpcf")
)
foreach ($obsoletePath in $obsoletePaths) {
    if (Test-Path -LiteralPath $obsoletePath) {
        Remove-Item -LiteralPath $obsoletePath -Force
    }
}

Write-Host "Generated one composite box HUD root with $($itemStems.Count) item layers, $($highlightStems.Count) hover layers, and the shared menu cursor."
