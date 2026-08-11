#Requires -Version 7.0

param(
    [string]$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot ".."))
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

$outputDirectory = Join-Path $ProjectRoot "resources_src\materials\swift_particle_menu"
$sourceImageDirectory = Join-Path $ProjectRoot "assets\box-sounds"
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null

function New-ChamferedRectanglePath {
    param(
        [float]$X,
        [float]$Y,
        [float]$Width,
        [float]$Height,
        [float]$Cut
    )

    $right = $X + $Width
    $bottom = $Y + $Height
    $points = [System.Drawing.PointF[]]@(
        [System.Drawing.PointF]::new($X + $Cut, $Y),
        [System.Drawing.PointF]::new($right - $Cut, $Y),
        [System.Drawing.PointF]::new($right, $Y + $Cut),
        [System.Drawing.PointF]::new($right, $bottom - $Cut),
        [System.Drawing.PointF]::new($right - $Cut, $bottom),
        [System.Drawing.PointF]::new($X + $Cut, $bottom),
        [System.Drawing.PointF]::new($X, $bottom - $Cut),
        [System.Drawing.PointF]::new($X, $Y + $Cut)
    )
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $path.AddPolygon($points)
    return $path
}

function Add-HazardStripeBand {
    param(
        [System.Drawing.Graphics]$Graphics,
        [float]$X,
        [float]$Y,
        [float]$Width,
        [float]$Height
    )

    $amber = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 216, 158, 48))
    $ink = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 26, 29, 27))
    $state = $Graphics.Save()
    try {
        $Graphics.SetClip([System.Drawing.RectangleF]::new($X, $Y, $Width, $Height))
        $Graphics.FillRectangle($amber, $X, $Y, $Width, $Height)
        for ($stripeX = $X - $Height; $stripeX -lt ($X + $Width); $stripeX += 34) {
            $points = [System.Drawing.PointF[]]@(
                [System.Drawing.PointF]::new($stripeX, $Y + $Height),
                [System.Drawing.PointF]::new($stripeX + 14, $Y + $Height),
                [System.Drawing.PointF]::new($stripeX + $Height + 14, $Y),
                [System.Drawing.PointF]::new($stripeX + $Height, $Y)
            )
            $Graphics.FillPolygon($ink, $points)
        }
    }
    finally {
        $Graphics.Restore($state)
        $amber.Dispose()
        $ink.Dispose()
    }
}

