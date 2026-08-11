# generate_menu_resources.ps1 — Source 2 VPCF/MKS/VTEX resource generation.
#
# Dot-sourced by generate_menu_assets.ps1 to keep the PNG rendering script
# focused on image generation.  All functions run in the caller's scope so
# they can access script-level variables ($TemplateRoot, $OutputDir,
# $particleDir, $itemsPerPage, $pageCount, etc.).
#
# Also usable standalone after PNGs are generated:
#   . "tools\generate_menu_resources.ps1"
#   New-MenuParticleDefinition -TextureName "my_tex" -Path "out.vpcf"

$TemplateRoot = Join-Path $PSScriptRoot "templates"

function Assert-MenuOverlayRenderer {

    param([string]$Content)



    $requiredFields = @(

        'm_bOnlyRenderInEffecsGameOverlay = true',

        'm_flMinSize =',

        'm_flMaxSize ='

    )

    foreach ($requiredField in $requiredFields) {

        if (!$Content.Contains($requiredField, [System.StringComparison]::Ordinal)) {

            throw "Generated menu particle lost required renderer field: $requiredField"

        }

    }

}





function New-MenuRootParticleDefinition {

    param([string]$Path)



    $childResources = [System.Collections.Generic.List[string]]::new()

    for ($pageIndex = 1; $pageIndex -le $pageCount; $pageIndex++) {

        $childResources.Add(("menu_page_{0}_status.vpcf" -f $pageIndex))

        for ($itemIndex = 1; $itemIndex -le $itemsPerPage; $itemIndex++) {

            $childResources.Add(("menu_page_{0}_item_{1}.vpcf" -f $pageIndex, $itemIndex))

        }

    }



    $childResources.Add("menu_page_total.vpcf")

    $childResources.Add("menu_highlight.vpcf")

    for ($buttonIndex = 1; $buttonIndex -le 3; $buttonIndex++) {

        $childResources.Add(("menu_navigation_highlight_{0}.vpcf" -f $buttonIndex))

    }

    $childResources.Add("menu_cursor.vpcf")



    $childRefs = @(

        foreach ($childResource in $childResources) {

            (Expand-Template `
                -RelativePath "particles/child_ref.vpcf.fragment" `
                -Values @{ CHILD_RESOURCE = $childResource }).TrimEnd("`r", "`n")

        }

    ) -join "`r`n"



    $childrenBlock = Expand-Template `
        -RelativePath "particles/children.vpcf.fragment" `
        -Values @{ CHILD_REFS = $childRefs }

    $content = Expand-MenuSpriteParticle `
        -TextureResource "materials/swift_particle_menu/menu_shell.vtex"



    if (![regex]::IsMatch($content, '\r?\n}\s*$')) {

        throw "Sprite particle template is missing its closing brace."

    }

    $content = [regex]::Replace(

        $content,

        '\r?\n}\s*$',

        "`r`n$($childrenBlock.TrimEnd("`r", "`n"))`r`n}",

        1)



    $content = Remove-TrailingWhitespace -Content $content

    Assert-MenuOverlayRenderer -Content $content

    Save-TextFileIfChanged -Content $content -Path $Path

}



function New-DynamicTextDemoRootParticleDefinition {

    param([string]$Path)



    $childRefs = @(

        for ($slot = 1; $slot -le 4; $slot++) {

            for ($digit = 0; $digit -le 9; $digit++) {

                $childResource = "dynamic_text_demo_slot_{0}_digit_{1}.vpcf" -f $slot, $digit

                (Expand-Template `
                    -RelativePath "particles/child_ref.vpcf.fragment" `
                    -Values @{ CHILD_RESOURCE = $childResource }).TrimEnd("`r", "`n")

            }

        }

    ) -join "`r`n"



    $childrenBlock = Expand-Template `
        -RelativePath "particles/children.vpcf.fragment" `
        -Values @{ CHILD_REFS = $childRefs }

    $content = Expand-DynamicTextDemoSpriteParticle `
        -TextureResource "materials/swift_particle_menu/dynamic_text_demo_panel.vtex"



    if (![regex]::IsMatch($content, '\r?\n}\s*$')) {

        throw "Dynamic-text demo sprite particle template is missing its closing brace."

    }

    $content = [regex]::Replace(

        $content,

        '\r?\n}\s*$',

        "`r`n$($childrenBlock.TrimEnd("`r", "`n"))`r`n}",

        1)



    $content = Remove-TrailingWhitespace -Content $content

    Assert-MenuOverlayRenderer -Content $content

    Save-TextFileIfChanged -Content $content -Path $Path

}



