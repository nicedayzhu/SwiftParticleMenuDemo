param(
    [string]$OutputDir = (Join-Path $PSScriptRoot "..\resources_src\materials\swift_particle_menu"),
    [string]$ParticleDir = (Join-Path $PSScriptRoot "..\resources_src\particles\swift_particle_menu"),
    [string]$DefinitionPath = (Join-Path $PSScriptRoot "..\config\authoring\particle_text_ui.json"),
    [string]$ManifestPath = (Join-Path $PSScriptRoot "..\config\runtime\particle_text_ui_manifest.json"),
    [string]$PreviewPath = (Join-Path $PSScriptRoot "..\build\previews\particle_text_runtime.png"),
    [switch]$PreviewOnly
)

$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    throw "PowerShell 7+ (pwsh) is required for Unicode Rune-safe Particle Text generation."
}

. (Join-Path $PSScriptRoot "_common.ps1")

Add-Type -AssemblyName System.Drawing

$templateRoot = Join-Path $PSScriptRoot "templates"
$culture = [System.Globalization.CultureInfo]::InvariantCulture

function ConvertTo-RuneStrings {
    param([AllowEmptyString()][string]$Text)

    $result = [System.Collections.Generic.List[string]]::new()
    $offset = 0
    while ($offset -lt $Text.Length) {
        $rune = [System.Text.Rune]::GetRuneAt($Text, $offset)
        $result.Add($rune.ToString())
        $offset += $rune.Utf16SequenceLength
    }

    return $result.ToArray()
}

function Get-SingleRune {
    param(
        [string]$Text,
        [string]$PropertyName
    )

    $runes = @(ConvertTo-RuneStrings -Text $Text)
    if ($runes.Count -ne 1) {
        throw "Particle Text property '$PropertyName' must contain exactly one Unicode code point."
    }

    return $runes[0]
}

function Get-RuneValue {
    param([string]$Glyph)

    return [System.Text.Rune]::GetRuneAt($Glyph, 0).Value
}

function Test-IsCjkRune {
    param([int]$Value)

    return ($Value -ge 0x3400 -and $Value -le 0x4DBF) -or
        ($Value -ge 0x4E00 -and $Value -le 0x9FFF) -or
        ($Value -ge 0xF900 -and $Value -le 0xFAFF) -or
        ($Value -ge 0x20000 -and $Value -le 0x2EBEF) -or
        ($Value -ge 0x30000 -and $Value -le 0x323AF)
}

function ConvertTo-PTAssetColor {
    param([string]$Value)

    if ($Value -match '^#([0-9A-Fa-f]{6})$') {
        $r = [Convert]::ToByte($Matches[1].Substring(0, 2), 16)
        $g = [Convert]::ToByte($Matches[1].Substring(2, 2), 16)
        $b = [Convert]::ToByte($Matches[1].Substring(4, 2), 16)
        return [System.Drawing.Color]::FromArgb(255, $r, $g, $b)
    }
    throw "Particle Text color must be a #RRGGBB hex string, got: $Value"
}
function Get-ParticleTextPalette {
    param([string]$StylePreset)

    switch ($StylePreset) {
        "carbon-gold" {
            return [pscustomobject]@{
                Background = [System.Drawing.Color]::FromArgb(52, 53, 50)
                Accent = [System.Drawing.Color]::FromArgb(228, 174, 57)
                Text = [System.Drawing.Color]::FromArgb(247, 250, 252)
                Muted = [System.Drawing.Color]::FromArgb(194, 190, 178)
            }
        }
        "midnight-blue" {
            return [pscustomobject]@{
                Background = [System.Drawing.Color]::FromArgb(29, 34, 40)
                Accent = [System.Drawing.Color]::FromArgb(78, 164, 255)
                Text = [System.Drawing.Color]::FromArgb(247, 250, 252)
                Muted = [System.Drawing.Color]::FromArgb(177, 188, 199)
            }
        }
        "signal-red" {
            return [pscustomobject]@{
                Background = [System.Drawing.Color]::FromArgb(56, 39, 39)
                Accent = [System.Drawing.Color]::FromArgb(239, 98, 95)
                Text = [System.Drawing.Color]::FromArgb(255, 247, 246)
                Muted = [System.Drawing.Color]::FromArgb(211, 183, 180)
            }
        }
        "emerald" {
            return [pscustomobject]@{
                Background = [System.Drawing.Color]::FromArgb(32, 51, 47)
                Accent = [System.Drawing.Color]::FromArgb(67, 201, 163)
                Text = [System.Drawing.Color]::FromArgb(244, 255, 251)
                Muted = [System.Drawing.Color]::FromArgb(178, 210, 200)
            }
        }
        default {
            throw "Particle Text Panel.StylePreset must be carbon-gold, midnight-blue, signal-red, or emerald."
        }
    }
}





function Save-BitmapIfChanged {
    param(
        [System.Drawing.Bitmap]$Bitmap,
        [string]$Path
    )

    $parent = Split-Path -Parent $Path
    New-Item -ItemType Directory -Force -Path $parent | Out-Null
    $stream = [System.IO.MemoryStream]::new()
    try {
        $Bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
        $generated = $stream.ToArray()
        if (Test-Path -LiteralPath $Path) {
            $existing = [System.IO.File]::ReadAllBytes($Path)
            if ([System.Linq.Enumerable]::SequenceEqual($generated, $existing)) {
                return
            }
        }

        [System.IO.File]::WriteAllBytes($Path, $generated)
    }
    finally {
        $stream.Dispose()
    }
}

function Remove-StaleGlyphBitmaps {
    param(
        [string]$Directory,
        [string]$ResourceName,
        [int]$KeepCount
    )

    $resolved = [System.IO.Path]::GetFullPath($Directory)
    if ((Split-Path -Leaf $resolved) -ne "swift_particle_menu") {
        throw "Refusing to clean unexpected Particle Text output directory: $resolved"
    }

    $escapedName = [regex]::Escape($ResourceName)
    foreach ($file in Get-ChildItem -LiteralPath $resolved -File -Filter "${ResourceName}_glyph_*.png") {
        if ($file.Name -notmatch "^${escapedName}_glyph_(\d{3,5})\.png$") {
            continue
        }

        $index = [int]$Matches[1]
        if ($index -ge $KeepCount) {
            Remove-Item -LiteralPath $file.FullName -Force
        }
    }
}

function Get-Sha256Text {
    param([string]$Text)

    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
    $hash = [System.Security.Cryptography.SHA256]::HashData($bytes)
    return [Convert]::ToHexString($hash)
}

function Get-PanelGeometry {
    param(
        [object[]]$Rows,
        [int]$FrameSize
    )

    $rowCount = $Rows.Count
    $maximumSegments = [int](
        $Rows |
            ForEach-Object { [int]$_.SegmentCount } |
            Measure-Object -Maximum).Maximum
    $panelWidth = switch ($maximumSegments) {
        1 { 700 }
        2 { 820 }
        default { 900 }
    }
    $headerHeight = 116
    $rowHeight = 54
    $footerHeight = 48
    $panelHeight = $headerHeight + ($rowCount * $rowHeight) + $footerHeight
    $panelLeft = [int]((1024 - $panelWidth) / 2)
    $panelTop = [int]((1024 - $panelHeight) / 2)
    # Reserve enough room for full CJK labels. This remains useful when a
    # creator raises the label size in Web Builder.
    $labelWidth = 300
    $valueLeft = $panelLeft + $labelWidth
    $valueRight = $panelLeft + $panelWidth - 28
    $valueCenterX = ($valueLeft + $valueRight) * 0.5
    $labelLeft = $panelLeft + 36
    $labelRight = $valueLeft - 22
    $rowCenters = @(
        for ($rowIndex = 0; $rowIndex -lt $rowCount; $rowIndex++) {
            $panelTop + $headerHeight + ($rowIndex * $rowHeight) + ($rowHeight * 0.5)
        }
    )
    # Runtime placement was authored against a logical 512px glyph canvas.
    # Small padded source frames keep the same visible glyph size while making
    # each multi-sequence bank practical for the client GPU.
    # Match the 24px bitmap labels while keeping the original slot advance.
    # The previous 0.58 factor was authored for a 39px glyph source and made
    # runtime values visually larger than labels; at some transparent-sort
    # boundaries full-width CJK glyphs also appeared to overlap. 0.36 is
    # 24 / 39 of that source scale (rounded), so labels and values share one
    # typographic scale without reducing the available character capacity.
    $packedGlyphTextScale = 0.36 * ($FrameSize / 512.0)
    return [pscustomobject]@{
        PanelWidth = $panelWidth
        PanelHeight = $panelHeight
        FrameSize = $FrameSize
        PanelLeft = $panelLeft
        PanelTop = $panelTop
        HeaderHeight = $headerHeight
        RowHeight = $rowHeight
        FooterHeight = $footerHeight
        LabelWidth = $labelWidth
        LabelLeft = $labelLeft
        LabelRight = $labelRight
        ValueLeft = $valueLeft
        ValueRight = $valueRight
        ValueCenterX = $valueCenterX
        RowCentersY = $rowCenters
        TextScale = $packedGlyphTextScale
        SegmentAdvance = (238.0 * $glyphSpacingFactor) / 512.0
    }
}