function New-BoxSoundItemLayer {
    param(
        [string]$SourcePath,
        [string]$Label,
        [int]$Index,
        [System.Drawing.RectangleF]$TileRect,
        [string]$OutputPath
    )

    if (!(Test-Path -LiteralPath $SourcePath)) {
        throw "Box sound source image is missing: $SourcePath"
    }

    $source = [System.Drawing.Image]::FromFile($SourcePath)
    try {
        # Every item is a transparent 1024x1024 layer, matching the existing
        # menu_hud_root contract. The renderer never positions individual
        # sprites; all placement is fixed here in canvas coordinates.
        $bitmap = [System.Drawing.Bitmap]::new(
            1024,
            1024,
            [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
        try {
            $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
            try {
                $graphics.Clear([System.Drawing.Color]::Transparent)
                $graphics.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
                $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
                $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
                $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

                $cardPath = New-ChamferedRectanglePath `
                    -X $TileRect.X `
                    -Y $TileRect.Y `
                    -Width $TileRect.Width `
                    -Height $TileRect.Height `
                    -Cut 20
                try {
                    $cardBrush = [System.Drawing.SolidBrush]::new(
                        [System.Drawing.Color]::FromArgb(252, 19, 24, 24))
                    $cardPen = [System.Drawing.Pen]::new(
                        [System.Drawing.Color]::FromArgb(230, 91, 101, 96), 3)
                    $cardPen.Alignment = [System.Drawing.Drawing2D.PenAlignment]::Inset
                    try {
                        $graphics.FillPath($cardBrush, $cardPath)
                        $graphics.DrawPath($cardPen, $cardPath)
                    }
                    finally {
                        $cardBrush.Dispose()
                        $cardPen.Dispose()
                    }
                }
                finally {
                    $cardPath.Dispose()
                }

                $imageRect = [System.Drawing.RectangleF]::new(
                    $TileRect.X + 9,
                    $TileRect.Y + 9,
                    $TileRect.Width - 18,
                    $TileRect.Height - 18)
                $imagePath = New-ChamferedRectanglePath `
                    -X $imageRect.X `
                    -Y $imageRect.Y `
                    -Width $imageRect.Width `
                    -Height $imageRect.Height `
                    -Cut 13
                $graphics.FillPath([System.Drawing.Brushes]::Black, $imagePath)
                $clipState = $graphics.Save()
                $graphics.SetClip($imagePath)

                # Preserve the complete user image. Non-square content is
                # letterboxed inside the exact tile rectangle and never cropped.
                $scale = [Math]::Min(
                    $imageRect.Width / $source.Width,
                    $imageRect.Height / $source.Height)
                $drawWidth = [float]($source.Width * $scale)
                $drawHeight = [float]($source.Height * $scale)
                $drawX = $imageRect.X + (($imageRect.Width - $drawWidth) / 2)
                $drawY = $imageRect.Y + (($imageRect.Height - $drawHeight) / 2)
                $graphics.DrawImage($source, $drawX, $drawY, $drawWidth, $drawHeight)

                $labelHeight = 52
                $labelRect = [System.Drawing.RectangleF]::new(
                    $imageRect.X,
                    $imageRect.Bottom - $labelHeight,
                    $imageRect.Width,
                    $labelHeight)
                $labelBrush = [System.Drawing.SolidBrush]::new(
                    [System.Drawing.Color]::FromArgb(238, 18, 22, 20))
                $textBrush = [System.Drawing.SolidBrush]::new(
                    [System.Drawing.Color]::FromArgb(255, 245, 235, 209))
                $indexBrush = [System.Drawing.SolidBrush]::new(
                    [System.Drawing.Color]::FromArgb(255, 216, 158, 48))
                $font = [System.Drawing.Font]::new(
                    "Microsoft YaHei UI",
                    23,
                    [System.Drawing.FontStyle]::Bold,
                    [System.Drawing.GraphicsUnit]::Pixel)
                $format = [System.Drawing.StringFormat]::new()
                try {
                    $format.Alignment = [System.Drawing.StringAlignment]::Near
                    $format.LineAlignment = [System.Drawing.StringAlignment]::Center
                    $graphics.FillRectangle($labelBrush, $labelRect)
                    $graphics.FillRectangle($indexBrush, $labelRect.X, $labelRect.Y, 7, $labelRect.Height)
                    $textRect = [System.Drawing.RectangleF]::new(
                        $labelRect.X + 18,
                        $labelRect.Y,
                        $labelRect.Width - 28,
                        $labelRect.Height)
                    $graphics.DrawString(("{0:D2} // {1}" -f $Index, $Label), $font, $textBrush, $textRect, $format)
                }
                finally {
                    $format.Dispose()
                    $font.Dispose()
                    $indexBrush.Dispose()
                    $textBrush.Dispose()
                    $labelBrush.Dispose()
                    $graphics.Restore($clipState)
                    $imagePath.Dispose()
                }
            }
            finally {
                $graphics.Dispose()
            }

            $bitmap.Save($OutputPath, [System.Drawing.Imaging.ImageFormat]::Png)
        }
        finally {
            $bitmap.Dispose()
        }
    }
    finally {
        $source.Dispose()
    }
}

function New-BoxSoundShell {
    param([string]$Path)

    $bitmap = [System.Drawing.Bitmap]::new(
        1024,
        1024,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
            $graphics.Clear([System.Drawing.Color]::Transparent)
            $panel = New-ChamferedRectanglePath -X 34 -Y 34 -Width 956 -Height 956 -Cut 46
            try {
                $fill = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(240, 21, 27, 26))
                $border = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(255, 216, 158, 48), 7)
                try {
                    $graphics.FillPath($fill, $panel)
                    $graphics.DrawPath($border, $panel)
                }
                finally {
                    $fill.Dispose()
                    $border.Dispose()
                }
            }
            finally {
                $panel.Dispose()
            }

            $innerPanel = New-ChamferedRectanglePath -X 50 -Y 50 -Width 924 -Height 924 -Cut 34
            $innerPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(190, 81, 92, 87), 2)
            try {
                $graphics.DrawPath($innerPen, $innerPanel)
            }
            finally {
                $innerPen.Dispose()
                $innerPanel.Dispose()
            }

            Add-HazardStripeBand -Graphics $graphics -X 82 -Y 62 -Width 170 -Height 15
            Add-HazardStripeBand -Graphics $graphics -X 772 -Y 62 -Width 170 -Height 15

            $railPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(220, 92, 101, 94), 2)
            $accentPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(255, 216, 158, 48), 5)
            try {
                $graphics.DrawLine($railPen, 82, 151, 942, 151)
                $graphics.DrawLine($railPen, 82, 891, 942, 891)
                $graphics.DrawLine($accentPen, 82, 151, 248, 151)
                $graphics.DrawLine($accentPen, 776, 891, 942, 891)
            }
            finally {
                $railPen.Dispose()
                $accentPen.Dispose()
            }

            $rivetBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 111, 119, 111))
            $rivetPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(255, 25, 30, 28), 2)
            try {
                foreach ($point in @(
                    [System.Drawing.PointF]::new(72, 98),
                    [System.Drawing.PointF]::new(944, 98),
                    [System.Drawing.PointF]::new(72, 926),
                    [System.Drawing.PointF]::new(944, 926))) {
                    $graphics.FillEllipse($rivetBrush, $point.X - 7, $point.Y - 7, 14, 14)
                    $graphics.DrawEllipse($rivetPen, $point.X - 7, $point.Y - 7, 14, 14)
                }
            }
            finally {
                $rivetBrush.Dispose()
                $rivetPen.Dispose()
            }

            $titleFont = [System.Drawing.Font]::new("Microsoft YaHei UI", 43, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
            $metaFont = [System.Drawing.Font]::new("Consolas", 15, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
            $hintFont = [System.Drawing.Font]::new("Microsoft YaHei UI", 21, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
            $titleBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 246, 235, 205))
            $metaBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 216, 158, 48))
            $hintBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(235, 184, 193, 185))
            try {
                $title = "V 社神秘宝箱"
                $meta = "V-SOC // MYSTERY CRATE // AUDIO UNIT 04"
                $hint = "移动鼠标选择  //  E / 左键播放  //  R / ESC 关闭"
                $titleSize = $graphics.MeasureString($title, $titleFont)
                $metaSize = $graphics.MeasureString($meta, $metaFont)
                $hintSize = $graphics.MeasureString($hint, $hintFont)
                $graphics.DrawString($title, $titleFont, $titleBrush, (1024 - $titleSize.Width) / 2, 78)
                $graphics.DrawString($meta, $metaFont, $metaBrush, (1024 - $metaSize.Width) / 2, 126)
                $graphics.DrawString($hint, $hintFont, $hintBrush, (1024 - $hintSize.Width) / 2, 919)
            }
            finally {
                $titleFont.Dispose()
                $metaFont.Dispose()
                $hintFont.Dispose()
                $titleBrush.Dispose()
                $metaBrush.Dispose()
                $hintBrush.Dispose()
            }
        }
        finally {
            $graphics.Dispose()
        }

        $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $bitmap.Dispose()
    }
}