function New-DynamicTextDemoDigitParticleDefinition {

    param(

        [ValidateRange(0, 3)]

        [int]$SlotIndex,

        [ValidateRange(0, 9)]

        [int]$Digit,

        [string]$Path

    )



    # Slot 1..3 use CP16.xyz; slot 4 uses CP33.z so CP33.xy remains the

    # independent demo overlay origin.

    $controlPoint = if ($SlotIndex -lt 3) { 16 } else { 33 }

    $vectorComponent = if ($SlotIndex -lt 3) { $SlotIndex } else { 2 }

    $culture = [System.Globalization.CultureInfo]::InvariantCulture

    $digitValue = [double]$Digit

    $visibilityOperator = Expand-Template `
        -RelativePath "particles/dynamic_text_demo_digit_visibility.vpcf.fragment" `
        -Values @{

            DIGIT_CONTROL_POINT = $controlPoint

            DIGIT_VECTOR_COMPONENT = $vectorComponent

            DIGIT = $digitValue.ToString("0.000000", $culture)

            DIGIT_MIN = ($digitValue - 0.25).ToString("0.000000", $culture)

            DIGIT_MAX = ($digitValue + 0.25).ToString("0.000000", $culture)

        }



    $digitCentersX = @(435.0, 495.0, 555.0, 615.0)

    $digitCenterY = 445.0

    $centerXOffset = ($digitCentersX[$SlotIndex] - 512.0) / 512.0

    $centerYOffset = (512.0 - $digitCenterY) / 512.0

    $content = Expand-DynamicTextDemoSpriteParticle `
        -TextureResource "materials/swift_particle_menu/dynamic_text_demo_digit_$Digit.vtex" `
        -VisibilityOperator $visibilityOperator `
        -CenterXOffset $centerXOffset `
        -CenterYOffset $centerYOffset



    $content = Remove-TrailingWhitespace -Content $content

    Assert-MenuOverlayRenderer -Content $content

    Save-TextFileIfChanged -Content $content -Path $Path

}



