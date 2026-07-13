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
$TemplateRoot = Join-Path $PSScriptRoot "templates"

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

function Expand-MenuTemplate {
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath,
        [hashtable]$Values = @{}
    )

    $templatePath = Join-Path $TemplateRoot $RelativePath
    if (!(Test-Path -LiteralPath $templatePath)) {
        throw "Menu asset template not found: $templatePath"
    }

    $content = [System.IO.File]::ReadAllText($templatePath)
    foreach ($entry in $Values.GetEnumerator()) {
        $content = $content.Replace("{{$($entry.Key)}}", [string]$entry.Value)
    }

    $unresolved = [regex]::Match($content, '\{\{[A-Z0-9_]+\}\}')
    if ($unresolved.Success) {
        throw "Template '$RelativePath' has unresolved placeholder $($unresolved.Value)."
    }

    # Generated Source 2 text files historically use the host PowerShell line
    # ending and have no terminal newline. Template checkout EOL settings must
    # therefore not leak into generated resources.
    $content = $content.Replace("`r`n", "`n").Replace("`r", "`n")
    $content = $content.Replace("`n", [System.Environment]::NewLine)
    return $content.TrimEnd("`r", "`n")
}

function Remove-TrailingWhitespace {
    param([string]$Content)

    return [regex]::Replace(
        $Content,
        '[ \t]+(?=\r?$)',
        '',
        [System.Text.RegularExpressions.RegexOptions]::Multiline)
}

function Expand-MenuSpriteParticle {
    param(
        [Parameter(Mandatory)]
        [string]$TextureResource,
        [string]$VisibilityOperator = "",
        [hashtable]$RendererOverrides = @{}
    )

    # These defaults describe the normal page/item/status sprite. Specialized
    # particles override only the renderer fields that differ, so every menu
    # particle still comes from one verified VPCF skeleton.
    $values = @{
        TEXTURE_RESOURCE = $TextureResource
        VISIBILITY_OPERATOR = ""
        CENTER_Y_MAP_TYPE = "PF_MAP_TYPE_DIRECT"
        CENTER_Y_CONTROL_POINT = "33"
        CENTER_Y_VECTOR_COMPONENT = "1"
        CENTER_Y_INPUT0 = "0.000000"
        CENTER_Y_INPUT1 = "1.000000"
        CENTER_Y_OUTPUT0 = "0.000000"
        CENTER_Y_OUTPUT1 = "1.000000"
        CENTER_X_CONTROL_POINT = "33"
        CENTER_X_VECTOR_COMPONENT = "0"
    }

    foreach ($entry in $RendererOverrides.GetEnumerator()) {
        if (!$values.ContainsKey($entry.Key)) {
            throw "Unknown sprite renderer override '$($entry.Key)'."
        }

        $values[$entry.Key] = [string]$entry.Value
    }

    if (![string]::IsNullOrEmpty($VisibilityOperator)) {
        $values.VISIBILITY_OPERATOR = $VisibilityOperator.TrimEnd("`r", "`n") + "`r`n"
    }

    return Expand-MenuTemplate `
        -RelativePath "particles/sprite.vpcf.tmpl" `
        -Values $values
}

function Save-TextFileIfChanged {
    param(
        [string]$Content,
        [string]$Path
    )

    $encoding = [System.Text.UTF8Encoding]::new($false)
    $generated = $encoding.GetBytes($Content)
    if (Test-Path -LiteralPath $Path) {
        $existing = [System.IO.File]::ReadAllBytes($Path)
        if ($existing.Length -eq $generated.Length) {
            $isSame = $true
            for ($i = 0; $i -lt $generated.Length; $i++) {
                if ($existing[$i] -ne $generated[$i]) {
                    $isSame = $false
                    break
                }
            }

            if ($isSame) {
                return
            }
        }

        # Source 2 ignores EOL choice, terminal newlines, and trailing horizontal
        # whitespace in these text formats. Do not rewrite a file (and dirty its
        # worktree stat) when formatting is the only difference.
        $existingText = $encoding.GetString($existing)
        $generatedText = $encoding.GetString($generated)
        $canonicalExisting = $existingText.Replace("`r`n", "`n").Replace("`r", "`n")
        $canonicalGenerated = $generatedText.Replace("`r`n", "`n").Replace("`r", "`n")
        $canonicalExisting = [regex]::Replace($canonicalExisting, '[ \t]+(?=\n|$)', '').TrimEnd("`n")
        $canonicalGenerated = [regex]::Replace($canonicalGenerated, '[ \t]+(?=\n|$)', '').TrimEnd("`n")
        if ($canonicalExisting -ceq $canonicalGenerated) {
            return
        }
    }

    [System.IO.File]::WriteAllBytes($Path, $generated)
}