function New-BoxSoundHighlightLayer {
    param(
        [System.Drawing.RectangleF]$TileRect,
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(
        1024,
        1024,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        try {
            $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $graphics.Clear([System.Drawing.Color]::Transparent)
            $outline = New-ChamferedRectanglePath `
                -X ($TileRect.X - 5) `
                -Y ($TileRect.Y - 5) `
                -Width ($TileRect.Width + 10) `
                -Height ($TileRect.Height + 10) `
                -Cut 24
            try {
                $glowPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(100, 255, 178, 35), 22)
                $edgePen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(255, 255, 205, 74), 7)
                try {
                    $graphics.DrawPath($glowPen, $outline)
                    $graphics.DrawPath($edgePen, $outline)
                }
                finally {
                    $glowPen.Dispose()
                    $edgePen.Dispose()
                }
            }
            finally {
                $outline.Dispose()
            }
        }
        finally {
            $graphics.Dispose()
        }

        $bitmap.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    }
    finally {
        $bitmap.Dispose()
    }
}

# These pixel rectangles are the single source of truth for visual placement.
# Their centers are converted to CP cursor coordinates in BoxSoundFeature.cs.
$tiles = @(
    @{ Source = "dagoujiao.png"; Label = "大狗叫"; Output = "box_sound_big_dog_bark.png"; Rect = [System.Drawing.RectangleF]::new(152, 176, 320, 320) },
    @{ Source = "hajimi.jpg"; Label = "哈基米"; Output = "box_sound_hakimi.png"; Rect = [System.Drawing.RectangleF]::new(552, 176, 320, 320) },
    @{ Source = "yuanshenqidong.jpg"; Label = "原神启动"; Output = "box_sound_genshin_start.png"; Rect = [System.Drawing.RectangleF]::new(152, 528, 320, 320) },
    @{ Source = "baonengqi.jpg"; Label = "爆能器"; Output = "box_sound_spike.png"; Rect = [System.Drawing.RectangleF]::new(552, 528, 320, 320) }
)

for ($index = 0; $index -lt $tiles.Count; $index++) {
    $tile = $tiles[$index]
    New-BoxSoundItemLayer `
        -SourcePath (Join-Path $sourceImageDirectory $tile.Source) `
        -Label $tile.Label `
        -Index ($index + 1) `
        -TileRect $tile.Rect `
        -OutputPath (Join-Path $outputDirectory $tile.Output)
    New-BoxSoundHighlightLayer `
        -TileRect $tile.Rect `
        -Path (Join-Path $outputDirectory ("box_sound_highlight_{0}.png" -f ($index + 1)))
    Write-Host "Prepared full-canvas box sound layer $($index + 1): $($tile.Source)"
}

New-BoxSoundShell -Path (Join-Path $outputDirectory "box_sound_shell.png")