function New-ParticleAtlasPocRootParticleDefinition {

    param([string]$Path)



    $childRefs = @(

        for ($slot = 1; $slot -le 4; $slot++) {

            (Expand-Template `
                -RelativePath "particles/child_ref.vpcf.fragment" `
                -Values @{

                    CHILD_RESOURCE = "particle_ui_atlas_poc_slot_{0}.vpcf" -f $slot

                }).TrimEnd("`r", "`n")

        }

    ) -join "`r`n"



    $childrenBlock = Expand-Template `
        -RelativePath "particles/children.vpcf.fragment" `
        -Values @{ CHILD_REFS = $childRefs }

    $content = Expand-DynamicTextDemoSpriteParticle `
        -TextureResource "materials/swift_particle_menu/particle_ui_atlas_poc_panel.vtex"



    if (![regex]::IsMatch($content, '\r?\n}\s*$')) {

        throw "Particle atlas PoC root template is missing its closing brace."

    }

    $content = [regex]::Replace(

        $content,

        '\r?\n}\s*$',

        "`r`n$($childrenBlock.TrimEnd("`r", "`n"))`r`n}",

        1)



    $content = Remove-TrailingWhitespace -Content $content

    Assert-MenuOverlayRenderer -Content $content

    Save-TextFileIfChanged -Content $content -Path $Path

}



function New-ParticleAtlasPocSlotParticleDefinition {

    param(

        [ValidateRange(0, 3)]

        [int]$SlotIndex,

        [string]$Path

    )



    # Slot 1..3 use CP16.xyz. Slot 4 uses CP33.z so CP33.xy remains

    # available for runtime overlay placement.

    $controlPoint = if ($SlotIndex -lt 3) { 16 } else { 33 }

    $vectorComponent = if ($SlotIndex -lt 3) { $SlotIndex } else { 2 }

    $sequenceOperator = Expand-Template `
        -RelativePath "particles/particle_ui_atlas_sequence.vpcf.fragment" `
        -Values @{

            SEQUENCE_CONTROL_POINT = $controlPoint

            SEQUENCE_VECTOR_COMPONENT = $vectorComponent

        }



    $digitCentersX = @(435.0, 495.0, 555.0, 615.0)

    $digitCenterY = 445.0

    $centerXOffset = ($digitCentersX[$SlotIndex] - 512.0) / 512.0

    $centerYOffset = (512.0 - $digitCenterY) / 512.0

    $content = Expand-ParticleAtlasPocSpriteParticle `
        -TextureResource "materials/swift_particle_menu/particle_ui_atlas_poc_digits.vtex" `
        -SequenceOperator $sequenceOperator `
        -CenterXOffset $centerXOffset `
        -CenterYOffset $centerYOffset



    if (!$content.Contains(

            'm_nOutputField = 9',

            [System.StringComparison]::Ordinal)) {

        throw "Particle atlas PoC slot lost sequence-number output field 9."

    }



    $content = Remove-TrailingWhitespace -Content $content

    Assert-MenuOverlayRenderer -Content $content

    Save-TextFileIfChanged -Content $content -Path $Path

}





function New-MenuParticleDefinition {

    param(

        [string]$TextureName,

        [string]$Path,

        [int]$VisiblePage = 0,

        [int]$VisibleHover = 0

    )



    if ($VisiblePage -gt 0 -and $VisibleHover -gt 0) {

        throw "Particle '$TextureName' cannot use page and hover visibility at the same time."

    }



    $texturePath = "materials/swift_particle_menu/$TextureName.vtex"

    if ($TextureName -eq "menu_highlight") {

        $visibilityOperator = Expand-Template `
            -RelativePath "particles/highlight_visibility.vpcf.fragment"

        $content = Expand-MenuSpriteParticle `
            -TextureResource $texturePath `
            -VisibilityOperator $visibilityOperator `
            -RendererOverrides @{

                CENTER_Y_MAP_TYPE = "PF_MAP_TYPE_REMAP"

                CENTER_Y_CONTROL_POINT = "34"

                CENTER_Y_INPUT0 = "1.000000"

                CENTER_Y_INPUT1 = "6.000000"

                CENTER_Y_OUTPUT0 = "0.512109"

                CENTER_Y_OUTPUT1 = "-0.366797"

            }

    }

    elseif ($TextureName -eq "menu_cursor") {

        $content = Expand-MenuSpriteParticle `
            -TextureResource $texturePath `
            -RendererOverrides @{

                CENTER_Y_CONTROL_POINT = "34"

                CENTER_Y_VECTOR_COMPONENT = "2"

                CENTER_X_VECTOR_COMPONENT = "2"

            }

    }

    else {

        $visibilityOperator = ""

        $culture = [System.Globalization.CultureInfo]::InvariantCulture

        if ($VisiblePage -gt 0) {

            $visibilityOperator = Expand-Template `
                -RelativePath "particles/page_visibility.vpcf.fragment" `
                -Values @{

                    PAGE = $VisiblePage.ToString("0.000000", $culture)

                    PAGE_MIN = ([double]$VisiblePage - 0.25).ToString("0.000000", $culture)

                    PAGE_MAX = ([double]$VisiblePage + 0.25).ToString("0.000000", $culture)

                }

        }

        elseif ($VisibleHover -gt 0) {

            $visibilityOperator = Expand-Template `
                -RelativePath "particles/hover_visibility.vpcf.fragment" `
                -Values @{

                    HOVER_TARGET = $VisibleHover.ToString("0.000000", $culture)

                    HOVER_MIN = ([double]$VisibleHover - 0.25).ToString("0.000000", $culture)

                    HOVER_MAX = ([double]$VisibleHover + 0.25).ToString("0.000000", $culture)

                }

        }



        $content = Expand-MenuSpriteParticle `
            -TextureResource $texturePath `
            -VisibilityOperator $visibilityOperator

    }



    Assert-MenuOverlayRenderer -Content $content

    $content = Remove-TrailingWhitespace -Content $content

    Save-TextFileIfChanged -Content $content -Path $Path

}





function New-MenuTextureDefinition {

    param(

        [string]$TextureName,

        [string]$Path

    )



    $content = Expand-Template `
        -RelativePath "materials/texture.vtex.tmpl" `
        -Values @{ TEXTURE_NAME = $TextureName }

    Save-TextFileIfChanged -Content $content -Path $Path

}





function New-MenuSequenceDefinition {

    param(

        [string]$TextureName,

        [string]$Path

    )



    $content = Expand-Template `
        -RelativePath "materials/sequence_single.mks.tmpl" `
        -Values @{ FRAME_NAME = "$TextureName.png" }

    Save-TextFileIfChanged -Content $content -Path $Path

}





function New-SingleFrameSequenceDefinition {

    param(

        [string]$FrameName,

        [string]$Path

    )



    $content = Expand-Template `
        -RelativePath "materials/sequence_single.mks.tmpl" `
        -Values @{ FRAME_NAME = $FrameName }

    Save-TextFileIfChanged -Content $content -Path $Path

}





function New-LegacyItemSequenceDefinition {

    param(

        [string]$FrameName,

        [string]$Path

    )



    # Source 2 assigns zero display time to a final single MKS frame, so the

    # compatibility item texture intentionally keeps a duplicated terminal frame.

    $content = Expand-Template `
        -RelativePath "materials/sequence_legacy_item.mks.tmpl" `
        -Values @{ FRAME_NAME = $FrameName }

    Save-TextFileIfChanged -Content $content -Path $Path

}



function New-MenuPanelSequenceDefinition {

    param([string]$Path)



    $builder = [System.Text.StringBuilder]::new()

    [void]$builder.AppendLine("sequence 0")

    [void]$builder.AppendLine()

    [void]$builder.AppendLine("frame menu_panel_idle.png 1")



    for ($i = 1; $i -le $items.Count; $i++) {

        [void]$builder.AppendLine(("frame menu_panel_{0}.png 1" -f $i))

    }



    # resourcecompiler gives the final MKS frame a zero display time, so keep

    # a duplicate sentinel after Close and address only frames 0..6 in code.

    [void]$builder.AppendLine(("frame menu_panel_{0}.png 1" -f $items.Count))



    Save-TextFileIfChanged -Content $builder.ToString() -Path $Path

}



function New-ParticleAtlasPocSequenceDefinition {

    param([string]$Path)



    $builder = [System.Text.StringBuilder]::new()

    for ($sequence = 0; $sequence -le 10; $sequence++) {

        [void]$builder.AppendLine(("sequence {0}" -f $sequence))

        [void]$builder.AppendLine()

        [void]$builder.AppendLine(

            ("frame particle_ui_atlas_poc_glyph_{0}.png 1" -f $sequence))

        if ($sequence -lt 10) {

            [void]$builder.AppendLine()

        }

    }



    Save-TextFileIfChanged -Content $builder.ToString() -Path $Path

}



for ($i = 0; $i -lt $items.Count; $i++) {

    $legacyTextureName = "menu_item_{0}" -f ($i + 1)

    for ($pageIndex = 0; $pageIndex -lt $pageCount; $pageIndex++) {

        $frameName = if ($pageIndex -eq 0) {

            "${legacyTextureName}_idle.png"

        }

        else {

            "${legacyTextureName}_page_$($pageIndex + 1)_idle.png"

        }

        New-CompositeMenuLayerBitmap `
            -Layer Item `
            -ItemIndex $i `
            -PageIndex $pageIndex `
            -Selected $false `
            -Path (Join-Path $OutputDir $frameName)



        $pageTextureName = "menu_page_{0}_item_{1}" -f ($pageIndex + 1), ($i + 1)

        New-MenuTextureDefinition `
            -TextureName $pageTextureName `
            -Path (Join-Path $OutputDir "$pageTextureName.vtex")

        New-SingleFrameSequenceDefinition `
            -FrameName $frameName `
            -Path (Join-Path $OutputDir "$pageTextureName.mks")

    }



    # ScreenLocked uses menu_page_N_item_M, while the custom Fixed and

    # FollowPosition compatibility modes still use these legacy item textures.

    New-MenuTextureDefinition `
        -TextureName $legacyTextureName `
        -Path (Join-Path $OutputDir "$legacyTextureName.vtex")

    New-LegacyItemSequenceDefinition `
        -FrameName "${legacyTextureName}_idle.png" `
        -Path (Join-Path $OutputDir "$legacyTextureName.mks")

}