function Save-MenuBitmapIfChanged {
    param(
        [System.Drawing.Bitmap]$Bitmap,
        [string]$Path
    )

    $stream = [System.IO.MemoryStream]::new()
    try {
        $Bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
        $generated = $stream.ToArray()
        if (Test-Path -LiteralPath $Path) {
            $existing = [System.IO.File]::ReadAllBytes($Path)
            if ($existing.Length -eq $generated.Length) {
                $isSame = $true
                for ($i = 0; $i -lt $generated.Length; $i++) {
                    if ($existing[$i] -ne $generated[$i]) {
                        $isSame = $false
                        break
                    }
                }

                if ($isSame) {
                    return
                }
            }
        }

        [System.IO.File]::WriteAllBytes($Path, $generated)
    }
    finally {
        $stream.Dispose()
    }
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
$itemsPerPage = ConvertTo-MenuInt (Get-JsonValue $menuConfig "itemsPerPage" 6) 6
if ($itemsPerPage -ne 6) {
    throw "Menu config '$ConfigPath' declares itemsPerPage=$itemsPerPage, but the current root particle topology requires exactly 6."
}

$defaultAccent = [System.Drawing.Color]::FromArgb(255, 228, 174, 57)
$rawPages = @(Get-JsonValue $menuConfig "pages" @())
if ($rawPages.Count -eq 0) {
    $legacyItems = @(Get-JsonValue $menuConfig "items" @())
    if ($legacyItems.Count -gt 0) {
        $rawPages = @([pscustomobject]@{ items = $legacyItems })
    }
}

if ($rawPages.Count -eq 0) {
    throw "Menu config '$ConfigPath' must contain at least one page."
}

$pages = @(
    for ($pageIndex = 0; $pageIndex -lt $rawPages.Count; $pageIndex++) {
        $rawItems = @(Get-JsonValue $rawPages[$pageIndex] "items" @())
        if ($rawItems.Count -ne $itemsPerPage) {
            throw "Page $($pageIndex + 1) in '$ConfigPath' must contain exactly $itemsPerPage menu items; found $($rawItems.Count)."
        }

        $pageItems = @(
            for ($itemIndex = 0; $itemIndex -lt $rawItems.Count; $itemIndex++) {
                $rawItem = $rawItems[$itemIndex]
                $enabled = Get-JsonValue $rawItem "enabled" $true
                if ($enabled -isnot [bool]) {
                    throw "Item $($itemIndex + 1) on page $($pageIndex + 1) must use a Boolean enabled value."
                }

                $title = [string](Get-JsonValue $rawItem "title" "")
                if ($enabled -and [string]::IsNullOrWhiteSpace($title)) {
                    throw "Enabled item $($itemIndex + 1) on page $($pageIndex + 1) must have a title."
                }

                [pscustomobject]@{
                    Id = [string](Get-JsonValue $rawItem "id" ("page_{0}_item_{1}" -f ($pageIndex + 1), ($itemIndex + 1)))
                    Enabled = $enabled
                    Number = [string](Get-JsonValue $rawItem "number" (($itemIndex + 1).ToString()))
                    Title = $title
                    Subtitle = [string](Get-JsonValue $rawItem "subtitle" "")
                    Accent = ConvertTo-MenuColor (Get-JsonValue $rawItem "accent" "#E4AE39") $defaultAccent
                }
            }
        )

        [pscustomobject]@{ Items = $pageItems }
    }
)
$pageCount = $pages.Count
$maxSupportedPages = 64
if ($pageCount -gt $maxSupportedPages) {
    throw "Menu config '$ConfigPath' declares $pageCount pages; the particle page selector supports at most $maxSupportedPages."
}
$items = @($pages[0].Items)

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

    Save-MenuBitmapIfChanged -Bitmap $bitmap -Path $Path
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-HighlightBitmap {
    param([string]$Path)

    # One centered mask is repositioned by the renderer. Row positions are
    # derived from this same 1024px canvas in the highlight VPCF template.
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
    Save-MenuBitmapIfChanged -Bitmap $bitmap -Path $Path
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-NavigationHighlightBitmap {
    param(
        [ValidateRange(0, 2)]
        [int]$ButtonIndex,
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(1024, 1024, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $rect = [System.Drawing.RectangleF]::new(118 + ($ButtonIndex * 271), 810, 246, 62)
    $shapePath = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $radius = 8
    $shapePath.AddArc($rect.X, $rect.Y, $radius, $radius, 180, 90)
    $shapePath.AddArc($rect.Right - $radius, $rect.Y, $radius, $radius, 270, 90)
    $shapePath.AddArc($rect.Right - $radius, $rect.Bottom - $radius, $radius, $radius, 0, 90)
    $shapePath.AddArc($rect.X, $rect.Bottom - $radius, $radius, $radius, 90, 90)
    $shapePath.CloseFigure()

    $fillBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(64, 228, 174, 57))
    $graphics.FillPath($fillBrush, $shapePath)
    $fillBrush.Dispose()

    $borderPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(236, 238, 187, 73), 3)
    $borderPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
    $graphics.DrawPath($borderPen, $shapePath)
    $borderPen.Dispose()

    $topLightPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(120, 255, 247, 220), 1)
    $graphics.DrawLine($topLightPen, $rect.X + 8, $rect.Y + 3, $rect.Right - 8, $rect.Y + 3)
    $topLightPen.Dispose()

    $shapePath.Dispose()
    Save-MenuBitmapIfChanged -Bitmap $bitmap -Path $Path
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
    Save-MenuBitmapIfChanged -Bitmap $bitmap -Path $Path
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
    $statusFont = [System.Drawing.Font]::new("Segoe UI", 14, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $titleBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 243, 246, 251))
    $mutedBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(220, 190, 186, 176))

    $graphics.DrawString("Swift Particle Menu", $titleFont, $titleBrush, 36, $panelY + 22)
    $graphics.DrawString("SERVER MENU", $subFont, $goldBrush, 38, $panelY + 59)

    $dividerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(150, 228, 174, 57), 1)
    $graphics.DrawLine($dividerPen, 36, $panelY + 82, 462, $panelY + 82)
    $dividerPen.Dispose()

    $graphics.DrawString("Mouse aim  E select  R / Esc close", $statusFont, $mutedBrush, 38, $panelY + 101)
    $graphics.DrawString(("Page 1 / {0}" -f $pageCount), $statusFont, $goldBrush, 370, $panelY + 101)

    $goldBrush.Dispose()
    $titleFont.Dispose()
    $subFont.Dispose()
    $statusFont.Dispose()
    $titleBrush.Dispose()
    $mutedBrush.Dispose()
    $shapePath.Dispose()

    Save-MenuBitmapIfChanged -Bitmap $bitmap -Path $Path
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

    $graphics.DrawString("Mouse aim  E select  R / Esc close", $statusFont, $mutedBrush, 114, 194)
    $pageLabel = "Page 1 / {0}" -f $pageCount
    $pageSize = $graphics.MeasureString($pageLabel, $statusFont)
    $graphics.DrawString($pageLabel, $statusFont, $interactionBrush, 912 - $pageSize.Width, 194)

    $rowX = 112
    $rowY = 240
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

    Save-MenuBitmapIfChanged -Bitmap $bitmap -Path $Path
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-CompositeMenuLayerBitmap {
    param(
        [ValidateSet("Shell", "PageStatus", "PageTotal", "Item")]
        [string]$Layer,
        [int]$ItemIndex = -1,
        [int]$PageIndex = 0,
        [bool]$Selected = $false,
        [string]$Path
    )

    if ($PageIndex -lt 0 -or $PageIndex -ge $pageCount) {
        throw "Page index $PageIndex is outside the generated page range."
    }

    $pageItems = @($pages[$PageIndex].Items)

    $width = 1024
    $height = 1024
    $bitmap = [System.Drawing.Bitmap]::new($width, $height, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $graphics.Clear([System.Drawing.Color]::Transparent)

    $panel = [System.Drawing.RectangleF]::new(68, 48, 888, 928)
    $rowX = 118
    $rowY = 260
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
        if ($panelLeftAccentWidth -gt 0) {
            $graphics.FillRectangle($goldBrush, $panel.X, $panel.Y, $panelLeftAccentWidth, $panel.Height)
        }

        $titleFont = [System.Drawing.Font]::new("Segoe UI Semibold", 44, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $subFont = [System.Drawing.Font]::new("Segoe UI Semibold", 16, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $statusFont = [System.Drawing.Font]::new("Segoe UI", 18, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $footerFont = [System.Drawing.Font]::new("Segoe UI", 15, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)

        $graphics.DrawString($menuTitle, $titleFont, $titleBrush, 118, 82)
        $graphics.DrawString($menuEyebrow, $subFont, $goldBrush, 120, 142)
        $graphics.DrawString($menuCloseGlyph, $titleFont, $mutedBrush, 872, 82)

        $dividerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(196, 228, 174, 57), 1)
        $graphics.DrawLine($dividerPen, 118, 184, 906, 184)
        $dividerPen.Dispose()

        $graphics.DrawString($menuHint, $statusFont, $mutedBrush, 120, 214)

        $navX = 118
        $navY = 810
        $navWidth = 246
        $navHeight = 62
        $navGap = 25
        for ($navIndex = 0; $navIndex -lt 3; $navIndex++) {
            $buttonX = $navX + ($navIndex * ($navWidth + $navGap))
            $buttonRect = [System.Drawing.RectangleF]::new($buttonX, $navY, $navWidth, $navHeight)
            $buttonBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(28, 228, 174, 57))
            $buttonPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(112, 228, 174, 57), 1)
            $graphics.FillRectangle($buttonBrush, $buttonRect)
            $graphics.DrawRectangle($buttonPen, $buttonRect.X, $buttonRect.Y, $buttonRect.Width, $buttonRect.Height)
            $buttonBrush.Dispose()
            $buttonPen.Dispose()
        }

        $footerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(70, 228, 174, 57), 1)
        $graphics.DrawLine($footerPen, 118, 896, 906, 896)
        $footerPen.Dispose()
        $footerSize = $graphics.MeasureString($menuFooter, $footerFont)
        $graphics.DrawString($menuFooter, $footerFont, $dimBrush, 512 - ($footerSize.Width / 2), 920)

        $goldBrush.Dispose()
        $titleFont.Dispose()
        $subFont.Dispose()
        $statusFont.Dispose()
        $footerFont.Dispose()
        $panelPath.Dispose()
    }
    elseif ($Layer -eq "PageStatus") {
        $interactionBrush = [System.Drawing.SolidBrush]::new($interactionGold)
        $pageFont = [System.Drawing.Font]::new("Segoe UI Semibold", 17, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $navFont = [System.Drawing.Font]::new("Segoe UI Semibold", 20, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)

        $pageLabel = "PAGE {0}" -f ($PageIndex + 1)
        $pageSize = $graphics.MeasureString($pageLabel, $pageFont)
        $graphics.DrawString($pageLabel, $pageFont, $interactionBrush, 850 - $pageSize.Width, 216)

        $navLabels = @("<  PREVIOUS", "NEXT  >", "CLOSE")
        $navX = 118
        $navY = 810
        $navWidth = 246
        $navHeight = 62
        $navGap = 25
        for ($navIndex = 0; $navIndex -lt $navLabels.Count; $navIndex++) {
            $enabled = $navIndex -eq 2 -or
                ($navIndex -eq 0 -and $PageIndex -gt 0) -or
                ($navIndex -eq 1 -and $PageIndex -lt ($pageCount - 1))
            $buttonX = $navX + ($navIndex * ($navWidth + $navGap))
            $buttonRect = [System.Drawing.RectangleF]::new($buttonX, $navY, $navWidth, $navHeight)

            if (!$enabled) {
                $disabledBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(218, $panelTopColor))
                $disabledPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(30, 228, 174, 57), 1)
                $graphics.FillRectangle($disabledBrush, $buttonRect)
                $graphics.DrawRectangle($disabledPen, $buttonRect.X, $buttonRect.Y, $buttonRect.Width, $buttonRect.Height)
                $disabledBrush.Dispose()
                $disabledPen.Dispose()
            }

            $labelSize = $graphics.MeasureString($navLabels[$navIndex], $navFont)
            $labelBrush = if ($enabled) { $titleBrush } else { $dimBrush }
            $graphics.DrawString(
                $navLabels[$navIndex],
                $navFont,
                $labelBrush,
                $buttonRect.X + (($buttonRect.Width - $labelSize.Width) / 2),
                $buttonRect.Y + (($buttonRect.Height - $labelSize.Height) / 2))
        }

        $interactionBrush.Dispose()
        $pageFont.Dispose()
        $navFont.Dispose()
    }
    elseif ($Layer -eq "PageTotal") {
        $interactionBrush = [System.Drawing.SolidBrush]::new($interactionGold)
        $pageFont = [System.Drawing.Font]::new("Segoe UI Semibold", 17, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $graphics.DrawString(("/ {0}" -f $pageCount), $pageFont, $interactionBrush, 860, 216)
        $interactionBrush.Dispose()
        $pageFont.Dispose()
    }
    elseif ($ItemIndex -ge 0 -and $ItemIndex -lt $pageItems.Count -and $pageItems[$ItemIndex].Enabled) {
        $item = $pageItems[$ItemIndex]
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
    Save-MenuBitmapIfChanged -Bitmap $bitmap -Path $Path
    $graphics.Dispose()
    $bitmap.Dispose()
}

function New-CompositeMenuPreview {
    param(
        [int]$SelectedIndex,
        [int]$PageIndex = 0,
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(1024, 1024, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    $graphics.Clear([System.Drawing.Color]::Transparent)
    $graphics.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver

    $shell = [System.Drawing.Image]::FromFile((Join-Path $OutputDir "menu_shell.png"))
    $graphics.DrawImageUnscaled($shell, 0, 0)
    $shell.Dispose()

    $pageStatusName = "menu_page_status_{0}.png" -f ($PageIndex + 1)
    $pageStatus = [System.Drawing.Image]::FromFile((Join-Path $OutputDir $pageStatusName))
    $graphics.DrawImageUnscaled($pageStatus, 0, 0)
    $pageStatus.Dispose()

    $pageTotal = [System.Drawing.Image]::FromFile((Join-Path $OutputDir "menu_page_total.png"))
    $graphics.DrawImageUnscaled($pageTotal, 0, 0)
    $pageTotal.Dispose()

    if ($SelectedIndex -ge 0 -and
        $SelectedIndex -lt $items.Count -and
        $pages[$PageIndex].Items[$SelectedIndex].Enabled) {
        $highlight = [System.Drawing.Image]::FromFile(
            (Join-Path $OutputDir "menu_highlight.png"))
        $destination = [System.Drawing.Rectangle]::new(118, 260 + ($SelectedIndex * 90), 788, 82)
        $source = [System.Drawing.Rectangle]::new(118, 471, 788, 82)
        $graphics.DrawImage(
            $highlight,
            $destination,
            $source,
            [System.Drawing.GraphicsUnit]::Pixel)
        $highlight.Dispose()
    }

    for ($i = 0; $i -lt $items.Count; $i++) {
        $textureName = if ($PageIndex -eq 0) {
            "menu_item_{0}_idle.png" -f ($i + 1)
        }
        else {
            "menu_item_{0}_page_{1}_idle.png" -f ($i + 1), ($PageIndex + 1)
        }
        $layer = [System.Drawing.Image]::FromFile((Join-Path $OutputDir $textureName))
        $graphics.DrawImageUnscaled($layer, 0, 0)
        $layer.Dispose()
    }

    Save-MenuBitmapIfChanged -Bitmap $bitmap -Path $Path
    $graphics.Dispose()
    $bitmap.Dispose()
}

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
            (Expand-MenuTemplate `
                -RelativePath "particles/child_ref.vpcf.fragment" `
                -Values @{ CHILD_RESOURCE = $childResource }).TrimEnd("`r", "`n")
        }
    ) -join "`r`n"

    $childrenBlock = Expand-MenuTemplate `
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
        $visibilityOperator = Expand-MenuTemplate `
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
            $visibilityOperator = Expand-MenuTemplate `
                -RelativePath "particles/page_visibility.vpcf.fragment" `
                -Values @{
                    PAGE = $VisiblePage.ToString("0.000000", $culture)
                    PAGE_MIN = ([double]$VisiblePage - 0.25).ToString("0.000000", $culture)
                    PAGE_MAX = ([double]$VisiblePage + 0.25).ToString("0.000000", $culture)
                }
        }
        elseif ($VisibleHover -gt 0) {
            $visibilityOperator = Expand-MenuTemplate `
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

    $content = Expand-MenuTemplate `
        -RelativePath "materials/texture.vtex.tmpl" `
        -Values @{ TEXTURE_NAME = $TextureName }
    Save-TextFileIfChanged -Content $content -Path $Path
}


function New-MenuSequenceDefinition {
    param(
        [string]$TextureName,
        [string]$Path
    )

    $content = Expand-MenuTemplate `
        -RelativePath "materials/sequence_single.mks.tmpl" `
        -Values @{ FRAME_NAME = "$TextureName.png" }
    Save-TextFileIfChanged -Content $content -Path $Path
}


function New-SingleFrameSequenceDefinition {
    param(
        [string]$FrameName,
        [string]$Path
    )

    $content = Expand-MenuTemplate `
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
    $content = Expand-MenuTemplate `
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
if ($pageCount -gt 1) {
    New-CompositeMenuPreview `
        -SelectedIndex 0 `
        -PageIndex 1 `
        -Path (Join-Path $previewDir "menu_page_2_item_1_selected.png")
}

