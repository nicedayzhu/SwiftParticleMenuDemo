param(
    [string]$OutputDir = (Join-Path $PSScriptRoot "..\resources_src\materials\swift_particle_menu"),
    [string]$NativeDotTexturePath = (Join-Path $PSScriptRoot "assets\bluedots_large.png"),
    [string]$ConfigPath = (Join-Path $PSScriptRoot "..\menu_config.json"),
    [string]$PreviewDir = (Join-Path $PSScriptRoot "..\build\previews")
)

$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwsh) {
        throw "PowerShell 7+ (pwsh) is required for stable menu asset generation."
    }

    & $pwsh.Source `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -File $PSCommandPath `
        -OutputDir $OutputDir `
        -NativeDotTexturePath $NativeDotTexturePath `
        -ConfigPath $ConfigPath `
        -PreviewDir $PreviewDir
    exit $LASTEXITCODE
}

Add-Type -AssemblyName System.Drawing

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

function Get-JsonValue {
    param(
        [object]$Object,
        [string]$Name,
        [object]$Default
    )

    if ($null -eq $Object) {
        return $Default
    }

    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) {
        return $Default
    }

    return $property.Value
}

function ConvertTo-MenuColor {
    param(
        [object]$Value,
        [System.Drawing.Color]$Default
    )

    if ($Value -is [System.Drawing.Color]) {
        return $Value
    }

    if ($Value -is [string] -and $Value.StartsWith("#")) {
        $hex = $Value.Substring(1)
        if ($hex.Length -eq 6) {
            $r = [Convert]::ToInt32($hex.Substring(0, 2), 16)
            $g = [Convert]::ToInt32($hex.Substring(2, 2), 16)
            $b = [Convert]::ToInt32($hex.Substring(4, 2), 16)
            return [System.Drawing.Color]::FromArgb(255, $r, $g, $b)
        }

        if ($hex.Length -eq 8) {
            $a = [Convert]::ToInt32($hex.Substring(0, 2), 16)
            $r = [Convert]::ToInt32($hex.Substring(2, 2), 16)
            $g = [Convert]::ToInt32($hex.Substring(4, 2), 16)
            $b = [Convert]::ToInt32($hex.Substring(6, 2), 16)
            return [System.Drawing.Color]::FromArgb($a, $r, $g, $b)
        }
    }

    return $Default
}

function ConvertTo-MenuFloat {
    param(
        [object]$Value,
        [double]$Default
    )

    if ($null -eq $Value) {
        return $Default
    }

    return [Convert]::ToDouble($Value, [System.Globalization.CultureInfo]::InvariantCulture)
}

function ConvertTo-MenuInt {
    param(
        [object]$Value,
        [int]$Default
    )

    if ($null -eq $Value) {
        return $Default
    }

    return [Convert]::ToInt32($Value, [System.Globalization.CultureInfo]::InvariantCulture)
}

function Read-MenuConfig {
    param([string]$Path)

    if (!(Test-Path -LiteralPath $Path)) {
        throw "Menu config not found: $Path"
    }

    $raw = Get-Content -Raw -LiteralPath $Path
    return $raw | ConvertFrom-Json
}

$menuConfig = Read-MenuConfig -Path $ConfigPath
$menuTitle = [string](Get-JsonValue $menuConfig "title" "SWIFT MENU")
$menuEyebrow = [string](Get-JsonValue $menuConfig "eyebrow" "SERVER MENU")
$menuCloseGlyph = [string](Get-JsonValue $menuConfig "closeGlyph" "X")
$menuHint = [string](Get-JsonValue $menuConfig "hint" "SELECT AN ACTION")
$menuFooter = [string](Get-JsonValue $menuConfig "footer" "SWIFT MENU")
$style = Get-JsonValue $menuConfig "style" ([pscustomobject]@{})
$dotOpacity = ConvertTo-MenuFloat (Get-JsonValue $style "backgroundTextureOpacity" 0.0) 0.0
$dotTileSize = ConvertTo-MenuInt (Get-JsonValue $style "backgroundTextureTileSize" 576) 576
$dotTint = ConvertTo-MenuColor `
    (Get-JsonValue $style "backgroundTextureTint" "#D6D0C4") `
    ([System.Drawing.Color]::FromArgb(255, 214, 208, 196))
$panelTopAlpha = ConvertTo-MenuInt (Get-JsonValue $style "panelTopAlpha" 248) 248
$panelBottomAlpha = ConvertTo-MenuInt (Get-JsonValue $style "panelBottomAlpha" 245) 245
$panelTopColor = ConvertTo-MenuColor `
    (Get-JsonValue $style "panelTopColor" "#343532") `
    ([System.Drawing.Color]::FromArgb(255, 52, 53, 50))
$panelBottomColor = ConvertTo-MenuColor `
    (Get-JsonValue $style "panelBottomColor" "#282927") `
    ([System.Drawing.Color]::FromArgb(255, 40, 41, 39))
$panelShadowAlpha = ConvertTo-MenuInt (Get-JsonValue $style "panelShadowAlpha" 0) 0
$panelLeftAccentWidth = ConvertTo-MenuInt (Get-JsonValue $style "panelLeftAccentWidth" 5) 5
$rowBackgroundAlpha = ConvertTo-MenuInt (Get-JsonValue $style "rowBackgroundAlpha" 30) 30
$rowBackgroundColor = ConvertTo-MenuColor `
    (Get-JsonValue $style "rowBackgroundColor" "#F1EEE7") `
    ([System.Drawing.Color]::FromArgb(255, 241, 238, 231))
$tabs = @(Get-JsonValue $menuConfig "tabs" @())
if ($tabs.Count -eq 0) {
    $tabs = @(
        [pscustomobject]@{ label = "ALL"; active = $true },
        [pscustomobject]@{ label = "PLAYER"; active = $false },
        [pscustomobject]@{ label = "WEAPONS"; active = $false },
        [pscustomobject]@{ label = "MAPS"; active = $false },
        [pscustomobject]@{ label = "DYNAMIC"; active = $false }
    )
}

$rawItems = @(Get-JsonValue $menuConfig "items" @())
if ($rawItems.Count -ne 6) {
    throw "This demo plugin currently expects exactly 6 menu items; config '$ConfigPath' has $($rawItems.Count)."
}

$defaultAccent = [System.Drawing.Color]::FromArgb(255, 228, 174, 57)
$items = for ($i = 0; $i -lt $rawItems.Count; $i++) {
    $rawItem = $rawItems[$i]
    [pscustomobject]@{
        Number = [string](Get-JsonValue $rawItem "number" (($i + 1).ToString()))
        Title = [string](Get-JsonValue $rawItem "title" ("Item {0}" -f ($i + 1)))
        Subtitle = [string](Get-JsonValue $rawItem "subtitle" "")
        Accent = ConvertTo-MenuColor (Get-JsonValue $rawItem "accent" "#E4AE39") $defaultAccent
    }
}

function Draw-MenuTabs {
    param(
        [System.Drawing.Graphics]$Graphics,
        [object[]]$Tabs,
        [System.Drawing.Font]$Font,
        [System.Drawing.Brush]$ActiveTextBrush,
        [System.Drawing.Brush]$InactiveTextBrush,
        [float]$X,
        [float]$Y,
        [float]$Height
    )

    $cursorX = $X
    foreach ($tab in $Tabs) {
        $label = [string](Get-JsonValue $tab "label" "")
        if ([string]::IsNullOrWhiteSpace($label)) {
            continue
        }

        $isActive = [bool](Get-JsonValue $tab "active" $false)
        $size = $Graphics.MeasureString($label, $Font)
        $width = [Math]::Max(54.0, [Math]::Ceiling($size.Width) + 28.0)

        if ($isActive) {
            $activeTabRect = [System.Drawing.RectangleF]::new($cursorX, $Y, $width, $Height)
            $activeTabBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(30, 228, 174, 57))
            $Graphics.FillRectangle($activeTabBrush, $activeTabRect)
            $activeTabBrush.Dispose()

            $activeTabPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(102, 228, 174, 57), 1)
            $Graphics.DrawRectangle($activeTabPen, $activeTabRect.X, $activeTabRect.Y, $activeTabRect.Width, $activeTabRect.Height)
            $activeTabPen.Dispose()

            $activeTabUnderline = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(224, 238, 187, 73), 2)
            $Graphics.DrawLine($activeTabUnderline, $activeTabRect.X + 1, $activeTabRect.Bottom - 1, $activeTabRect.Right - 1, $activeTabRect.Bottom - 1)
            $activeTabUnderline.Dispose()
        }

        $textX = $cursorX + (($width - $size.Width) / 2)
        $textBrush = if ($isActive) { $ActiveTextBrush } else { $InactiveTextBrush }
        $Graphics.DrawString($label, $Font, $textBrush, $textX, $Y + 7)
        $cursorX += $width + 12
    }
}

function New-MenuItemBitmap {
    param(
        [string]$Number,
        [string]$Title,
        [string]$Subtitle,
        [System.Drawing.Color]$Accent,
        [string]$Path
    )

    $width = 512
    $height = 512
    $cardHeight = 128
    $cardY = [int](($height - $cardHeight) / 2)
    $bitmap = [System.Drawing.Bitmap]::new($width, $height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $rect = [System.Drawing.RectangleF]::new(8, $cardY + 8, $width - 16, $cardHeight - 16)
    $shapePath = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $radius = 18
    $shapePath.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
    $shapePath.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
    $shapePath.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
    $shapePath.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
    $shapePath.CloseFigure()

    $bgTop = [System.Drawing.Color]::FromArgb(226, 28, 34, 39)
    $bgBottom = [System.Drawing.Color]::FromArgb(218, 13, 17, 22)
    $brush = [System.Drawing.Drawing2D.LinearGradientBrush]::new($rect, $bgTop, $bgBottom, 90)
    $graphics.FillPath($brush, $shapePath)
    $brush.Dispose()

    $borderPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(154, 78, 90, 101), 2)
    $borderPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
    $graphics.DrawPath($borderPen, $shapePath)
    $borderPen.Dispose()

    $dividerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(84, 134, 144, 154), 1)
    $graphics.DrawLine($dividerPen, 98, $cardY + 18, 98, $cardY + 110)
    $dividerPen.Dispose()

    $barBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(230, $Accent))
    $graphics.FillRectangle($barBrush, 19, $cardY + 28, 6, 72)
    $barBrush.Dispose()

    $numFont = [System.Drawing.Font]::new("Consolas", 34, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $titleFont = [System.Drawing.Font]::new("Segoe UI Semibold", 29, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $subFont = [System.Drawing.Font]::new("Segoe UI", 17, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $numBrush = [System.Drawing.SolidBrush]::new($Accent)
    $titleBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 242, 247, 252))
    $subBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(210, 162, 174, 190))

    $graphics.DrawString($Number, $numFont, $numBrush, 47, $cardY + 39)
    $graphics.DrawString($Title, $titleFont, $titleBrush, 116, $cardY + 31)
    $graphics.DrawString($Subtitle, $subFont, $subBrush, 118, $cardY + 73)

    $numFont.Dispose()
    $titleFont.Dispose()
    $subFont.Dispose()
    $numBrush.Dispose()
    $titleBrush.Dispose()
    $subBrush.Dispose()
    $shapePath.Dispose()

    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-HighlightBitmap {
    param([string]$Path)

    # One centered mask is repositioned by the renderer. Row positions are
    # derived from this same 1024px canvas in Set-MenuHighlightParticleBehavior.
    $width = 1024
    $height = 1024
    $rowX = 118
    $rowWidth = 788
    $rowHeight = 82
    $rowY = ($height - $rowHeight) / 2
    $bitmap = [System.Drawing.Bitmap]::new($width, $height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $rect = [System.Drawing.RectangleF]::new($rowX, $rowY, $rowWidth, $rowHeight)
    $shapePath = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $radius = 8
    $shapePath.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
    $shapePath.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
    $shapePath.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
    $shapePath.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
    $shapePath.CloseFigure()

    # Flat fill matches menu_panel and avoids a visible midpoint seam after
    # sprite-sheet packing and DXT compression.
    $fillBrush = [System.Drawing.SolidBrush]::new(
        [System.Drawing.Color]::FromArgb(58, 228, 174, 57))
    $graphics.FillPath($fillBrush, $shapePath)
    $fillBrush.Dispose()

    $innerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(232, 238, 187, 73), 3)
    $innerPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
    $graphics.DrawPath($innerPen, $shapePath)
    $innerPen.Dispose()

    $edgePen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(190, 255, 239, 194), 1)
    $edgePen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
    $graphics.DrawPath($edgePen, $shapePath)
    $edgePen.Dispose()

    $topLightPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(128, 255, 247, 220), 1)
    $graphics.DrawLine($topLightPen, $rect.X + 8, $rect.Y + 3, $rect.Right - 8, $rect.Y + 3)
    $topLightPen.Dispose()

    $shapePath.Dispose()
    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-MenuCursorBitmap {
    param([string]$Path)

    # A single centered pointer. CP33.z and CP34.z provide continuous renderer
    # offsets, so mouse movement does not create or switch particle children.
    $bitmap = [System.Drawing.Bitmap]::new(1024, 1024, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.Clear([System.Drawing.Color]::Transparent)

    # The particle position is the interaction hotspot. Keep the arrow tip at
    # the texture center so visual hover and server-side hit testing agree.
    $pointer = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $pointer.AddPolygon([System.Drawing.PointF[]]@(
        [System.Drawing.PointF]::new(512, 512),
        [System.Drawing.PointF]::new(512, 590),
        [System.Drawing.PointF]::new(532, 570),
        [System.Drawing.PointF]::new(550, 606),
        [System.Drawing.PointF]::new(568, 597),
        [System.Drawing.PointF]::new(550, 562),
        [System.Drawing.PointF]::new(578, 562)
    ))
    $pointer.CloseFigure()

    $shadowMatrix = [System.Drawing.Drawing2D.Matrix]::new()
    $shadowMatrix.Translate(5, 6)
    $shadowPointer = $pointer.Clone()
    $shadowPointer.Transform($shadowMatrix)
    $shadowBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(118, 0, 0, 0))
    $graphics.FillPath($shadowBrush, $shadowPointer)

    $outlinePen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(250, 20, 20, 18), 7)
    $outlinePen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $graphics.DrawPath($outlinePen, $pointer)

    $pointerBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
        [System.Drawing.RectangleF]::new(512, 512, 66, 94),
        [System.Drawing.Color]::FromArgb(255, 250, 253, 255),
        [System.Drawing.Color]::FromArgb(255, 216, 212, 204),
        90)
    $graphics.FillPath($pointerBrush, $pointer)

    $innerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(220, 228, 174, 57), 2)
    $innerPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $graphics.DrawPath($innerPen, $pointer)

    $innerPen.Dispose()
    $pointerBrush.Dispose()
    $outlinePen.Dispose()
    $shadowBrush.Dispose()
    $shadowPointer.Dispose()
    $shadowMatrix.Dispose()
    $pointer.Dispose()
    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-HeaderBitmap {
    param([string]$Path)

    $width = 512
    $height = 512
    $panelHeight = 164
    $panelY = [int](($height - $panelHeight) / 2)
    $bitmap = [System.Drawing.Bitmap]::new($width, $height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $rect = [System.Drawing.RectangleF]::new(8, $panelY + 8, $width - 16, $panelHeight - 16)
    $shapePath = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $radius = 10
    $shapePath.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
    $shapePath.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
    $shapePath.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
    $shapePath.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
    $shapePath.CloseFigure()

    $bgBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
        $rect,
        [System.Drawing.Color]::FromArgb(246, 58, 59, 57),
        [System.Drawing.Color]::FromArgb(242, 40, 41, 39),
        90)
    $graphics.FillPath($bgBrush, $shapePath)
    $bgBrush.Dispose()

    $borderPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(92, 216, 210, 198), 2)
    $borderPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
    $graphics.DrawPath($borderPen, $shapePath)
    $borderPen.Dispose()

    $goldBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 228, 174, 57))
    $graphics.FillRectangle($goldBrush, 12, $panelY + 8, 4, $panelHeight - 16)

    $titleFont = [System.Drawing.Font]::new("Segoe UI Semibold", 30, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $subFont = [System.Drawing.Font]::new("Segoe UI Semibold", 12, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $tabFont = [System.Drawing.Font]::new("Segoe UI Semibold", 13, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $statusFont = [System.Drawing.Font]::new("Segoe UI", 14, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $titleBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 243, 246, 251))
    $mutedBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(220, 190, 186, 176))
    $tabBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 238, 187, 73))
    $dimTabBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(186, 222, 218, 209))

    $graphics.DrawString("Swift Particle Menu", $titleFont, $titleBrush, 36, $panelY + 22)
    $graphics.DrawString("SERVER MENU", $subFont, $goldBrush, 38, $panelY + 59)

    $dividerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(150, 228, 174, 57), 1)
    $graphics.DrawLine($dividerPen, 36, $panelY + 82, 462, $panelY + 82)
    $dividerPen.Dispose()

    $activeTabRect = [System.Drawing.RectangleF]::new(36, $panelY + 94, 44, 26)
    $activeTabBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(30, 228, 174, 57))
    $graphics.FillRectangle($activeTabBrush, $activeTabRect)
    $activeTabBrush.Dispose()
    $activeTabPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(102, 228, 174, 57), 1)
    $graphics.DrawRectangle($activeTabPen, $activeTabRect.X, $activeTabRect.Y, $activeTabRect.Width, $activeTabRect.Height)
    $activeTabPen.Dispose()

    $graphics.DrawString("All", $tabFont, $tabBrush, 46, $panelY + 99)
    $graphics.DrawString("Player", $tabFont, $dimTabBrush, 92, $panelY + 99)
    $graphics.DrawString("Weapons", $tabFont, $dimTabBrush, 154, $panelY + 99)
    $graphics.DrawString("Maps", $tabFont, $dimTabBrush, 242, $panelY + 99)
    $graphics.DrawString("Dynamic", $tabFont, $dimTabBrush, 302, $panelY + 99)
    $graphics.DrawString("W/S highlight  E select  R close", $statusFont, $mutedBrush, 38, $panelY + 132)

    $goldBrush.Dispose()
    $titleFont.Dispose()
    $subFont.Dispose()
    $tabFont.Dispose()
    $statusFont.Dispose()
    $titleBrush.Dispose()
    $mutedBrush.Dispose()
    $tabBrush.Dispose()
    $dimTabBrush.Dispose()
    $shapePath.Dispose()

    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-MenuPanelBitmap {
    param(
        [int]$SelectedIndex,
        [string]$Path
    )

    $width = 1024
    $height = 1024
    $bitmap = [System.Drawing.Bitmap]::new($width, $height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $panel = [System.Drawing.RectangleF]::new(64, 36, 896, 940)
    $panelPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $panelRadius = 12
    $panelPath.AddArc($panel.X, $panel.Y, $panelRadius, $panelRadius, 180, 90)
    $panelPath.AddArc($panel.Right - $panelRadius, $panel.Y, $panelRadius, $panelRadius, 270, 90)
    $panelPath.AddArc($panel.Right - $panelRadius, $panel.Bottom - $panelRadius, $panelRadius, $panelRadius, 0, 90)
    $panelPath.AddArc($panel.X, $panel.Bottom - $panelRadius, $panelRadius, $panelRadius, 90, 90)
    $panelPath.CloseFigure()

    $panelBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
        $panel,
        [System.Drawing.Color]::FromArgb(248, 58, 59, 57),
        [System.Drawing.Color]::FromArgb(245, 40, 41, 39),
        90)
    $graphics.FillPath($panelBrush, $panelPath)
    $panelBrush.Dispose()

    $borderPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(92, 216, 210, 198), 2)
    $borderPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
    $graphics.DrawPath($borderPen, $panelPath)
    $borderPen.Dispose()

    $gold = [System.Drawing.Color]::FromArgb(255, 228, 174, 57)
    $interactionGold = [System.Drawing.Color]::FromArgb(255, 238, 187, 73)
    $goldBrush = [System.Drawing.SolidBrush]::new($gold)
    $graphics.FillRectangle($goldBrush, 64, 36, 5, 940)

    $titleFont = [System.Drawing.Font]::new("Segoe UI Semibold", 44, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $subFont = [System.Drawing.Font]::new("Segoe UI Semibold", 16, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $tabFont = [System.Drawing.Font]::new("Segoe UI Semibold", 18, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $statusFont = [System.Drawing.Font]::new("Segoe UI", 18, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $numFont = [System.Drawing.Font]::new("Consolas", 40, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $rowTitleFont = [System.Drawing.Font]::new("Segoe UI Semibold", 36, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    $rowSubFont = [System.Drawing.Font]::new("Segoe UI", 19, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $footerFont = [System.Drawing.Font]::new("Segoe UI", 15, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)

    $titleBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 243, 246, 251))
    $mutedBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(220, 190, 186, 176))
    $dimBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(176, 222, 218, 209))
    $interactionBrush = [System.Drawing.SolidBrush]::new($interactionGold)

    $graphics.DrawString("Swift Particle Menu", $titleFont, $titleBrush, 112, 70)
    $graphics.DrawString("SERVER MENU", $subFont, $goldBrush, 114, 124)
    $graphics.DrawString("x", $titleFont, $mutedBrush, 884, 70)

    $dividerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(150, 228, 174, 57), 1)
    $graphics.DrawLine($dividerPen, 112, 164, 912, 164)
    $dividerPen.Dispose()

    $activeTabRect = [System.Drawing.RectangleF]::new(112, 188, 60, 32)
    $activeTabBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(30, 228, 174, 57))
    $graphics.FillRectangle($activeTabBrush, $activeTabRect)
    $activeTabBrush.Dispose()
    $activeTabPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(102, 228, 174, 57), 1)
    $graphics.DrawRectangle($activeTabPen, $activeTabRect.X, $activeTabRect.Y, $activeTabRect.Width, $activeTabRect.Height)
    $activeTabPen.Dispose()

    $graphics.DrawString("All", $tabFont, $interactionBrush, 128, 194)
    $graphics.DrawString("Player", $tabFont, $dimBrush, 196, 194)
    $graphics.DrawString("Weapons", $tabFont, $dimBrush, 294, 194)
    $graphics.DrawString("Maps", $tabFont, $dimBrush, 430, 194)
    $graphics.DrawString("Dynamic", $tabFont, $dimBrush, 522, 194)
    $graphics.DrawString("1-6 select  W/S highlight  E select  R close", $statusFont, $mutedBrush, 114, 238)

    $rowX = 112
    $rowY = 286
    $rowWidth = 800
    $rowHeight = 94
    $separatorPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(24, 255, 255, 255), 1)

    for ($i = 0; $i -lt $items.Count; $i++) {
        $item = $items[$i]
        $currentY = $rowY + ($i * $rowHeight)
        $rowRect = [System.Drawing.RectangleF]::new($rowX, $currentY, $rowWidth, $rowHeight)

        if ($i -eq $SelectedIndex) {
            $highlightBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
                $rowRect,
                [System.Drawing.Color]::FromArgb(72, 228, 174, 57),
                [System.Drawing.Color]::FromArgb(34, 228, 174, 57),
                90)
            $graphics.FillRectangle($highlightBrush, $rowRect)
            $highlightBrush.Dispose()
            $highlightPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(224, 238, 187, 73), 2)
            $highlightPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
            $graphics.DrawRectangle($highlightPen, $rowRect.X, $rowRect.Y, $rowRect.Width, $rowRect.Height)
            $highlightPen.Dispose()
        }
        else {
            $rowBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(30, 241, 238, 231))
            $graphics.FillRectangle($rowBrush, $rowRect)
            $rowBrush.Dispose()
        }

        $graphics.DrawLine($separatorPen, $rowX, $currentY + $rowHeight, $rowX + $rowWidth, $currentY + $rowHeight)

        $keyBackBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(50, 0, 0, 0))
        $graphics.FillRectangle($keyBackBrush, $rowX, $currentY, 104, $rowHeight)
        $keyBackBrush.Dispose()

        $accentBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(230, $item.Accent))
        $graphics.FillRectangle($accentBrush, $rowX, $currentY + 16, 6, $rowHeight - 32)
        $graphics.DrawString($item.Number, $numFont, $accentBrush, $rowX + 50, $currentY + 25)
        $accentBrush.Dispose()

        $graphics.DrawString($item.Title, $rowTitleFont, $titleBrush, $rowX + 148, $currentY + 18)
        $graphics.DrawString($item.Subtitle, $rowSubFont, $mutedBrush, $rowX + 151, $currentY + 59)
    }

    $separatorPen.Dispose()

    $footerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(70, 228, 174, 57), 1)
    $graphics.DrawLine($footerPen, 112, 874, 912, 874)
    $footerPen.Dispose()
    $graphics.DrawString("Swift Menu crafted with particle materials", $footerFont, $dimBrush, 356, 910)

    $goldBrush.Dispose()
    $titleFont.Dispose()
    $subFont.Dispose()
    $tabFont.Dispose()
    $statusFont.Dispose()
    $numFont.Dispose()
    $rowTitleFont.Dispose()
    $rowSubFont.Dispose()
    $footerFont.Dispose()
    $titleBrush.Dispose()
    $mutedBrush.Dispose()
    $dimBrush.Dispose()
    $interactionBrush.Dispose()
    $panelPath.Dispose()

    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-CompositeMenuLayerBitmap {
    param(
        [ValidateSet("Shell", "Item")]
        [string]$Layer,
        [int]$ItemIndex = -1,
        [bool]$Selected = $false,
        [string]$Path
    )

    $width = 1024
    $height = 1024
    $bitmap = [System.Drawing.Bitmap]::new($width, $height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $panel = [System.Drawing.RectangleF]::new(68, 48, 888, 928)
    $rowX = 118
    $rowY = 318
    $rowWidth = 788
    $rowHeight = 82
    $rowGap = 8

    $gold = [System.Drawing.Color]::FromArgb(255, 228, 174, 57)
    $interactionGold = [System.Drawing.Color]::FromArgb(255, 238, 187, 73)
    $titleBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 243, 246, 251))
    $mutedBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(220, 190, 186, 176))
    $dimBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(176, 222, 218, 209))

    if ($Layer -eq "Shell") {
        $shadowRect = [System.Drawing.RectangleF]::new(52, 56, 920, 928)
        if ($panelShadowAlpha -gt 0) {
            $shadowPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
            $shadowRadius = 18
            $shadowPath.AddArc($shadowRect.X, $shadowRect.Y, $shadowRadius, $shadowRadius, 180, 90)
            $shadowPath.AddArc($shadowRect.Right - $shadowRadius, $shadowRect.Y, $shadowRadius, $shadowRadius, 270, 90)
            $shadowPath.AddArc($shadowRect.Right - $shadowRadius, $shadowRect.Bottom - $shadowRadius, $shadowRadius, $shadowRadius, 0, 90)
            $shadowPath.AddArc($shadowRect.X, $shadowRect.Bottom - $shadowRadius, $shadowRadius, $shadowRadius, 90, 90)
            $shadowPath.CloseFigure()
            $shadowBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb($panelShadowAlpha, 0, 0, 0))
            $graphics.FillPath($shadowBrush, $shadowPath)
            $shadowBrush.Dispose()
            $shadowPath.Dispose()
        }

        $panelPath = [System.Drawing.Drawing2D.GraphicsPath]::new()
        $panelRadius = 8
        $panelPath.AddArc($panel.X, $panel.Y, $panelRadius, $panelRadius, 180, 90)
        $panelPath.AddArc($panel.Right - $panelRadius, $panel.Y, $panelRadius, $panelRadius, 270, 90)
        $panelPath.AddArc($panel.Right - $panelRadius, $panel.Bottom - $panelRadius, $panelRadius, $panelRadius, 0, 90)
        $panelPath.AddArc($panel.X, $panel.Bottom - $panelRadius, $panelRadius, $panelRadius, 90, 90)
        $panelPath.CloseFigure()

        # Match menu_panel's continuous gunmetal surface. Keep it flat so the
        # modular shell remains clean after VTEX/DXT compression.
        $panelBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb($panelTopAlpha, $panelTopColor))
        $graphics.FillPath($panelBrush, $panelPath)
        $panelBrush.Dispose()

        if ($dotOpacity -gt 0 -and (Test-Path -LiteralPath $NativeDotTexturePath)) {
            $dotTexture = [System.Drawing.Image]::FromFile($NativeDotTexturePath)
            $dotAttributes = [System.Drawing.Imaging.ImageAttributes]::new()
            $dotColorMatrix = [System.Drawing.Imaging.ColorMatrix]::new()
            $dotColorMatrix.Matrix00 = [single]($dotTint.R / 255.0)
            $dotColorMatrix.Matrix11 = [single]($dotTint.G / 255.0)
            $dotColorMatrix.Matrix22 = [single]($dotTint.B / 255.0)
            $dotColorMatrix.Matrix33 = [single]$dotOpacity
            $dotAttributes.SetColorMatrix($dotColorMatrix)

            $graphics.SetClip($panelPath)
            for ($dotY = [int]$panel.Y; $dotY -lt $panel.Bottom; $dotY += $dotTileSize) {
                for ($dotX = [int]$panel.X; $dotX -lt $panel.Right; $dotX += $dotTileSize) {
                    $dotDestination = [System.Drawing.Rectangle]::new($dotX, $dotY, $dotTileSize, $dotTileSize)
                    $graphics.DrawImage(
                        $dotTexture,
                        $dotDestination,
                        0,
                        0,
                        $dotTexture.Width,
                        $dotTexture.Height,
                        [System.Drawing.GraphicsUnit]::Pixel,
                        $dotAttributes)
                }
            }
            $graphics.ResetClip()

            $dotAttributes.Dispose()
            $dotTexture.Dispose()
        }

        $borderPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(92, 216, 210, 198), 2)
        $borderPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
        $graphics.DrawPath($borderPen, $panelPath)
        $borderPen.Dispose()

        $goldBrush = [System.Drawing.SolidBrush]::new($gold)
        $interactionBrush = [System.Drawing.SolidBrush]::new($interactionGold)
        if ($panelLeftAccentWidth -gt 0) {
            $graphics.FillRectangle($goldBrush, $panel.X, $panel.Y, $panelLeftAccentWidth, $panel.Height)
        }

        $titleFont = [System.Drawing.Font]::new("Segoe UI Semibold", 44, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $subFont = [System.Drawing.Font]::new("Segoe UI Semibold", 16, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $tabFont = [System.Drawing.Font]::new("Segoe UI Semibold", 18, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $statusFont = [System.Drawing.Font]::new("Segoe UI", 18, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $footerFont = [System.Drawing.Font]::new("Segoe UI", 15, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)

        $graphics.DrawString($menuTitle, $titleFont, $titleBrush, 118, 82)
        $graphics.DrawString($menuEyebrow, $subFont, $goldBrush, 120, 142)
        $graphics.DrawString($menuCloseGlyph, $titleFont, $mutedBrush, 872, 82)

        $dividerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(196, 228, 174, 57), 1)
        $graphics.DrawLine($dividerPen, 118, 184, 906, 184)
        $dividerPen.Dispose()

        Draw-MenuTabs `
            -Graphics $graphics `
            -Tabs $tabs `
            -Font $tabFont `
            -ActiveTextBrush $interactionBrush `
            -InactiveTextBrush $dimBrush `
            -X 118 `
            -Y 207 `
            -Height 34
        $graphics.DrawString($menuHint, $statusFont, $mutedBrush, 120, 270)

        $footerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(70, 228, 174, 57), 1)
        $graphics.DrawLine($footerPen, 118, 880, 906, 880)
        $footerPen.Dispose()
        $footerSize = $graphics.MeasureString($menuFooter, $footerFont)
        $graphics.DrawString($menuFooter, $footerFont, $dimBrush, 512 - ($footerSize.Width / 2), 916)

        $goldBrush.Dispose()
        $interactionBrush.Dispose()
        $titleFont.Dispose()
        $subFont.Dispose()
        $tabFont.Dispose()
        $statusFont.Dispose()
        $footerFont.Dispose()
        $panelPath.Dispose()
    }
    elseif ($ItemIndex -ge 0 -and $ItemIndex -lt $items.Count) {
        $item = $items[$ItemIndex]
        $currentY = $rowY + ($ItemIndex * ($rowHeight + $rowGap))
        $rowRect = [System.Drawing.RectangleF]::new($rowX, $currentY, $rowWidth, $rowHeight)

        # The row card belongs to its item child, not the shell. This keeps the
        # VPCF composition genuinely modular and prevents the shell layer from
        # leaving six baked row outlines during particle teardown.
        # A long translucent RGB+alpha gradient becomes visibly quantized into
        # vertical bands after sprite-sheet packing and DXT5 compression. Keep
        # idle cards flat; highlight is a separate particle layer.
        $rowBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb($rowBackgroundAlpha, $rowBackgroundColor))
        $graphics.FillRectangle($rowBrush, $rowRect)
        $rowBrush.Dispose()

        $separatorPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(34, 255, 255, 255), 1)
        $graphics.DrawLine($separatorPen, $rowRect.X, $rowRect.Bottom - 1, $rowRect.Right, $rowRect.Bottom - 1)
        $separatorPen.Dispose()

        $keyBackBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(50, 0, 0, 0))
        $graphics.FillRectangle($keyBackBrush, $rowX, $currentY, 72, $rowHeight)
        $keyBackBrush.Dispose()

        if ($Selected) {
            $highlightBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
                $rowRect,
                [System.Drawing.Color]::FromArgb(76, $item.Accent),
                [System.Drawing.Color]::FromArgb(34, $item.Accent),
                90)
            $graphics.FillRectangle($highlightBrush, $rowRect)
            $highlightBrush.Dispose()
            $highlightPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(205, $item.Accent), 2)
            $highlightPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
            $graphics.DrawRectangle($highlightPen, $rowRect.X, $rowRect.Y, $rowRect.Width, $rowRect.Height)
            $highlightPen.Dispose()
        }

        $numFont = [System.Drawing.Font]::new("Consolas", 36, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $rowTitleFont = [System.Drawing.Font]::new("Segoe UI Semibold", 32, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $rowSubFont = [System.Drawing.Font]::new("Segoe UI", 18, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $accentAlpha = if ($Selected) { 255 } else { 218 }
        $accentBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb($accentAlpha, $item.Accent))

        $graphics.FillRectangle($accentBrush, $rowX, $currentY + 10, 5, $rowHeight - 20)
        $graphics.DrawString($item.Number, $numFont, $accentBrush, $rowX + 27, $currentY + 19)
        $graphics.DrawString($item.Title, $rowTitleFont, $titleBrush, $rowX + 96, $currentY + 7)
        $graphics.DrawString($item.Subtitle, $rowSubFont, $mutedBrush, $rowX + 98, $currentY + 47)

        $accentBrush.Dispose()
        $numFont.Dispose()
        $rowTitleFont.Dispose()
        $rowSubFont.Dispose()
    }

    $titleBrush.Dispose()
    $mutedBrush.Dispose()
    $dimBrush.Dispose()
    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-CompositeMenuPreview {
    param(
        [int]$SelectedIndex,
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(1024, 1024, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.Clear([System.Drawing.Color]::Transparent)
    $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver

    $shell = [System.Drawing.Image]::FromFile((Join-Path $OutputDir "menu_shell.png"))
    $graphics.DrawImageUnscaled($shell, 0, 0)
    $shell.Dispose()

    if ($SelectedIndex -ge 0 -and $SelectedIndex -lt $items.Count) {
        $highlight = [System.Drawing.Image]::FromFile(
            (Join-Path $OutputDir "menu_highlight.png"))
        $destination = [System.Drawing.Rectangle]::new(118, 318 + ($SelectedIndex * 90), 788, 82)
        $source = [System.Drawing.Rectangle]::new(118, 471, 788, 82)
        $graphics.DrawImage(
            $highlight,
            $destination,
            $source,
            [System.Drawing.GraphicsUnit]::Pixel)
        $highlight.Dispose()
    }

    for ($i = 0; $i -lt $items.Count; $i++) {
        $textureName = "menu_item_{0}_idle.png" -f ($i + 1)
        $layer = [System.Drawing.Image]::FromFile((Join-Path $OutputDir $textureName))
        $graphics.DrawImageUnscaled($layer, 0, 0)
        $layer.Dispose()
    }

    $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $graphics.Dispose()
    $bitmap.Dispose()
}

function Set-MenuPanelFrameControlPoint {
    param([string]$Content)

    $pattern = '(m_nControlPoint = )32(\s+m_nScalarAttribute = 3\s+m_nVectorAttribute = 6\s+m_nVectorComponent = )0(.*?m_nOutputField = 38)'
    $regex = [regex]::new($pattern, [System.Text.RegularExpressions.RegexOptions]::Singleline)
    return $regex.Replace($Content, '${1}34${2}1${3}', 1)
}

function Remove-MenuTextureFrameOperator {
    param([string]$Content)

    $operatorPattern = '(?s)\t\t\{\s*_class = "C_OP_SetFloat"(?:(?!\t\t\{\s*_class = "C_OP_SetFloat").)*?m_nOutputField = 38\s*\},'
    $operatorRegex = [regex]::new($operatorPattern)
    $match = $operatorRegex.Match($Content)
    if (!$match.Success) {
        throw "Could not find the texture-frame operator."
    }

    return $Content.Remove($match.Index, $match.Length)
}

function Set-MenuHighlightParticleBehavior {
    param(
        [string]$Content,
        [double]$Alpha
    )

    $updated = $Content
    $operatorPattern = '(?s)\t\t\{\s*_class = "C_OP_SetFloat"(?:(?!\t\t\{\s*_class = "C_OP_SetFloat").)*?m_nOutputField = 38\s*\},'
    $operatorRegex = [regex]::new($operatorPattern)
    $match = $operatorRegex.Match($updated)
    if (!$match.Success) {
        throw "Could not find the template texture-frame operator for the highlight particle."
    }

    $alphaText = $Alpha.ToString("0.000000", [System.Globalization.CultureInfo]::InvariantCulture)
    $visibilityOperator = @"
		{
			_class = "C_OP_SetFloat"
			m_InputValue =
			{
				m_nType = "PF_TYPE_CONTROL_POINT_COMPONENT"
				m_nMapType = "PF_MAP_TYPE_NOTCHED"
				m_nControlPoint = 34
				m_nVectorComponent = 1
				m_flInput0 = 0.000000
				m_flInput1 = 6.000000
				m_flOutput0 = 0.000000
				m_flOutput1 = $alphaText
				m_flNotchedRangeMin = 0.500000
				m_flNotchedRangeMax = 6.500000
				m_flNotchedOutputOutside = 0.000000
				m_flNotchedOutputInside = $alphaText
			}
			m_nOutputField = 7
			m_nSetMethod = "PARTICLE_SET_SCALE_CURRENT_VALUE"
		},
"@
    $updated = $updated.Substring(0, $match.Index) + $visibilityOperator.TrimEnd("`r", "`n") + $updated.Substring($match.Index + $match.Length)

    # CenterYOffset uses normalized half-canvas units. The shared texture grid
    # has row centers at 359 + N*90 on a 1024px canvas. Positive renderer Y is
    # upward, hence: panelY - (textureY - 512) / 512.
    $canvasHalf = 512.0
    $panelY = 0.10
    $firstRowCenterY = 359.0
    $lastRowCenterY = $firstRowCenterY + (($items.Count - 1) * 90.0)
    $firstRendererY = $panelY - (($firstRowCenterY - $canvasHalf) / $canvasHalf)
    $lastRendererY = $panelY - (($lastRowCenterY - $canvasHalf) / $canvasHalf)
    $firstRendererYText = $firstRendererY.ToString("0.000000", [System.Globalization.CultureInfo]::InvariantCulture)
    $lastRendererYText = $lastRendererY.ToString("0.000000", [System.Globalization.CultureInfo]::InvariantCulture)

    $centerYPattern = '(?s)(\t\t\tm_flCenterYOffset =\s*\{.*?)(\t\t\t\})'
    $centerYRegex = [regex]::new($centerYPattern)
    $centerYMatch = $centerYRegex.Match($updated)
    if (!$centerYMatch.Success) {
        throw "Could not find the highlight renderer Y-offset input."
    }

    $centerY = $centerYMatch.Value
    $centerY = [regex]::Replace($centerY, 'm_nMapType = "[^"]+"', 'm_nMapType = "PF_MAP_TYPE_REMAP"', 1)
    $centerY = [regex]::Replace($centerY, 'm_nControlPoint = \d+', 'm_nControlPoint = 34', 1)
    $centerY = [regex]::Replace($centerY, 'm_nVectorComponent = \d+', 'm_nVectorComponent = 1', 1)
    $centerY = [regex]::Replace($centerY, 'm_flInput0 = [-0-9.]+', 'm_flInput0 = 1.000000', 1)
    $centerY = [regex]::Replace($centerY, 'm_flInput1 = [-0-9.]+', ('m_flInput1 = {0}.000000' -f $items.Count), 1)
    $centerY = [regex]::Replace($centerY, 'm_flOutput0 = [-0-9.]+', ('m_flOutput0 = {0}' -f $firstRendererYText), 1)
    $centerY = [regex]::Replace($centerY, 'm_flOutput1 = [-0-9.]+', ('m_flOutput1 = {0}' -f $lastRendererYText), 1)
    $updated = $updated.Substring(0, $centerYMatch.Index) + $centerY + $updated.Substring($centerYMatch.Index + $centerYMatch.Length)

    return $updated
}

function Set-MenuCursorParticleBehavior {
    param([string]$Content)

    # The cursor is always one live child while the menu exists. CP17 controls
    # lifecycle alpha; CP33.z and CP34.z control continuous X/Y movement.
    $updated = Remove-MenuTextureFrameOperator -Content $Content

    $centerXPattern = '(?s)(\t\t\tm_flCenterXOffset =\s*\{.*?)(\t\t\t\})'
    $centerXRegex = [regex]::new($centerXPattern)
    $centerXMatch = $centerXRegex.Match($updated)
    if (!$centerXMatch.Success) {
        throw "Could not find the cursor renderer X-offset input."
    }

    $centerX = $centerXMatch.Value
    $centerX = [regex]::Replace($centerX, 'm_nVectorComponent = 0', 'm_nVectorComponent = 2', 1)
    $updated = $updated.Substring(0, $centerXMatch.Index) + $centerX + $updated.Substring($centerXMatch.Index + $centerXMatch.Length)

    $centerYPattern = '(?s)(\t\t\tm_flCenterYOffset =\s*\{.*?)(\t\t\t\})'
    $centerYRegex = [regex]::new($centerYPattern)
    $centerYMatch = $centerYRegex.Match($updated)
    if (!$centerYMatch.Success) {
        throw "Could not find the cursor renderer Y-offset input."
    }

    $centerY = $centerYMatch.Value
    $centerY = [regex]::Replace($centerY, 'm_nControlPoint = \d+', 'm_nControlPoint = 34', 1)
    $centerY = [regex]::Replace($centerY, 'm_nVectorComponent = \d+', 'm_nVectorComponent = 2', 1)
    $updated = $updated.Substring(0, $centerYMatch.Index) + $centerY + $updated.Substring($centerYMatch.Index + $centerYMatch.Length)

    return $updated
}

function New-MenuRootParticleDefinition {
    param([string]$Path)

    $particleRoot = Split-Path -Parent $Path
    $shellPath = Join-Path $particleRoot "menu_shell.vpcf"
    if (!(Test-Path -LiteralPath $shellPath)) {
        throw "Menu shell particle must exist before creating the root: $shellPath"
    }

    $content = [System.IO.File]::ReadAllText($shellPath)

    $children = [System.Text.StringBuilder]::new()
    [void]$children.AppendLine("`tm_Children =")
    [void]$children.AppendLine("`t[")
    for ($i = 1; $i -le $items.Count; $i++) {
        [void]$children.AppendLine("`t`t{")
        [void]$children.AppendLine(("`t`t`tm_ChildRef = resource:`"particles/swift_particle_menu/menu_item_{0}.vpcf`"" -f $i))
        [void]$children.AppendLine("`t`t},")
    }
    [void]$children.AppendLine("`t`t{")
    [void]$children.AppendLine("`t`t`tm_ChildRef = resource:`"particles/swift_particle_menu/menu_highlight.vpcf`"")
    [void]$children.AppendLine("`t`t},")
    [void]$children.AppendLine("`t`t{")
    [void]$children.AppendLine("`t`t`tm_ChildRef = resource:`"particles/swift_particle_menu/menu_cursor.vpcf`"")
    [void]$children.AppendLine("`t`t},")
    [void]$children.AppendLine("`t]")

    $content = [regex]::Replace(
        $content,
        '\r?\n}\s*$',
        "`r`n$($children.ToString().TrimEnd())`r`n}",
        1)

    [System.IO.File]::WriteAllText($Path, $content, [System.Text.UTF8Encoding]::new($false))
}

function New-MenuParticleDefinition {
    param(
        [string]$TextureName,
        [string]$Path,
        [double]$Radius = 36.0,
        [double]$Lifespan = 99999.0
    )

    $texturePath = "materials/swift_particle_menu/$TextureName.vtex"
    $particleRoot = Join-Path (Split-Path -Parent (Split-Path -Parent $OutputDir)) "particles\swift_particle_menu"
    $localTemplateCandidates = @(
        (Join-Path $particleRoot "menu_panel_1.vpcf"),
        (Join-Path $particleRoot "menu_item_1.vpcf"),
        (Join-Path $particleRoot "menu_item_1_overlay_lifetime_test.vpcf")
    )
    $localTemplate = $localTemplateCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if ($localTemplate) {
        $content = [System.IO.File]::ReadAllText($localTemplate)
        $content = [regex]::Replace(
            $content,
            'resource:"materials/swift_particle_menu/[^"]+\.vtex"',
            ('resource:"{0}"' -f $texturePath))
        if ($TextureName -match '^menu_item_(\d+)$') {
            $content = Remove-MenuTextureFrameOperator -Content $content
        }
        elseif ($TextureName -eq "menu_highlight") {
            $content = Set-MenuHighlightParticleBehavior `
                -Content $content `
                -Alpha 0.90
        }
        elseif ($TextureName -eq "menu_cursor") {
            $content = Set-MenuCursorParticleBehavior -Content $content
        }
        elseif ($TextureName -eq "menu_panel") {
            $content = Set-MenuPanelFrameControlPoint -Content $content
        }
        [System.IO.File]::WriteAllText($Path, $content, [System.Text.UTF8Encoding]::new($false))
        return
    }

    $content = @"
<!-- kv3 encoding:text:version{e21c7f3c-8a33-41c5-9977-a76d3a32aa0d} format:vpcf61:version{39d3ce1d-9442-4407-9b78-8317145b1732} -->
{
	_class = "CParticleSystemDefinition"
	m_nBehaviorVersion = 12
	m_nMaxParticles = 1
	m_nInitialParticles = 1
	m_flNoDrawTimeToGoToSleep = -1.000000
	m_bInfiniteBounds = true
	m_bShouldSort = false
	m_flMaxDrawDistance = 20000.000000
	m_flConstantRadius = $($Radius.ToString("0.000000", [System.Globalization.CultureInfo]::InvariantCulture))
	m_flConstantLifespan = $($Lifespan.ToString("0.000000", [System.Globalization.CultureInfo]::InvariantCulture))
	m_controlPointConfigurations =
	[
		{
			m_name = "preview"
		},
	]
	m_Renderers =
	[
		{
			_class = "C_OP_RenderSprites"
			m_vecTexturesInput =
			[
				{
					m_hTexture = resource:"$texturePath"
				},
			]
			m_flSelfIllumAmount =
			{
				m_nType = "PF_TYPE_LITERAL"
				m_nMapType = "PF_MAP_TYPE_DIRECT"
				m_flLiteralValue = 1.000000
			}
			m_flDiffuseAmount =
			{
				m_nType = "PF_TYPE_LITERAL"
				m_nMapType = "PF_MAP_TYPE_DIRECT"
				m_flLiteralValue = 0.000000
			}
			m_nOutputBlendMode = "PARTICLE_OUTPUT_BLEND_MODE_ALPHA"
		},
	]
}
"@

    [System.IO.File]::WriteAllText($Path, $content, [System.Text.UTF8Encoding]::new($false))
}

function New-MenuTextureDefinition {
    param(
        [string]$TextureName,
        [string]$Path
    )

    $mksPath = "materials/swift_particle_menu/$TextureName.mks"
    $content = @"
<!-- dmx encoding keyvalues2_noids 1 format vtex 1 -->
"CDmeVtex"
{
	"m_inputTextureArray" "element_array"
	[
		"CDmeInputTexture"
		{
			"m_name" "string" "InputTexture0"
			"m_fileName" "string" "$mksPath"
			"m_colorSpace" "string" "srgb"
			"m_typeString" "string" "2D"
			"m_imageProcessorArray" "element_array"
			[
				"CDmeImageProcessor"
				{
					"m_algorithm" "string" "None"
					"m_stringArg" "string" ""
					"m_vFloat4Arg" "vector4" "0 0 0 0"
				}
			]
		}
	]
	"m_outputTypeString" "string" "2D"
	"m_outputFormat" "string" "DXT5"
	"m_outputClearColor" "vector4" "0 0 0 0"
	"m_nOutputMinDimension" "int" "0"
	"m_nOutputMaxDimension" "int" "0"
	"m_textureOutputChannelArray" "element_array"
	[
		"CDmeTextureOutputChannel"
		{
			"m_inputTextureArray" "string_array" [ "InputTexture0" ]
			"m_srcChannels" "string" "rgba"
			"m_dstChannels" "string" "rgba"
			"m_mipAlgorithm" "CDmeImageProcessor"
			{
				"m_algorithm" "string" "Box"
				"m_stringArg" "string" ""
				"m_vFloat4Arg" "vector4" "0 0 0 0"
			}
			"m_outputColorSpace" "string" "srgb"
		}
	]
	"m_vClamp" "vector3" "0 0 0"
	"m_bNoLod" "bool" "1"
}
"@

    [System.IO.File]::WriteAllText($Path, $content, [System.Text.UTF8Encoding]::new($false))
}

function New-MenuSequenceDefinition {
    param(
        [string]$TextureName,
        [string]$Path
    )

    $content = @"
sequence 0

frame $TextureName.png 1
"@

    [System.IO.File]::WriteAllText($Path, $content, [System.Text.UTF8Encoding]::new($false))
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

    [System.IO.File]::WriteAllText($Path, $builder.ToString(), [System.Text.UTF8Encoding]::new($false))
}

function New-CompositeItemSequenceDefinition {
    param(
        [string]$TextureName,
        [string]$Path
    )

    $content = @"
sequence 0

frame ${TextureName}_idle.png 1
frame ${TextureName}_idle.png 1
"@

    [System.IO.File]::WriteAllText($Path, $content, [System.Text.UTF8Encoding]::new($false))
}

function New-DuplicatedFrameSequenceDefinition {
    param(
        [string]$TextureName,
        [string]$Path
    )

    $content = @"
sequence 0

frame $TextureName.png 1
frame $TextureName.png 1
"@

    [System.IO.File]::WriteAllText($Path, $content, [System.Text.UTF8Encoding]::new($false))
}

for ($i = 0; $i -lt $items.Count; $i++) {
    $item = $items[$i]
    $textureName = "menu_item_{0}" -f ($i + 1)
    New-CompositeMenuLayerBitmap `
        -Layer Item `
        -ItemIndex $i `
        -Selected $false `
        -Path (Join-Path $OutputDir "${textureName}_idle.png")
    New-MenuTextureDefinition `
        -TextureName $textureName `
        -Path (Join-Path $OutputDir "$textureName.vtex")
    New-CompositeItemSequenceDefinition `
        -TextureName $textureName `
        -Path (Join-Path $OutputDir "$textureName.mks")
}

New-CompositeMenuLayerBitmap `
    -Layer Shell `
    -Path (Join-Path $OutputDir "menu_shell.png")
New-MenuTextureDefinition `
    -TextureName "menu_shell" `
    -Path (Join-Path $OutputDir "menu_shell.vtex")
New-DuplicatedFrameSequenceDefinition `
    -TextureName "menu_shell" `
    -Path (Join-Path $OutputDir "menu_shell.mks")

New-HighlightBitmap -Path (Join-Path $OutputDir "menu_highlight.png")
New-MenuTextureDefinition `
    -TextureName "menu_highlight" `
    -Path (Join-Path $OutputDir "menu_highlight.vtex")
New-MenuSequenceDefinition `
    -TextureName "menu_highlight" `
    -Path (Join-Path $OutputDir "menu_highlight.mks")

New-MenuCursorBitmap -Path (Join-Path $OutputDir "menu_cursor.png")
New-MenuTextureDefinition `
    -TextureName "menu_cursor" `
    -Path (Join-Path $OutputDir "menu_cursor.vtex")
New-MenuSequenceDefinition `
    -TextureName "menu_cursor" `
    -Path (Join-Path $OutputDir "menu_cursor.mks")

$previewDir = $PreviewDir
New-Item -ItemType Directory -Force -Path $previewDir | Out-Null
New-CompositeMenuPreview `
    -SelectedIndex -1 `
    -Path (Join-Path $previewDir "menu_idle.png")
New-CompositeMenuPreview `
    -SelectedIndex 0 `
    -Path (Join-Path $previewDir "menu_item_1_selected.png")
New-CompositeMenuPreview `
    -SelectedIndex 5 `
    -Path (Join-Path $previewDir "menu_item_6_selected.png")

New-HeaderBitmap -Path (Join-Path $OutputDir "menu_header.png")
New-MenuTextureDefinition `
    -TextureName "menu_header" `
    -Path (Join-Path $OutputDir "menu_header.vtex")
New-MenuSequenceDefinition `
    -TextureName "menu_header" `
    -Path (Join-Path $OutputDir "menu_header.mks")

New-MenuPanelBitmap `
    -SelectedIndex -1 `
    -Path (Join-Path $OutputDir "menu_panel_idle.png")

for ($i = 0; $i -lt $items.Count; $i++) {
    $textureName = "menu_panel_{0}" -f ($i + 1)
    New-MenuPanelBitmap `
        -SelectedIndex $i `
        -Path (Join-Path $OutputDir "$textureName.png")
    New-MenuTextureDefinition `
        -TextureName $textureName `
        -Path (Join-Path $OutputDir "$textureName.vtex")
    New-MenuSequenceDefinition `
        -TextureName $textureName `
        -Path (Join-Path $OutputDir "$textureName.mks")
}

New-MenuTextureDefinition `
    -TextureName "menu_panel" `
    -Path (Join-Path $OutputDir "menu_panel.vtex")
New-MenuPanelSequenceDefinition `
    -Path (Join-Path $OutputDir "menu_panel.mks")

$particleDir = Join-Path (Split-Path -Parent (Split-Path -Parent $OutputDir)) "particles\swift_particle_menu"
New-Item -ItemType Directory -Force -Path $particleDir | Out-Null

for ($i = 1; $i -le $items.Count; $i++) {
    New-MenuParticleDefinition `
        -TextureName ("menu_item_{0}" -f $i) `
        -Path (Join-Path $particleDir ("menu_item_{0}.vpcf" -f $i))

    New-MenuParticleDefinition `
        -TextureName ("menu_panel_{0}" -f $i) `
        -Path (Join-Path $particleDir ("menu_panel_{0}.vpcf" -f $i)) `
        -Radius 42.0

}

New-MenuParticleDefinition `
    -TextureName "menu_highlight" `
    -Path (Join-Path $particleDir "menu_highlight.vpcf") `
    -Radius 38.0

New-MenuParticleDefinition `
    -TextureName "menu_cursor" `
    -Path (Join-Path $particleDir "menu_cursor.vpcf") `
    -Radius 42.0

New-MenuParticleDefinition `
    -TextureName "menu_header" `
    -Path (Join-Path $particleDir "menu_header.vpcf") `
    -Radius 38.0

New-MenuParticleDefinition `
    -TextureName "menu_shell" `
    -Path (Join-Path $particleDir "menu_shell.vpcf") `
    -Radius 42.0

New-MenuRootParticleDefinition `
    -Path (Join-Path $particleDir "menu_hud_root.vpcf")

New-MenuParticleDefinition `
    -TextureName "menu_panel" `
    -Path (Join-Path $particleDir "menu_panel.vpcf") `
    -Radius 42.0

Write-Host "Generated menu PNG assets in $OutputDir"
Write-Host "Generated menu VPCF assets in $particleDir"
Write-Host "Menu config: $ConfigPath"