New-CompositeMenuLayerBitmap `
    -Layer Shell `
    -Path (Join-Path $OutputDir "menu_shell.png")

New-MenuTextureDefinition `
    -TextureName "menu_shell" `
    -Path (Join-Path $OutputDir "menu_shell.vtex")

New-SingleFrameSequenceDefinition `
    -FrameName "menu_shell.png" `
    -Path (Join-Path $OutputDir "menu_shell.mks")



for ($pageIndex = 0; $pageIndex -lt $pageCount; $pageIndex++) {

    $pageStatusTextureName = "menu_page_{0}_status" -f ($pageIndex + 1)

    $pageStatusFrameName = "menu_page_status_{0}.png" -f ($pageIndex + 1)

    New-CompositeMenuLayerBitmap `
        -Layer PageStatus `
        -PageIndex $pageIndex `
        -Path (Join-Path $OutputDir $pageStatusFrameName)

    New-MenuTextureDefinition `
        -TextureName $pageStatusTextureName `
        -Path (Join-Path $OutputDir "$pageStatusTextureName.vtex")

    New-SingleFrameSequenceDefinition `
        -FrameName $pageStatusFrameName `
        -Path (Join-Path $OutputDir "$pageStatusTextureName.mks")

}



New-CompositeMenuLayerBitmap `
    -Layer PageTotal `
    -Path (Join-Path $OutputDir "menu_page_total.png")

New-MenuTextureDefinition `
    -TextureName "menu_page_total" `
    -Path (Join-Path $OutputDir "menu_page_total.vtex")

New-SingleFrameSequenceDefinition `
    -FrameName "menu_page_total.png" `
    -Path (Join-Path $OutputDir "menu_page_total.mks")



New-HighlightBitmap -Path (Join-Path $OutputDir "menu_highlight.png")

New-MenuTextureDefinition `
    -TextureName "menu_highlight" `
    -Path (Join-Path $OutputDir "menu_highlight.vtex")

New-MenuSequenceDefinition `
    -TextureName "menu_highlight" `
    -Path (Join-Path $OutputDir "menu_highlight.mks")



for ($buttonIndex = 0; $buttonIndex -lt 3; $buttonIndex++) {

    $navigationTextureName = "menu_navigation_highlight_{0}" -f ($buttonIndex + 1)

    $navigationFrameName = "$navigationTextureName.png"

    New-NavigationHighlightBitmap `
        -ButtonIndex $buttonIndex `
        -Path (Join-Path $OutputDir $navigationFrameName)

    New-MenuTextureDefinition `
        -TextureName $navigationTextureName `
        -Path (Join-Path $OutputDir "$navigationTextureName.vtex")

    New-SingleFrameSequenceDefinition `
        -FrameName $navigationFrameName `
        -Path (Join-Path $OutputDir "$navigationTextureName.mks")

}



New-MenuCursorBitmap -Path (Join-Path $OutputDir "menu_cursor.png")

New-MenuTextureDefinition `
    -TextureName "menu_cursor" `
    -Path (Join-Path $OutputDir "menu_cursor.vtex")

New-MenuSequenceDefinition `
    -TextureName "menu_cursor" `
    -Path (Join-Path $OutputDir "menu_cursor.mks")



New-DynamicTextDemoPanelBitmap -Path (Join-Path $OutputDir "dynamic_text_demo_panel.png")

New-MenuTextureDefinition `
    -TextureName "dynamic_text_demo_panel" `
    -Path (Join-Path $OutputDir "dynamic_text_demo_panel.vtex")

New-SingleFrameSequenceDefinition `
    -FrameName "dynamic_text_demo_panel.png" `
    -Path (Join-Path $OutputDir "dynamic_text_demo_panel.mks")



for ($digit = 0; $digit -le 9; $digit++) {

    $digitTextureName = "dynamic_text_demo_digit_{0}" -f $digit

    New-DynamicTextDemoDigitBitmap `
        -Digit $digit `
        -Path (Join-Path $OutputDir "$digitTextureName.png")

    New-MenuTextureDefinition `
        -TextureName $digitTextureName `
        -Path (Join-Path $OutputDir "$digitTextureName.vtex")

    New-SingleFrameSequenceDefinition `
        -FrameName "$digitTextureName.png" `
        -Path (Join-Path $OutputDir "$digitTextureName.mks")

}



New-ParticleAtlasPocPanelBitmap `
    -Path (Join-Path $OutputDir "particle_ui_atlas_poc_panel.png")

New-MenuTextureDefinition `
    -TextureName "particle_ui_atlas_poc_panel" `
    -Path (Join-Path $OutputDir "particle_ui_atlas_poc_panel.vtex")

New-SingleFrameSequenceDefinition `
    -FrameName "particle_ui_atlas_poc_panel.png" `
    -Path (Join-Path $OutputDir "particle_ui_atlas_poc_panel.mks")



for ($sequence = 0; $sequence -le 10; $sequence++) {

    New-ParticleAtlasPocGlyphBitmap `
        -Sequence $sequence `
        -Path (Join-Path $OutputDir ("particle_ui_atlas_poc_glyph_{0}.png" -f $sequence))

}

New-MenuTextureDefinition `
    -TextureName "particle_ui_atlas_poc_digits" `
    -Path (Join-Path $OutputDir "particle_ui_atlas_poc_digits.vtex")

New-ParticleAtlasPocSequenceDefinition `
    -Path (Join-Path $OutputDir "particle_ui_atlas_poc_digits.mks")



$previewDir = $PreviewDir

New-Item -ItemType Directory -Force -Path $previewDir | Out-Null

New-CompositeMenuPreview `
    -SelectedIndex -1 `
    -Path (Join-Path $previewDir "menu_idle.png")

New-DynamicTextDemoPreview `
    -OutputDir $OutputDir `
    -Path (Join-Path $previewDir "dynamic_text_demo.png")

New-ParticleAtlasPocPreview `
    -OutputDir $OutputDir `
    -Path (Join-Path $previewDir "particle_ui_atlas_poc.png")

New-CompositeMenuPreview `
    -SelectedIndex 0 `
    -Path (Join-Path $previewDir "menu_item_1_selected.png")

New-CompositeMenuPreview `
    -SelectedIndex 5 `
    -Path (Join-Path $previewDir "menu_item_6_selected.png")

if ($pageCount -gt 1) {

    New-CompositeMenuPreview `
        -SelectedIndex 0 `
        -PageIndex 1 `
        -Path (Join-Path $previewDir "menu_page_2_item_1_selected.png")

}