$particleDir = Join-Path (Split-Path -Parent (Split-Path -Parent $OutputDir)) "particles\swift_particle_menu"
New-Item -ItemType Directory -Force -Path $particleDir | Out-Null

# These particles are not children of the paginated HUD root, but they remain
# live compatibility resources for custom Fixed and FollowPosition menus. Build
# them from the same validated overlay renderer template so pagination changes
# cannot leave them with missing size/overlay fields or stale frame operators.
for ($itemIndex = 1; $itemIndex -le $itemsPerPage; $itemIndex++) {
    $legacyItemName = "menu_item_{0}" -f $itemIndex
    New-MenuParticleDefinition `
        -TextureName $legacyItemName `
        -Path (Join-Path $particleDir "$legacyItemName.vpcf")
}

for ($pageIndex = 1; $pageIndex -le $pageCount; $pageIndex++) {
    for ($itemIndex = 1; $itemIndex -le $itemsPerPage; $itemIndex++) {
        $pageItemName = "menu_page_{0}_item_{1}" -f $pageIndex, $itemIndex
        New-MenuParticleDefinition `
            -TextureName $pageItemName `
            -Path (Join-Path $particleDir "$pageItemName.vpcf") `
            -VisiblePage $pageIndex
    }

    $pageStatusName = "menu_page_{0}_status" -f $pageIndex
    $pageStatusPath = Join-Path $particleDir ("menu_page_{0}_status.vpcf" -f $pageIndex)
    New-MenuParticleDefinition `
        -TextureName $pageStatusName `
        -Path $pageStatusPath `
        -VisiblePage $pageIndex

}

New-MenuParticleDefinition `
    -TextureName "menu_highlight" `
    -Path (Join-Path $particleDir "menu_highlight.vpcf")

for ($buttonIndex = 1; $buttonIndex -le 3; $buttonIndex++) {
    $navigationName = "menu_navigation_highlight_{0}" -f $buttonIndex
    New-MenuParticleDefinition `
        -TextureName $navigationName `
        -Path (Join-Path $particleDir "$navigationName.vpcf") `
        -VisibleHover ($buttonIndex + 6)
}

New-MenuParticleDefinition `
    -TextureName "menu_cursor" `
    -Path (Join-Path $particleDir "menu_cursor.vpcf")

New-MenuParticleDefinition `
    -TextureName "menu_shell" `
    -Path (Join-Path $particleDir "menu_shell.vpcf")

New-MenuParticleDefinition `
    -TextureName "menu_page_total" `
    -Path (Join-Path $particleDir "menu_page_total.vpcf")

New-MenuRootParticleDefinition `
    -Path (Join-Path $particleDir "menu_hud_root.vpcf")

Write-Host "Generated menu PNG assets in $OutputDir"
Write-Host "Generated menu VPCF assets in $particleDir"
Write-Host "Menu config: $ConfigPath"