function New-PanelBitmap {
    param(
        [string]$Title,
        [string]$Subtitle,
        [string]$Footer,
        [string]$FontFamily,
        [object[]]$Rows,
        [object]$Geometry,
        [object]$Palette,
        [double]$BackgroundOpacity,
        [switch]$TextOnly,
        [string]$Path,
        [int]$TitleFontSize = 23,
        [int]$SubtitleFontSize = 15,
        [int]$FooterFontSize = 13,
        [System.Drawing.Color]$TitleColor,
        [System.Drawing.Color]$SubtitleColor,
        [System.Drawing.Color]$FooterColor
    )

    $bitmap = [System.Drawing.Bitmap]::new(
        1024,
        1024,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.TextRenderingHint =
            [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $graphics.Clear([System.Drawing.Color]::Transparent)

        $backgroundOpacity = [Math]::Clamp($BackgroundOpacity, 0.0, 1.0)
        $shadowAlpha = [int][Math]::Round(100 * $backgroundOpacity)
        $panelAlpha = [int][Math]::Round(246 * $backgroundOpacity)
        $shadowBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb($shadowAlpha, 0, 0, 0))
        $panelBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb($panelAlpha, $Palette.Background))
        $titleBrushColor = if ($PSBoundParameters.ContainsKey("TitleColor")) { $TitleColor } else { $Palette.Text }
        $subtitleBrushColor = if ($PSBoundParameters.ContainsKey("SubtitleColor")) { $SubtitleColor } else { [System.Drawing.Color]::FromArgb(220, $Palette.Muted) }
        $footerBrushColor = if ($PSBoundParameters.ContainsKey("FooterColor")) { $FooterColor } else { [System.Drawing.Color]::FromArgb(220, $Palette.Muted) }
        $accentBrush = [System.Drawing.SolidBrush]::new(
            $Palette.Accent)
        $titleBrush = [System.Drawing.SolidBrush]::new($titleBrushColor)
        $mutedBrush = [System.Drawing.SolidBrush]::new($subtitleBrushColor)
        $footerBrush = [System.Drawing.SolidBrush]::new($footerBrushColor)
        $dividerPen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(100, $Palette.Accent),
            1)
        $titleFont = [System.Drawing.Font]::new(
            "Segoe UI Semibold",
            [single]$TitleFontSize,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $subtitleFont = [System.Drawing.Font]::new(
            "Segoe UI",
            [single]$SubtitleFontSize,
            [System.Drawing.FontStyle]::Regular,
            [System.Drawing.GraphicsUnit]::Pixel)
        $footerFont = [System.Drawing.Font]::new(
            "Segoe UI Semibold",
            [single]$FooterFontSize,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        try {
            $left = $Geometry.PanelLeft
            $top = $Geometry.PanelTop
            $width = $Geometry.PanelWidth
            $height = $Geometry.PanelHeight
            $right = $left + $width
            if (!$TextOnly) {
                $graphics.FillRectangle($shadowBrush, $left + 8, $top + 9, $width, $height)
                $graphics.FillRectangle($panelBrush, $left, $top, $width, $height)
                $graphics.FillRectangle($accentBrush, $left, $top, 6, $height)
            }
            $graphics.DrawString($Title, $titleFont, $titleBrush, $left + 36, $top + 24)
            $graphics.DrawString($Subtitle, $subtitleFont, $mutedBrush, $left + 38, $top + 61)
            $headerDividerY = $top + $Geometry.HeaderHeight - 12
            if (!$TextOnly) {
                $graphics.DrawLine(
                    $dividerPen,
                    $left + 36,
                    $headerDividerY,
                    $right - 28,
                    $headerDividerY)
            }

            for ($rowIndex = 0; $rowIndex -lt $Rows.Count; $rowIndex++) {
                $row = $Rows[$rowIndex]
                $centerY = [double]$Geometry.RowCentersY[$rowIndex]
                $rowLabelFont = [System.Drawing.Font]::new(
                    $FontFamily,
                    [single]$row.LabelFontSize,
                    [System.Drawing.FontStyle]::Bold,
                    [System.Drawing.GraphicsUnit]::Pixel)
                $labelFormat = [System.Drawing.StringFormat]::new()
                try {
                    $labelFormat.Alignment = switch ([string]$row.LabelAlignment) {
                        "Center" { [System.Drawing.StringAlignment]::Center }
                        "Right" { [System.Drawing.StringAlignment]::Far }
                        default { [System.Drawing.StringAlignment]::Near }
                    }
                    $labelFormat.LineAlignment =
                        [System.Drawing.StringAlignment]::Center
                    $labelFormat.Trimming =
                        [System.Drawing.StringTrimming]::EllipsisCharacter
                    $labelFormat.FormatFlags =
                        [System.Drawing.StringFormatFlags]::NoWrap
                    $labelRectangle = [System.Drawing.RectangleF]::new(
                        [single]$Geometry.LabelLeft,
                        [single]($centerY - ($Geometry.RowHeight * 0.5)),
                        [single]($Geometry.LabelRight - $Geometry.LabelLeft),
                        [single]$Geometry.RowHeight)
                    $graphics.DrawString(
                        [string]$row.Label,
                        $rowLabelFont,
                        $titleBrush,
                        $labelRectangle,
                        $labelFormat)
                }
                finally {
                    $labelFormat.Dispose()
                    $rowLabelFont.Dispose()
                }
                if (!$TextOnly -and $rowIndex -lt $Rows.Count - 1) {
                    $dividerY = $top + $Geometry.HeaderHeight +
                        (($rowIndex + 1) * $Geometry.RowHeight)
                    $graphics.DrawLine(
                        $dividerPen,
                        $left + 36,
                        $dividerY,
                        $right - 28,
                        $dividerY)
                }
            }

            $footerY = $top + $height - $Geometry.FooterHeight + 15
            if (!$TextOnly) {
                $graphics.FillEllipse($accentBrush, $left + 37, $footerY + 4, 7, 7)
            }
            $graphics.DrawString($Footer, $footerFont, $footerBrush, $left + 52, $footerY)
        }
        finally {
            $footerFont.Dispose()
            $subtitleFont.Dispose()
            $titleFont.Dispose()
            $titleBrush.Dispose()
            $mutedBrush.Dispose()
            $footerBrush.Dispose()
            $dividerPen.Dispose()
            $mutedBrush.Dispose()
            $titleBrush.Dispose()
            $accentBrush.Dispose()
            $panelBrush.Dispose()
            $shadowBrush.Dispose()
        }

        Save-BitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function New-PanelBackdrop {
    param(
        [object]$Geometry,
        [double]$Opacity,
        [object]$Palette,
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(
        1024,
        1024,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.Clear([System.Drawing.Color]::Transparent)

        $left = $Geometry.PanelLeft
        $top = $Geometry.PanelTop
        $width = $Geometry.PanelWidth
        $height = $Geometry.PanelHeight

        $alpha = [int][Math]::Clamp([Math]::Round($Opacity * 255), 0, 255)
        $backdropBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb($alpha, 4, 8, 12))
        $graphics.FillRectangle($backdropBrush, $left, $top, $width, $height)
        $backdropBrush.Dispose()

        $borderAlpha = [int][Math]::Clamp([Math]::Round($Opacity * 200), 0, 255)
        $borderColor = [System.Drawing.Color]::FromArgb(
            $borderAlpha,
            $Palette.Accent.R,
            $Palette.Accent.G,
            $Palette.Accent.B)
        $borderPen = [System.Drawing.Pen]::new($borderColor, 2)
        $graphics.DrawRectangle($borderPen, $left, $top, $width - 1, $height - 1)
        $borderPen.Dispose()

        Save-BitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function New-GlyphBitmap {
    param(
        [string]$Glyph,
        [string]$BlankGlyph,
        [string]$FontFamily,
        [int]$FrameSize,
        [double]$FontSize,
        [System.Drawing.Color]$TextColor,
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(
        $FrameSize,
        $FrameSize,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.TextRenderingHint =
            [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $graphics.Clear([System.Drawing.Color]::Transparent)

        if ($Glyph -ne $BlankGlyph) {
            $font = [System.Drawing.Font]::new(
                $FontFamily,
                [single]$FontSize,
                [System.Drawing.FontStyle]::Bold,
                [System.Drawing.GraphicsUnit]::Pixel)
            $brush = [System.Drawing.SolidBrush]::new(
                $TextColor)
            try {
                if (!$font.Name.Equals(
                        $FontFamily,
                        [System.StringComparison]::OrdinalIgnoreCase)) {
                    throw "Requested font '$FontFamily' was substituted with '$($font.Name)'."
                }

                $size = $graphics.MeasureString($Glyph, $font)
                $graphics.DrawString(
                    $Glyph,
                    $font,
                    $brush,
                    ($FrameSize - $size.Width) * 0.5,
                    ($FrameSize - $size.Height) * 0.5)
            }
            finally {
                $brush.Dispose()
                $font.Dispose()
            }
        }

        Save-BitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function New-TextureDefinition {
    param(
        [string]$TextureName,
        [string]$Path
    )

    $content = Expand-Template `
        -RelativePath "materials/texture.vtex.tmpl" `
        -Values @{ TEXTURE_NAME = $TextureName }
    Save-TextFileIfChanged -Content $content -Path $Path
}

function New-SingleFrameSequence {
    param(
        [string]$FrameName,
        [string]$Path
    )

    $content = Expand-Template `
        -RelativePath "materials/sequence_single.mks.tmpl" `
        -Values @{ FRAME_NAME = $FrameName }
    Save-TextFileIfChanged -Content $content -Path $Path
}

function New-GlyphSequenceBankSheet {
    param(
        [string]$ResourceName,
        [int]$GlobalStart,
        [int]$GlyphCount,
        [string]$Path
    )

    $builder = [System.Text.StringBuilder]::new()
    for ($sequence = 0; $sequence -lt $GlyphCount; $sequence++) {
        $globalSequence = $GlobalStart + $sequence
        [void]$builder.AppendLine(("sequence {0}" -f $sequence))
        [void]$builder.AppendLine()
        [void]$builder.AppendLine(
            ("frame {0}_glyph_{1:D3}.png 1" -f $ResourceName, $globalSequence))
        if ($sequence -lt $GlyphCount - 1) {
            [void]$builder.AppendLine()
        }
    }

    Save-TextFileIfChanged -Content $builder.ToString() -Path $Path
}

function Expand-RootSpriteParticle {
    param(
        [string]$TextureResource,
        [string]$BackdropTextureResource
    )

    return Expand-Template `
        -RelativePath "particles/particle_text_sprite.vpcf.tmpl" `
        -Values @{
            TEXTURE_RESOURCE = $TextureResource
            BACKDROP_TEXTURE_RESOURCE = $BackdropTextureResource
            SEQUENCE_OPERATOR = ""
        }
}

function New-PanelRootParticle {
    param(
        [string]$ResourceName,
        [string]$Path
    )

    $content = Expand-RootSpriteParticle `
        -TextureResource "materials/swift_particle_menu/${ResourceName}_panel.vtex" `
        -BackdropTextureResource "materials/swift_particle_menu/${ResourceName}_panel_backdrop.vtex"
    Save-TextFileIfChanged -Content $content -Path $Path
}

function Get-SlotControlPoint {
    param([int]$SlotIndex)

    switch ($SlotIndex) {
        0 { return [pscustomobject]@{ ControlPoint = 16; Component = 0 } }
        1 { return [pscustomobject]@{ ControlPoint = 16; Component = 1 } }
        2 { return [pscustomobject]@{ ControlPoint = 16; Component = 2 } }
        3 { return [pscustomobject]@{ ControlPoint = 17; Component = 2 } }
        4 { return [pscustomobject]@{ ControlPoint = 33; Component = 2 } }
        5 { return [pscustomobject]@{ ControlPoint = 34; Component = 1 } }
        6 { return [pscustomobject]@{ ControlPoint = 34; Component = 2 } }
        default { throw "Particle Text currently supports exactly seven CP-backed glyph slots." }
    }
}

function New-SegmentBankParticle {
    param(
        [string]$ResourceName,
        [int]$SlotIndex,
        [int]$BankNumber,
        [int]$BankGlobalStart,
        [int]$BankGlyphCount,
        [double]$SlotXOffset,
        [string]$Path
    )

    $slotControlPoint = Get-SlotControlPoint -SlotIndex $SlotIndex
    $bankGlobalEnd = $BankGlobalStart + $BankGlyphCount - 1
    $content = Expand-Template `
        -RelativePath "particles/particle_text_segment.vpcf.tmpl" `
        -Values @{
            TEXTURE_RESOURCE = "materials/swift_particle_menu/${ResourceName}_glyphs_bank_${BankNumber}.vtex"
            GLYPH_CONTROL_POINT = $slotControlPoint.ControlPoint
            GLYPH_COMPONENT = $slotControlPoint.Component
            BANK_GLOBAL_START = $BankGlobalStart.ToString("0.000000", $culture)
            BANK_GLOBAL_END = $bankGlobalEnd.ToString("0.000000", $culture)
            BANK_LOCAL_END = ($BankGlyphCount - 1).ToString("0.000000", $culture)
            BANK_VISIBILITY_START = ($BankGlobalStart - 0.25).ToString("0.000000", $culture)
            BANK_VISIBILITY_END = ($bankGlobalEnd + 0.25).ToString("0.000000", $culture)
            # Keep slope = 1: the remap must evaluate to CP33.x + slotOffset.
            # CP33 uses text-space (layout / TextScale), so the old [-5, 5]
            # span saturated for normal row origins and made glyphs appear
            # stationary while the unbounded panel root kept moving.
            POSITION_MAP_INPUT_MIN = "-1000.000000"
            POSITION_MAP_INPUT_MAX = "1000.000000"
            SLOT_X_OUTPUT_MIN = ($SlotXOffset - 1000.0).ToString("0.000000", $culture)
            SLOT_X_OUTPUT_MAX = ($SlotXOffset + 1000.0).ToString("0.000000", $culture)
        }

    if (([regex]::Matches($content, 'm_nOutputField = 9')).Count -ne 1 -or
        ([regex]::Matches($content, 'm_nOutputField = 7')).Count -ne 2 -or
        [regex]::IsMatch($content, 'PF_TYPE_PARTICLE_NUMBER')) {
        throw "Particle Text glyph bank must use one direct CP glyph slot."
    }

    Save-TextFileIfChanged -Content $content -Path $Path
}

function New-SegmentBankRootParticle {
    param(
        [string]$ResourceName,
        [int]$SlotCount,
        [int]$BankNumber,
        [string]$Path
    )

    $children = [System.Text.StringBuilder]::new()
    for ($slot = 0; $slot -lt $SlotCount; $slot++) {
        [void]$children.AppendLine("        {")
        [void]$children.AppendLine((
            '            m_ChildRef = resource:"particles/swift_particle_menu/{0}_segment_slot_{1}_bank_{2}.vpcf"' -f
            $ResourceName,
            ($slot + 1),
            $BankNumber))
        [void]$children.AppendLine("        },")
    }

    $content = Expand-Template `
        -RelativePath "particles/particle_text_segment_root.vpcf.tmpl" `
        -Values @{
            CHILD_REFS = $children.ToString().TrimEnd()
        }
    $expectedChildCount = $SlotCount
    if (([regex]::Matches($content, 'm_ChildRef = resource:')).Count -ne $expectedChildCount) {
        throw "Particle Text bank root must contain exactly $expectedChildCount slot children."
    }
    Save-TextFileIfChanged -Content $content -Path $Path
}

function Remove-StaleParticleTextBankAssets {
    param(
        [string]$MaterialDirectory,
        [string]$ParticleDirectory,
        [string]$ResourceName,
        [int]$SlotCount,
        [int]$BankCount
    )

    foreach ($directory in @($MaterialDirectory, $ParticleDirectory)) {
        $resolved = [System.IO.Path]::GetFullPath($directory)
        if ((Split-Path -Leaf $resolved) -ne "swift_particle_menu") {
            throw "Refusing to clean unexpected Particle Text output directory: $resolved"
        }
    }

    $expectedMaterialFiles = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    for ($bank = 1; $bank -le $BankCount; $bank++) {
        [void]$expectedMaterialFiles.Add("${ResourceName}_glyphs_bank_${bank}.mks")
        [void]$expectedMaterialFiles.Add("${ResourceName}_glyphs_bank_${bank}.vtex")
    }
    foreach ($file in Get-ChildItem -LiteralPath $MaterialDirectory -File |
        Where-Object {
            $_.Name -eq "${ResourceName}_glyphs.mks" -or
            $_.Name -eq "${ResourceName}_glyphs.vtex" -or
            $_.Name -eq "${ResourceName}_anchor.png" -or
            $_.Name -eq "${ResourceName}_anchor.mks" -or
            $_.Name -eq "${ResourceName}_anchor.vtex" -or
            $_.Name -eq "${ResourceName}_segment_backdrop.png" -or
            $_.Name -eq "${ResourceName}_segment_backdrop.mks" -or
            $_.Name -eq "${ResourceName}_segment_backdrop.vtex" -or
            $_.Name -match "^$([regex]::Escape($ResourceName))_glyphs_bank_\d+\.(mks|vtex)$"
        }) {
        if (!$expectedMaterialFiles.Contains($file.Name)) {
            Remove-Item -LiteralPath $file.FullName -Force
        }
    }

    $expectedParticleFiles = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    for ($bank = 1; $bank -le $BankCount; $bank++) {
        [void]$expectedParticleFiles.Add("${ResourceName}_segment_bank_${bank}.vpcf")
    }
    for ($slot = 1; $slot -le $SlotCount; $slot++) {
        for ($bank = 1; $bank -le $BankCount; $bank++) {
            [void]$expectedParticleFiles.Add(
                "${ResourceName}_segment_slot_${slot}_bank_${bank}.vpcf")
        }
    }
    foreach ($file in Get-ChildItem -LiteralPath $ParticleDirectory -File |
        Where-Object {
            $_.Name -match "^$([regex]::Escape($ResourceName))_(slot_\d+_bank_\d+|segment_slot_\d+_bank_\d+|segment(?:_live)?_bank_\d+(?:_slot_\d+)?|segment_root|segment_bank_\d+)\.vpcf$"
        }) {
        if (!$expectedParticleFiles.Contains($file.Name)) {
            Remove-Item -LiteralPath $file.FullName -Force
        }
    }

    # Remove the older whole-text root if it survives from a v1 generation.
    $legacyTextRoot = Join-Path $ParticleDirectory "${ResourceName}_text_root.vpcf"
    if (Test-Path -LiteralPath $legacyTextRoot -PathType Leaf) {
        Remove-Item -LiteralPath $legacyTextRoot -Force
    }
}

function Get-PreviewGlyphPlacements {
    param(
        [string]$Text,
        [int]$MaxCharacters,
        [int]$SegmentCount,
        [string]$Alignment,
        [double]$AnchorX,
        [double]$CenterY,
        [double]$SegmentAdvancePixels
    )

    # Keep this placement codec in lockstep with ParticleGlyphAtlas.Encode()
    # and ResolveParticleTextSegmentLayout(). Runtime text uses 7 CP-backed
    # slots per segment and supports no more than 3 segments / 21 glyphs.
    $slotCount = 7
    $capacity = $SegmentCount * $slotCount
    if ($capacity -lt 1 -or $capacity -gt 21) {
        throw "Particle Text preview capacity must be between 1 and 21 glyphs."
    }
    if ($MaxCharacters -lt 1 -or $MaxCharacters -gt 21) {
        throw "Particle Text preview MaxCharacters must be between 1 and 21."
    }
    if ($Alignment -notin @("Left", "Center", "Right")) {
        throw "Particle Text preview Alignment must be Left, Center, or Right."
    }

    $visibleCapacity = [Math]::Min($MaxCharacters, $capacity)
    $inputRunes = @(ConvertTo-RuneStrings -Text $Text)
    $visibleRuneCount = [Math]::Min($inputRunes.Count, $visibleCapacity)
    if ($visibleRuneCount -eq 0) {
        return
    }

    # C# integer division floors this non-negative value. Preserve that exact
    # behavior so centered text with mismatched odd/even parity keeps the same
    # intentional half-slot bias as the runtime encoder.
    $start = switch ($Alignment) {
        "Left" { 0 }
        "Right" { $capacity - $visibleRuneCount }
        default {
            [int][Math]::Floor(($capacity - $visibleRuneCount) / 2.0)
        }
    }
    $slotAdvancePixels = $SegmentAdvancePixels / $slotCount

    for ($runeIndex = 0; $runeIndex -lt $visibleRuneCount; $runeIndex++) {
        $globalSlotIndex = $start + $runeIndex
        $segmentIndex = [int][Math]::Floor(
            $globalSlotIndex / [double]$slotCount)
        $slotIndex = $globalSlotIndex % $slotCount
        $alignedSegmentIndex = switch ($Alignment) {
            "Left" { [double]$segmentIndex }
            "Right" {
                [double]($segmentIndex - ($SegmentCount - 1))
            }
            default {
                [double]$segmentIndex - (($SegmentCount - 1) * 0.5)
            }
        }

        [pscustomobject][ordered]@{
            Rune = $inputRunes[$runeIndex]
            RuneIndex = $runeIndex
            GlobalSlotIndex = $globalSlotIndex
            SegmentIndex = $segmentIndex
            SlotIndex = $slotIndex
            CenterX = $AnchorX +
                ($alignedSegmentIndex * $SegmentAdvancePixels) +
                (($slotIndex - 3) * $slotAdvancePixels)
            CenterY = $CenterY
        }
    }
}

function New-Preview {
    param(
        [string]$PanelPath,
        [string]$BackdropPath,
        [object[]]$Rows,
        [object]$Geometry,
        [string]$FontFamily,
        [double]$FontSize,
        [System.Drawing.Color]$TextColor,
        [string]$Path
    )

    # Clone onto a 32-bit canvas before painting values. This preserves the
    # baked panel alpha when the source PNG is loaded through System.Drawing.
    $panelBitmap = [System.Drawing.Bitmap]::new($PanelPath)
    $bitmap = [System.Drawing.Bitmap]::new(
        $panelBitmap.Width,
        $panelBitmap.Height,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        # Draw backdrop layer first (behind panel text).
        if ($BackdropPath -and (Test-Path -LiteralPath $BackdropPath)) {
            $backdropBitmap = [System.Drawing.Bitmap]::new($BackdropPath)
            $graphics.DrawImageUnscaled($backdropBitmap, 0, 0)
            $backdropBitmap.Dispose()
        }
        $graphics.DrawImageUnscaled($panelBitmap, 0, 0)
        $graphics.TextRenderingHint =
            [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        # The preview is a raster stand-in for the particle sprites. Keep its
        # value type in step with TextScale. Do not apply the retired 1.28x
        # multiplier here: the current 0.36 TextScale was calibrated so a
        # 39px source glyph matches a 24px baked panel label in-game.
        $previewTextScale = $Geometry.TextScale /
            (0.58 * ($Geometry.FrameSize / 512.0))
        $font = [System.Drawing.Font]::new(
            $FontFamily,
            [single]($FontSize * $previewTextScale),
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $brush = [System.Drawing.SolidBrush]::new(
            $TextColor)
        try {
            # SegmentAdvance is stored in normalized 512px text space in the
            # manifest. Convert it back to the bitmap coordinate system before
            # resolving the seven fixed glyph slots.
            $segmentAdvancePixels = $Geometry.SegmentAdvance * 512.0
            for ($rowIndex = 0; $rowIndex -lt $Rows.Count; $rowIndex++) {
                $row = $Rows[$rowIndex]
                $placements = @(
                    Get-PreviewGlyphPlacements `
                        -Text ([string]$row.Sample) `
                        -MaxCharacters ([int]$row.MaxCharacters) `
                        -SegmentCount ([int]$row.SegmentCount) `
                        -Alignment ([string]$row.Alignment) `
                        -AnchorX ([double]$Geometry.ValueCenterX) `
                        -CenterY ([double]$Geometry.RowCentersY[$rowIndex]) `
                        -SegmentAdvancePixels $segmentAdvancePixels
                )
                foreach ($placement in $placements) {
                    # Glyph source PNGs are independently centered using the
                    # same MeasureString contract. Centering each Rune here
                    # mirrors their runtime sprite placement without applying
                    # GDI+ kerning to the complete sample string.
                    $glyphSize = $graphics.MeasureString(
                        [string]$placement.Rune,
                        $font)
                    $graphics.DrawString(
                        [string]$placement.Rune,
                        $font,
                        $brush,
                        [single]($placement.CenterX - ($glyphSize.Width * 0.5)),
                        [single]($placement.CenterY - ($glyphSize.Height * 0.5)))
                }
            }
        }
        finally {
            $brush.Dispose()
            $font.Dispose()
        }

        Save-BitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
        $panelBitmap.Dispose()
    }
}

if (!(Test-Path -LiteralPath $DefinitionPath)) {
    throw "Particle Text definition not found: $DefinitionPath"
}

$definition = Get-Content -Raw -LiteralPath $DefinitionPath | ConvertFrom-Json
$version = [int](Get-JsonValue $definition "Version" 2)
if ($version -ne 2) {
    throw "Unsupported Particle Text definition version: $version"
}

$resourceName = [string](Get-JsonValue $definition "ResourceName" "particle_text_runtime")
if ($resourceName -notmatch '^[a-z0-9_]+$') {
    throw "Particle Text ResourceName must match ^[a-z0-9_]+$."
}

$fontFamily = [string](Get-JsonValue $definition "FontFamily" "Microsoft YaHei UI")
$frameSize = [int](Get-JsonValue $definition "FrameSize" 64)
$fontSize = [double](Get-JsonValue $definition "FontSize" 39)
# GlyphSpacingFactor scales the inter-glyph advance.  1.0 (238 px) is
# calibrated for full-width CJK; 0.70–0.75 tightens the gap for
# narrow ASCII / digits without making CJK illegible.
$glyphSpacingFactor = [double](Get-JsonValue $definition "GlyphSpacingFactor" 0.75)
if ($glyphSpacingFactor -lt 0.3 -or $glyphSpacingFactor -gt 2.5) {
    throw "Particle Text GlyphSpacingFactor must be between 0.3 and 2.5."
}
$maximumSequences = [int](Get-JsonValue $definition "MaximumSequences" 64)
$slotCount = [int](Get-JsonValue $definition "SlotCount" 7)
$characterSetPreset = [string](
    Get-JsonValue $definition "CharacterSetPreset" "project-subset")
$glyphCorpusFiles = @(
    Get-JsonValue $definition "GlyphCorpusFiles" @())
$rawRows = @(Get-JsonValue $definition "Rows" @())
$layout = Get-JsonValue $definition "Layout" ([pscustomobject]@{})
$panel = Get-JsonValue $definition "Panel" ([pscustomobject]@{})

if ($frameSize -lt 64 -or $frameSize -gt 1024 -or
    ($frameSize -band ($frameSize - 1)) -ne 0) {
    throw "Particle Text FrameSize must be a power of two between 64 and 1024."
}
if ($fontSize -le 0 -or $fontSize -gt $frameSize) {
    throw "Particle Text FontSize must be greater than zero and no larger than FrameSize."
}
if ($maximumSequences -lt 2 -or $maximumSequences -gt 8192) {
    throw "Particle Text MaximumSequences must be between 2 and 8192 for the validated v2 pipeline."
}
if ($slotCount -ne 7) {
    throw "Particle Text v2 requires SlotCount=7 per internal segment because its CP codec exposes seven glyph components."
}
if ($rawRows.Count -lt 1 -or $rawRows.Count -gt 8) {
    throw "Particle Text Rows must contain between 1 and 8 developer-defined information rows."
}

$rowIds = [System.Collections.Generic.HashSet[string]]::new(
    [System.StringComparer]::OrdinalIgnoreCase)
$rows = [System.Collections.Generic.List[object]]::new()
for ($rowIndex = 0; $rowIndex -lt $rawRows.Count; $rowIndex++) {
    $rawRow = $rawRows[$rowIndex]
    $id = [string](Get-JsonValue $rawRow "Id" "")
    $label = [string](Get-JsonValue $rawRow "Label" "")
    $source = [string](Get-JsonValue $rawRow "Source" "custom")
    $dataKind = [string](Get-JsonValue $rawRow "DataKind" "text")
    $sample = [string](Get-JsonValue $rawRow "Sample" "")
    $labelFontSize = [int](Get-JsonValue $rawRow "LabelFontSize" 24)
    $labelAlignment = [string](Get-JsonValue $rawRow "LabelAlignment" "Left")
    $maxCharacters = [int](Get-JsonValue $rawRow "MaxCharacters" 7)
    $alignment = [string](Get-JsonValue $rawRow "Alignment" "Left")
    $extraGlyphs = [string](Get-JsonValue $rawRow "ExtraGlyphs" "")
    $defaultRefreshMode = switch ($source) {
        "player_speed" { "Poll" }
        "custom" { "Push" }
        default { "Once" }
    }
    $refreshMode = [string](Get-JsonValue $rawRow "RefreshMode" $defaultRefreshMode)
    $updateIntervalMs = [int](Get-JsonValue $rawRow "UpdateIntervalMs" 1000)

    if ($id -notmatch '^[A-Za-z][A-Za-z0-9._-]*$' -or !$rowIds.Add($id)) {
        throw "Particle Text row $($rowIndex + 1) has an invalid or duplicate Id '$id'."
    }
    if ([string]::IsNullOrWhiteSpace($label)) {
        throw "Particle Text row '$id' requires a non-empty Label."
    }
    if ($source -notin @("player_speed", "player_name", "steamid64", "literal", "custom")) {
        throw "Particle Text row '$id' has unsupported Source '$source'."
    }
    if ($dataKind -notin @("integer", "decimal", "steamid64", "text")) {
        throw "Particle Text row '$id' has unsupported DataKind '$dataKind'."
    }
    if ($labelFontSize -lt 14 -or $labelFontSize -gt 36) {
        throw "Particle Text row '$id' LabelFontSize must be between 14 and 36."
    }
    if ($labelAlignment -notin @("Left", "Center", "Right")) {
        throw "Particle Text row '$id' LabelAlignment must be Left, Center, or Right."
    }
    if ($maxCharacters -lt 1 -or $maxCharacters -gt 21) {
        throw "Particle Text row '$id' MaxCharacters must be between 1 and 21."
    }
    if ($alignment -notin @("Left", "Center", "Right")) {
        throw "Particle Text row '$id' Alignment must be Left, Center, or Right."
    }
    if ($refreshMode -notin @("Once", "Poll", "Push")) {
        throw "Particle Text row '$id' RefreshMode must be Once, Poll, or Push."
    }
    if ($updateIntervalMs -lt 50 -or $updateIntervalMs -gt 60000) {
        throw "Particle Text row '$id' UpdateIntervalMs must be between 50 and 60000."
    }

    $segmentCount = [int][Math]::Ceiling($maxCharacters / 7.0)
    $rows.Add([pscustomobject][ordered]@{
        Id = $id
        Label = $label.Trim()
        Source = $source
        DataKind = $dataKind
        Sample = $sample
        LabelFontSize = $labelFontSize
        LabelAlignment = $labelAlignment
        MaxCharacters = $maxCharacters
        SegmentCount = $segmentCount
        Alignment = $alignment
        ExtraGlyphs = $extraGlyphs
        RefreshMode = $refreshMode
        UpdateIntervalMs = $updateIntervalMs
    })
}

# Dynamic values are an atlas of one PNG per Unicode glyph.  Keep their ink
# color neutral across panel themes so a purely decorative theme switch does
# not invalidate a 3,000+ glyph library.  The static panel title/labels still
# use the selected theme palette; only the runtime value atlas is shared.
$dynamicGlyphTextColor = [System.Drawing.Color]::FromArgb(247, 250, 252)

if ($PreviewOnly) {
    # Studio edits frequently change only presentation. Avoid reading the full
    # corpus, validating coverage, or rebuilding glyph banks for that case.
    $panelTitle = [string](Get-JsonValue $panel "Title" "PARTICLE TEXT RUNTIME")
    $panelSubtitle = [string](Get-JsonValue $panel "Subtitle" "CONFIG + LIVE GLYPH SLOTS")
    $panelFooter = [string](Get-JsonValue $panel "Footer" "SETTEXT -> GLYPH SEQUENCE -> CP")
    $panelStylePreset = [string](Get-JsonValue $panel "StylePreset" "midnight-blue")
    $panelBackgroundOpacity = [double](Get-JsonValue $panel "BackgroundOpacity" 1.0)
    if ($panelBackgroundOpacity -lt 0 -or $panelBackgroundOpacity -gt 1) {
        throw "Particle Text Panel.BackgroundOpacity must be between 0 and 1."
    }
    $panelTitleFontSize = [int](Get-JsonValue $panel "TitleFontSize" 23)
    $panelSubtitleFontSize = [int](Get-JsonValue $panel "SubtitleFontSize" 15)
    $panelFooterFontSize = [int](Get-JsonValue $panel "FooterFontSize" 13)
    if ($panelTitleFontSize -lt 8 -or $panelTitleFontSize -gt 72) {
        throw "Particle Text Panel.TitleFontSize must be between 8 and 72."
    }
    if ($panelSubtitleFontSize -lt 8 -or $panelSubtitleFontSize -gt 72) {
        throw "Particle Text Panel.SubtitleFontSize must be between 8 and 72."
    }
    if ($panelFooterFontSize -lt 8 -or $panelFooterFontSize -gt 72) {
        throw "Particle Text Panel.FooterFontSize must be between 8 and 72."
    }
    $panelTitleColorValue = Get-JsonValue $panel "TitleColor" ""
    $panelSubtitleColorValue = Get-JsonValue $panel "SubtitleColor" ""
    $panelFooterColorValue = Get-JsonValue $panel "FooterColor" ""

    $palette = Get-ParticleTextPalette -StylePreset $panelStylePreset
    $geometry = Get-PanelGeometry -Rows @($rows) -FrameSize $frameSize
    New-Item -ItemType Directory -Force -Path $OutputDir, (Split-Path -Parent $PreviewPath) | Out-Null
    $panelPath = Join-Path $OutputDir "${resourceName}_panel.png"

    $panelBitmapParams = @{
        Title = $panelTitle
        Subtitle = $panelSubtitle
        Footer = $panelFooter
        FontFamily = $fontFamily
        Rows = @($rows)
        Geometry = $geometry
        Palette = $palette
        BackgroundOpacity = 0.0
        TextOnly = $true
        Path = $panelPath
        TitleFontSize = $panelTitleFontSize
        SubtitleFontSize = $panelSubtitleFontSize
        FooterFontSize = $panelFooterFontSize
    }
    if ($panelTitleColorValue) { $panelBitmapParams.TitleColor = ConvertTo-PTAssetColor -Value $panelTitleColorValue }
    if ($panelSubtitleColorValue) { $panelBitmapParams.SubtitleColor = ConvertTo-PTAssetColor -Value $panelSubtitleColorValue }
    if ($panelFooterColorValue) { $panelBitmapParams.FooterColor = ConvertTo-PTAssetColor -Value $panelFooterColorValue }
    New-PanelBitmap @panelBitmapParams
    $backdropPreviewPath = Join-Path $OutputDir "${resourceName}_panel_backdrop.png"
    $backdropPreviewOpacity = [double](Get-JsonValue $panel "BackdropOpacity" 0.55)
    New-PanelBackdrop `
        -Geometry $geometry `
        -Opacity $backdropPreviewOpacity `
        -Palette $palette `
        -Path $backdropPreviewPath
    New-Preview `
        -PanelPath $panelPath `
        -BackdropPath $backdropPreviewPath `
        -Rows @($rows) `
        -Geometry $geometry `
        -FontFamily $fontFamily `
        -FontSize $fontSize `
        -TextColor $dynamicGlyphTextColor `
        -Path $PreviewPath
    Write-Host "Generated Particle Text preview only; glyph banks and VPCF were not touched."
    exit 0
}

$blankGlyph = Get-SingleRune `
    -Text ([string](Get-JsonValue $definition "BlankGlyph" " ")) `
    -PropertyName "BlankGlyph"
$fallbackGlyph = Get-SingleRune `
    -Text ([string](Get-JsonValue $definition "FallbackGlyph" "?")) `
    -PropertyName "FallbackGlyph"
if ($blankGlyph -eq $fallbackGlyph) {
    throw "Particle Text BlankGlyph and FallbackGlyph must be different."
}

$definitionDir = Split-Path -Parent (
    [System.IO.Path]::GetFullPath($DefinitionPath))

$glyphs = [System.Collections.Generic.List[string]]::new()
$seen = [System.Collections.Generic.HashSet[string]]::new(
    [System.StringComparer]::Ordinal)
$preservedSequenceCount = 0

# The manifest is the sequence contract between server-side text encoding and
# the client texture sheets. Preserve it verbatim when it exists: new glyphs
# may only append. This intentionally replaces the former "hot bank" reorder
# optimization; a small bank-locality gain is not worth remapping live text.
if (Test-Path -LiteralPath $ManifestPath -PathType Leaf) {
    try {
        $previousManifest = Get-Content -Raw -LiteralPath $ManifestPath |
            ConvertFrom-Json -Depth 100
        if ($previousManifest.ResourceName -eq $resourceName -and
            @($previousManifest.Glyphs).Count -gt 0) {
            $previousGlyphs = @($previousManifest.Glyphs | Sort-Object Sequence)
            foreach ($entry in $previousGlyphs) {
                $glyph = Get-SingleRune -Text ([string]$entry.Text) -PropertyName "existing manifest glyph"
                if (!$seen.Add($glyph)) {
                    throw "Existing manifest contains duplicate glyph '$glyph'."
                }
                $glyphs.Add($glyph)
            }
            if ($glyphs.Count -lt 2 -or $glyphs[0] -ne $blankGlyph -or $glyphs[1] -ne $fallbackGlyph) {
                throw "Existing manifest does not match the configured BlankGlyph/FallbackGlyph contract."
            }
            $preservedSequenceCount = $glyphs.Count
        }
    }
    catch {
        throw "Cannot preserve the existing Particle Text sequence contract in '$ManifestPath': $($_.Exception.Message)"
    }
}

if ($glyphs.Count -eq 0) {
    foreach ($glyph in @($blankGlyph, $fallbackGlyph)) {
        if ($seen.Add($glyph)) {
            $glyphs.Add($glyph)
        }
    }
}

# On a first build these configured and sample glyphs occupy the earliest
# banks. On later builds they are appended only if genuinely new, so adding a
# row cannot renumber an existing glyph.
$configuredGlyphText = [string](Get-JsonValue $definition "Glyphs" "")
foreach ($glyph in @(ConvertTo-RuneStrings -Text $configuredGlyphText)) {
    if ($glyph -notin @("`r", "`n") -and $seen.Add($glyph)) {
        $glyphs.Add($glyph)
    }
}

foreach ($row in $rows) {
    foreach ($rowText in @([string]$row.Sample, [string]$row.ExtraGlyphs)) {
        foreach ($glyph in @(ConvertTo-RuneStrings -Text $rowText)) {
            if ($glyph -notin @("`r", "`n") -and $seen.Add($glyph)) {
                $glyphs.Add($glyph)
            }
        }
    }
}

$corpusStatus = [System.Collections.Generic.List[object]]::new()
foreach ($corpusFile in $glyphCorpusFiles) {
    $relativeCorpusFile = [string]$corpusFile
    if ([string]::IsNullOrWhiteSpace($relativeCorpusFile)) {
        continue
    }
    $corpusPath = [System.IO.Path]::GetFullPath(
        (Join-Path $definitionDir $relativeCorpusFile))
    if (!(Test-Path -LiteralPath $corpusPath -PathType Leaf)) {
        # Try local fallback if the external repo isn't cloned alongside.
        $localFallback = [System.IO.Path]::GetFullPath(
            (Join-Path $PSScriptRoot "..\tools\charset" (Split-Path -Leaf $relativeCorpusFile)))
        if (Test-Path -LiteralPath $localFallback -PathType Leaf) {
            $corpusPath = $localFallback
        } else {
            throw "Particle Text glyph corpus file was not found: $corpusPath`nClone https://github.com/wy-luke/All-Chinese-Character-Set alongside this repo, or ensure tools/charset/ contains the required files."
        }
    }

    $glyphCountBeforeCorpus = $glyphs.Count
    $corpusText = Get-Content -Raw -LiteralPath $corpusPath
    foreach ($glyph in @(ConvertTo-RuneStrings -Text $corpusText)) {
        if ($glyph -notin @("`r", "`n") -and $seen.Add($glyph)) {
            $glyphs.Add($glyph)
        }
    }
    $corpusStatus.Add([ordered]@{
        File = $relativeCorpusFile
        Sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $corpusPath).Hash
        AddedGlyphs = $glyphs.Count - $glyphCountBeforeCorpus
    })
}

if ($glyphs.Count -gt $maximumSequences) {
    throw "Particle Text requires $($glyphs.Count) sequences, exceeding MaximumSequences=$maximumSequences. Use a smaller project-specific glyph subset."
}

if ($preservedSequenceCount -gt 0) {
    Write-Host "Particle Text sequence contract: preserved $preservedSequenceCount existing glyph sequence(s); appended $($glyphs.Count - $preservedSequenceCount)."
}
# Large animation tables are disproportionately expensive in the HUD sprite
# renderer even when only a handful of particles are visible. Micro-banks keep
# the active sequence table small without requiring one VPCF per Unicode glyph.
$sequenceBankSize = 64
$sequenceBankCount = [int][Math]::Ceiling($glyphs.Count / [double]$sequenceBankSize)

$coverageFile = [string](Get-JsonValue $definition "CoverageFile" "")
$coverageStatus = [ordered]@{
    File = $coverageFile
    Available = $false
    Sha256 = ""
    CheckedCjkGlyphs = 0
    MissingReferenceGlyphs = @()
}
if (![string]::IsNullOrWhiteSpace($coverageFile)) {
    $coveragePath = [System.IO.Path]::GetFullPath(
        (Join-Path $definitionDir $coverageFile))
    if (Test-Path -LiteralPath $coveragePath) {
        $coverageText = (Get-Content -Raw -LiteralPath $coveragePath).Replace("`r", "").Replace("`n", "")
        $coverageSet = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::Ordinal)
        foreach ($glyph in @(ConvertTo-RuneStrings -Text $coverageText)) {
            [void]$coverageSet.Add($glyph)
        }

        $missing = [System.Collections.Generic.List[string]]::new()
        foreach ($glyph in $glyphs) {
            $value = Get-RuneValue -Glyph $glyph
            if (Test-IsCjkRune -Value $value) {
                $coverageStatus.CheckedCjkGlyphs++
                if (!$coverageSet.Contains($glyph)) {
                    $missing.Add($glyph)
                }
            }
        }
        if ($missing.Count -gt 0) {
            $coverageStatus.MissingReferenceGlyphs = @($missing)
            Write-Warning (
                "Particle Text CJK glyphs are not listed in the optional " +
                "coverage reference '$coverageFile': $($missing -join ''). " +
                "Generation continues because glyph corpus files and " +
                "developer-supplied extra characters are authoritative.")
        }

        $coverageStatus.Available = $true
        $coverageStatus.Sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $coveragePath).Hash
        Write-Host (
            "Particle Text coverage: {0} CJK glyphs validated against {1}." -f
            $coverageStatus.CheckedCjkGlyphs,
            $coverageFile)
    }
    else {
        Write-Warning (
            "Optional Particle Text coverage file was not found: {0}. " +
            "Generation continues with the explicit project glyph subset." -f
            $coveragePath)
    }
}

$panelTitle = [string](Get-JsonValue $panel "Title" "PARTICLE TEXT RUNTIME")
$panelSubtitle = [string](Get-JsonValue $panel "Subtitle" "CONFIG + LIVE GLYPH SLOTS")
$panelFooter = [string](Get-JsonValue $panel "Footer" "SETTEXT -> GLYPH SEQUENCE -> CP")
$panelStylePreset = [string](Get-JsonValue $panel "StylePreset" "midnight-blue")
$panelBackgroundOpacity = [double](Get-JsonValue $panel "BackgroundOpacity" 1.0)
if ($panelBackgroundOpacity -lt 0 -or $panelBackgroundOpacity -gt 1) {
    throw "Particle Text Panel.BackgroundOpacity must be between 0 and 1."
}
$panelTitleFontSize = [int](Get-JsonValue $panel "TitleFontSize" 23)
$panelSubtitleFontSize = [int](Get-JsonValue $panel "SubtitleFontSize" 15)
$panelFooterFontSize = [int](Get-JsonValue $panel "FooterFontSize" 13)
if ($panelTitleFontSize -lt 8 -or $panelTitleFontSize -gt 72) {
    throw "Particle Text Panel.TitleFontSize must be between 8 and 72."
}
if ($panelSubtitleFontSize -lt 8 -or $panelSubtitleFontSize -gt 72) {
    throw "Particle Text Panel.SubtitleFontSize must be between 8 and 72."
}
if ($panelFooterFontSize -lt 8 -or $panelFooterFontSize -gt 72) {
    throw "Particle Text Panel.FooterFontSize must be between 8 and 72."
}
$panelTitleColorValue = Get-JsonValue $panel "TitleColor" ""
$panelSubtitleColorValue = Get-JsonValue $panel "SubtitleColor" ""
$panelFooterColorValue = Get-JsonValue $panel "FooterColor" ""
$palette = Get-ParticleTextPalette -StylePreset $panelStylePreset
$layoutX = [double](Get-JsonValue $layout "X" 0.0)
$layoutY = [double](Get-JsonValue $layout "Y" 0.0)
$layoutScale = [double](Get-JsonValue $layout "Scale" 0.45)
if ($layoutX -lt -5 -or $layoutX -gt 5 -or
    $layoutY -lt -5 -or $layoutY -gt 5 -or
    $layoutScale -lt 0.05 -or $layoutScale -gt 2) {
    throw "Particle Text Layout values are outside the validated runtime ranges."
}

New-Item -ItemType Directory -Force -Path $OutputDir, $ParticleDir | Out-Null
$geometry = Get-PanelGeometry `
    -Rows @($rows) `
    -FrameSize $frameSize

# Static chrome is one transparent text sprite, not a background panel. This
# avoids spreading fixed CJK labels over dozens of glyph-bank entities while
# live values remain independently updatable CP-backed glyph segments.
$panelPath = Join-Path $OutputDir "${resourceName}_panel.png"
$panelBitmapParams = @{
    Title = $panelTitle
    Subtitle = $panelSubtitle
    Footer = $panelFooter
    FontFamily = $fontFamily
    Rows = @($rows)
    Geometry = $geometry
    Palette = $palette
    BackgroundOpacity = 0.0
    TextOnly = $true
    Path = $panelPath
    TitleFontSize = $panelTitleFontSize
    SubtitleFontSize = $panelSubtitleFontSize
    FooterFontSize = $panelFooterFontSize
}
if ($panelTitleColorValue) { $panelBitmapParams.TitleColor = ConvertTo-PTAssetColor -Value $panelTitleColorValue }
if ($panelSubtitleColorValue) { $panelBitmapParams.SubtitleColor = ConvertTo-PTAssetColor -Value $panelSubtitleColorValue }
if ($panelFooterColorValue) { $panelBitmapParams.FooterColor = ConvertTo-PTAssetColor -Value $panelFooterColorValue }
New-PanelBitmap @panelBitmapParams
New-TextureDefinition `
    -TextureName "${resourceName}_panel" `
    -Path (Join-Path $OutputDir "${resourceName}_panel.vtex")
New-SingleFrameSequence `
    -FrameName "${resourceName}_panel.png" `
    -Path (Join-Path $OutputDir "${resourceName}_panel.mks")

# Dark semi-transparent backdrop for visibility against bright maps.
$backdropOpacity = [double](Get-JsonValue $panel "BackdropOpacity" 0.55)
$backdropPath = Join-Path $OutputDir "${resourceName}_panel_backdrop.png"
New-PanelBackdrop `
    -Geometry $geometry `
    -Opacity $backdropOpacity `
    -Palette $palette `
    -Path $backdropPath
New-TextureDefinition `
    -TextureName "${resourceName}_panel_backdrop" `
    -Path (Join-Path $OutputDir "${resourceName}_panel_backdrop.vtex")
New-SingleFrameSequence `
    -FrameName "${resourceName}_panel_backdrop.png" `
    -Path (Join-Path $OutputDir "${resourceName}_panel_backdrop.mks")

Remove-StaleGlyphBitmaps `
    -Directory $OutputDir `
    -ResourceName $resourceName `
    -KeepCount $glyphs.Count
Remove-StaleParticleTextBankAssets `
    -MaterialDirectory $OutputDir `
    -ParticleDirectory $ParticleDir `
    -ResourceName $resourceName `
    -SlotCount $slotCount `
    -BankCount $sequenceBankCount

$glyphCacheDirectory = Join-Path $definitionDir "build\glyph-cache"
$glyphCachePath = Join-Path $glyphCacheDirectory "${resourceName}.sha256"
$glyphCodePoints = @(
    foreach ($glyph in $glyphs) {
        (Get-RuneValue -Glyph $glyph).ToString(
            "X",
            [System.Globalization.CultureInfo]::InvariantCulture)
    }
) -join ","
$glyphCacheInput = @(
    "schema=3",
    "output=$([System.IO.Path]::GetFullPath($OutputDir))",
    "font=$fontFamily",
    "frame=$frameSize",
    "fontSize=$($fontSize.ToString([System.Globalization.CultureInfo]::InvariantCulture))",
    "color=$($dynamicGlyphTextColor.ToArgb())",
    "blank=$blankGlyph",
    "glyphs=$glyphCodePoints"
) -join "`n"
$glyphCacheHash = Get-Sha256Text -Text $glyphCacheInput
$reuseGlyphBitmaps =
    (Test-Path -LiteralPath $glyphCachePath -PathType Leaf) -and
    ((Get-Content -Raw -LiteralPath $glyphCachePath).Trim() -eq $glyphCacheHash)
if ($reuseGlyphBitmaps) {
    for ($sequence = 0; $sequence -lt $glyphs.Count; $sequence++) {
        $glyphPath = Join-Path $OutputDir (
            "{0}_glyph_{1:D3}.png" -f $resourceName, $sequence)
        if (!(Test-Path -LiteralPath $glyphPath -PathType Leaf)) {
            $reuseGlyphBitmaps = $false
            break
        }
    }
}

if ($reuseGlyphBitmaps) {
    Write-Host "Particle Text glyph cache: reused $($glyphs.Count) rendered PNG frames."
}
else {
    for ($sequence = 0; $sequence -lt $glyphs.Count; $sequence++) {
        New-GlyphBitmap `
            -Glyph $glyphs[$sequence] `
            -BlankGlyph $blankGlyph `
            -FontFamily $fontFamily `
            -FrameSize $frameSize `
            -FontSize $fontSize `
            -TextColor $dynamicGlyphTextColor `
            -Path (Join-Path $OutputDir ("{0}_glyph_{1:D3}.png" -f $resourceName, $sequence))
    }
    Save-TextFileIfChanged `
        -Content ($glyphCacheHash + [Environment]::NewLine) `
        -Path $glyphCachePath
}
for ($bankIndex = 0; $bankIndex -lt $sequenceBankCount; $bankIndex++) {
    $bankNumber = $bankIndex + 1
    $bankGlobalStart = $bankIndex * $sequenceBankSize
    $bankGlyphCount = [Math]::Min(
        $sequenceBankSize,
        $glyphs.Count - $bankGlobalStart)
    New-TextureDefinition `
        -TextureName "${resourceName}_glyphs_bank_${bankNumber}" `
        -Path (Join-Path $OutputDir "${resourceName}_glyphs_bank_${bankNumber}.vtex")
    New-GlyphSequenceBankSheet `
        -ResourceName $resourceName `
        -GlobalStart $bankGlobalStart `
        -GlyphCount $bankGlyphCount `
        -Path (Join-Path $OutputDir "${resourceName}_glyphs_bank_${bankNumber}.mks")

    for ($slotIndex = 0; $slotIndex -lt $slotCount; $slotIndex++) {
        # Slot offsets are in text-space, matching the CP33 coordinates sent
        # by the established panel and segment render paths.
        $slotXOffset = ($slotIndex - (($slotCount - 1) * 0.5)) *
            ($geometry.SegmentAdvance / $slotCount / $geometry.TextScale)
        New-SegmentBankParticle `
            -ResourceName $resourceName `
            -SlotIndex $slotIndex `
            -BankNumber $bankNumber `
            -BankGlobalStart $bankGlobalStart `
            -BankGlyphCount $bankGlyphCount `
            -SlotXOffset $slotXOffset `
            -Path (Join-Path $ParticleDir (
                "{0}_segment_slot_{1}_bank_{2}.vpcf" -f
                $resourceName,
                ($slotIndex + 1),
                $bankNumber))
    }
}
for ($bankNumber = 1; $bankNumber -le $sequenceBankCount; $bankNumber++) {
    New-SegmentBankRootParticle `
        -ResourceName $resourceName `
        -SlotCount $slotCount `
        -BankNumber $bankNumber `
        -Path (Join-Path $ParticleDir (
            "{0}_segment_bank_{1}.vpcf" -f $resourceName, $bankNumber))
}
New-PanelRootParticle `
    -ResourceName $resourceName `
    -Path (Join-Path $ParticleDir "${resourceName}_root.vpcf")
$manifestGlyphs = @(
    for ($sequence = 0; $sequence -lt $glyphs.Count; $sequence++) {
        $value = Get-RuneValue -Glyph $glyphs[$sequence]
        [ordered]@{
            Sequence = $sequence
            Bank = [int][Math]::Floor($sequence / [double]$sequenceBankSize)
            BankSequence = $sequence % $sequenceBankSize
            Text = $glyphs[$sequence]
            CodePoint = "U+{0:X4}" -f $value
        }
    }
)

# Pre-build a rune→sequence lookup so static texts can be pre-encoded.
$glyphSequenceByRune = @{}
for ($seq = 0; $seq -lt $glyphs.Count; $seq++) {
    $glyphSequenceByRune[$glyphs[$seq]] = $seq
}

function Get-EncodedStaticTextSequences {
    param(
        [string[]]$Runes,
        [string]$Alignment,
        [int]$SegmentCount,
        [int]$BlankSequence = 0,
        [int]$FallbackSequence = 1
    )
    $allSegments = [System.Collections.Generic.List[int[]]]::new()
    for ($seg = 0; $seg -lt $SegmentCount; $seg++) {
        $startIdx = $seg * 7
        $segRunes = [System.Collections.Generic.List[string]]::new()
        for ($i = 0; $i -lt 7; $i++) {
            $idx = $startIdx + $i
            if ($idx -lt $Runes.Count) {
                $segRunes.Add($Runes[$idx])
            }
        }
        $seqs = @($BlankSequence) * 7
        $glyphCount = $segRunes.Count
        $start = switch ($Alignment) {
            "Left" { 0 }
            "Right" { 7 - $glyphCount }
            default { [int][Math]::Floor((7 - $glyphCount) / 2.0) }
        }
        for ($i = 0; $i -lt $glyphCount; $i++) {
            $seqs[$start + $i] = if ($glyphSequenceByRune.ContainsKey($segRunes[$i])) {
                $glyphSequenceByRune[$segRunes[$i]]
            } else {
                $FallbackSequence
            }
        }
        $allSegments.Add($seqs)
    }
    return ,$allSegments.ToArray()
}

# Build static text entries for pure glyph-segment rendering.
# Each title / subtitle / label / footer becomes one or more 7-glyph
# segments positioned at the same coordinates the legacy panel bitmap
# would have used.
$segmentPixelWidth = $geometry.SegmentAdvance * 512.0
$labelSegmentCenterXPixel = $geometry.LabelLeft + ($segmentPixelWidth / 2.0)
$panelCenterXPixel = $geometry.PanelLeft + ($geometry.PanelWidth / 2.0)

function Add-ManifestStaticText {
    param(
        [string]$Text,
        [string]$Alignment,
        [double]$PixelX,
        [double]$PixelY
    )
    $runes = @(ConvertTo-RuneStrings -Text $Text)
    $maxChars = $runes.Count
    if ($maxChars -eq 0) { return }
    # The runtime encoder supports at most 21 glyphs per row / static text
    # (3 segments × 7 control-point slots).  Clamp and warn here so that the
    # generated manifest never violates ParticleGlyphAtlas.Load() validation.
    $effectiveMaxChars = [Math]::Min($maxChars, 21)
    if ($maxChars -gt 21) {
        Write-Warning (
            ("Static text '{0}' has {1} glyphs and will be truncated to {2} " +
             "characters at runtime. Trim the text in Menu Studio.") -f
            $Text, $maxChars, $effectiveMaxChars)
    }
    $segCount = [int][Math]::Ceiling($effectiveMaxChars / 7.0)
    $encoded = Get-EncodedStaticTextSequences `
        -Runes $runes `
        -Alignment $Alignment `
        -SegmentCount $segCount
    [ordered]@{
        Text = $Text
        Alignment = $Alignment
        MaxCharacters = $effectiveMaxChars
        SegmentCount = $segCount
        X = [double](($PixelX - 512.0) / 512.0)
        Y = [double]((512.0 - $PixelY) / 512.0)
        EncodedSequences = @($encoded | ForEach-Object { ,$_ })
    }
}

$manifestStaticTexts = [System.Collections.Generic.List[object]]::new()

# Title – centered at panel top
$titleEntry = Add-ManifestStaticText `
    -Text $panelTitle `
    -Alignment "Center" `
    -PixelX $panelCenterXPixel `
    -PixelY ($geometry.PanelTop + 24)
if ($titleEntry) { $manifestStaticTexts.Add($titleEntry) }

# Subtitle – centered below title
$subtitleEntry = Add-ManifestStaticText `
    -Text $panelSubtitle `
    -Alignment "Center" `
    -PixelX $panelCenterXPixel `
    -PixelY ($geometry.PanelTop + 61)
if ($subtitleEntry) { $manifestStaticTexts.Add($subtitleEntry) }

# Row labels – positioned at the label column, each at its row centre
for ($rowIndex = 0; $rowIndex -lt $rows.Count; $rowIndex++) {
    $row = $rows[$rowIndex]
    $labelEntry = Add-ManifestStaticText `
        -Text $row.Label `
        -Alignment $row.LabelAlignment `
        -PixelX $labelSegmentCenterXPixel `
        -PixelY $geometry.RowCentersY[$rowIndex]
    if ($labelEntry) { $manifestStaticTexts.Add($labelEntry) }
}

# Footer – centered at panel bottom
$footerEntry = Add-ManifestStaticText `
    -Text $panelFooter `
    -Alignment "Center" `
    -PixelX $panelCenterXPixel `
    -PixelY ($geometry.PanelTop + $geometry.PanelHeight - $geometry.FooterHeight + 15)
if ($footerEntry) { $manifestStaticTexts.Add($footerEntry) }

$manifest = [ordered]@{
    Version = 2
    ResourceName = $resourceName
    SlotCount = $slotCount
    BlankSequence = 0
    FallbackSequence = 1
    SequenceBankSize = $sequenceBankSize
    SequenceBankCount = $sequenceBankCount
    StylePreset = $panelStylePreset
    BackgroundOpacity = $panelBackgroundOpacity
    CharacterSetPreset = $characterSetPreset
    X = $layoutX
    Y = $layoutY
    Scale = $layoutScale
    TextScale = $geometry.TextScale
    SegmentAdvance = $geometry.SegmentAdvance
    Rows = @(
        for ($rowIndex = 0; $rowIndex -lt $rows.Count; $rowIndex++) {
            $row = $rows[$rowIndex]
            [ordered]@{
                Id = $row.Id
                Label = $row.Label
                Source = $row.Source
                DataKind = $row.DataKind
                Sample = $row.Sample
                LabelFontSize = $row.LabelFontSize
                LabelAlignment = $row.LabelAlignment
                MaxCharacters = $row.MaxCharacters
                SegmentCount = $row.SegmentCount
                Alignment = $row.Alignment
                RefreshMode = $row.RefreshMode
                UpdateIntervalMs = $row.UpdateIntervalMs
                X = ($geometry.ValueCenterX - 512.0) / 512.0
                Y = (512.0 - $geometry.RowCentersY[$rowIndex]) / 512.0
            }
        }
    )
    StaticTexts = @($manifestStaticTexts)
    Coverage = $coverageStatus
    Corpora = @($corpusStatus)
    Glyphs = $manifestGlyphs
}
$manifestJson = $manifest | ConvertTo-Json -Depth 8
Save-TextFileIfChanged `
    -Content ($manifestJson + [Environment]::NewLine) `
    -Path $ManifestPath

New-Preview `
    -PanelPath $panelPath `
    -BackdropPath $backdropPath `
    -Rows @($rows) `
    -Geometry $geometry `
    -FontFamily $fontFamily `
    -FontSize $fontSize `
    -TextColor $dynamicGlyphTextColor `
    -Path $PreviewPath

Write-Host (
    "Generated Particle Text UI '{0}': {1} glyph sequences in {2} banks, {3} live rows + {4} static labels, {5} logical stable segments, font {6} {7}px." -f
    $resourceName,
    $glyphs.Count,
    $sequenceBankCount,
    $rows.Count,
    $manifestStaticTexts.Count,
    (($rows | Measure-Object -Property SegmentCount -Sum).Sum +
        ($manifestStaticTexts | ForEach-Object { $_.SegmentCount } | Measure-Object -Sum).Sum),
    $fontFamily,
    $fontSize)
Write-Host "Particle Text manifest: $ManifestPath"