$particleDir = Join-Path (Split-Path -Parent (Split-Path -Parent $OutputDir)) "particles\swift_particle_menu"

New-Item -ItemType Directory -Force -Path $particleDir | Out-Null



for ($slotIndex = 0; $slotIndex -lt 4; $slotIndex++) {

    for ($digit = 0; $digit -le 9; $digit++) {

        $demoParticleName = "dynamic_text_demo_slot_{0}_digit_{1}" -f ($slotIndex + 1), $digit

        New-DynamicTextDemoDigitParticleDefinition `
            -SlotIndex $slotIndex `
            -Digit $digit `
            -Path (Join-Path $particleDir "$demoParticleName.vpcf")

    }

}

New-DynamicTextDemoRootParticleDefinition `
    -Path (Join-Path $particleDir "dynamic_text_demo_root.vpcf")



for ($slotIndex = 0; $slotIndex -lt 4; $slotIndex++) {

    New-ParticleAtlasPocSlotParticleDefinition `
        -SlotIndex $slotIndex `
        -Path (Join-Path $particleDir ("particle_ui_atlas_poc_slot_{0}.vpcf" -f ($slotIndex + 1)))

}

New-ParticleAtlasPocRootParticleDefinition `
    -Path (Join-Path $particleDir "particle_ui_atlas_poc_root.vpcf")



if ($SkipParticleTextGeneration) {
    Write-Host "Skipped Particle Text glyph generation (menu-only mode)."
}
else {
    & (Join-Path $PSScriptRoot "generate_particle_text_assets.ps1") `
        -OutputDir $OutputDir `
        -ParticleDir $particleDir `
        -DefinitionPath $ParticleTextDefinitionPath `
        -ManifestPath (Join-Path $PSScriptRoot "..\config\runtime\particle_text_ui_manifest.json") `
        -PreviewPath (Join-Path $PreviewDir "particle_text_runtime.png")
}


