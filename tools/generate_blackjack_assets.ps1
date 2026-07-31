param(
    [string]$SourceDeckPath = (Join-Path $PSScriptRoot "..\deck_cc0_source.png"),
    [string]$OutputDir = (Join-Path $PSScriptRoot "..\resources_src\materials\swift_particle_menu"),
    [string]$ParticleDir = (Join-Path $PSScriptRoot "..\resources_src\particles\swift_particle_menu"),
    [string]$PreviewDir = (Join-Path $PSScriptRoot "..\build\previews")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    $pwsh = Get-Command pwsh -ErrorAction SilentlyContinue
    if ($null -eq $pwsh) {
        throw "PowerShell 7+ (pwsh) is required for blackjack asset generation."
    }

    & $pwsh.Source `
        -NoProfile `
        -ExecutionPolicy Bypass `
        -File $PSCommandPath `
        -SourceDeckPath $SourceDeckPath `
        -OutputDir $OutputDir `
        -ParticleDir $ParticleDir `
        -PreviewDir $PreviewDir
    exit $LASTEXITCODE
}

. (Join-Path $PSScriptRoot "_common.ps1")

Add-Type -AssemblyName System.Drawing

$TemplateRoot = Join-Path $PSScriptRoot "templates"
$sourceDeckFullPath = [System.IO.Path]::GetFullPath($SourceDeckPath)
if (!(Test-Path -LiteralPath $sourceDeckFullPath -PathType Leaf)) {
    throw "Blackjack source deck not found: $sourceDeckFullPath"
}

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
New-Item -ItemType Directory -Force -Path $ParticleDir | Out-Null
New-Item -ItemType Directory -Force -Path $PreviewDir | Out-Null

function Save-BlackjackBitmapIfChanged {
    param(
        [Parameter(Mandatory)]
        [System.Drawing.Bitmap]$Bitmap,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $stream = [System.IO.MemoryStream]::new()
    try {
        $Bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
        $generated = $stream.ToArray()
        if (Test-Path -LiteralPath $Path) {
            $existing = [System.IO.File]::ReadAllBytes($Path)
            $isSame = $existing.Length -eq $generated.Length
            for ($index = 0; $isSame -and $index -lt $generated.Length; $index++) {
                if ($existing[$index] -ne $generated[$index]) {
                    $isSame = $false
                }
            }
            if ($isSame) {
                return
            }
        }

        [System.IO.File]::WriteAllBytes($Path, $generated)
    }
    finally {
        $stream.Dispose()
    }
}

function New-BlackjackRoundedPath {
    param(
        [Parameter(Mandatory)]
        [System.Drawing.RectangleF]$Rectangle,
        [float]$Radius = 12
    )

    $diameter = $Radius * 2
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $path.AddArc($Rectangle.X, $Rectangle.Y, $diameter, $diameter, 180, 90)
    $path.AddArc($Rectangle.Right - $diameter, $Rectangle.Y, $diameter, $diameter, 270, 90)
    $path.AddArc($Rectangle.Right - $diameter, $Rectangle.Bottom - $diameter, $diameter, $diameter, 0, 90)
    $path.AddArc($Rectangle.X, $Rectangle.Bottom - $diameter, $diameter, $diameter, 90, 90)
    $path.CloseFigure()
    return $path
}

function New-BlackjackPanelBitmap {
    param([Parameter(Mandatory)][string]$Path)

    $bitmap = [System.Drawing.Bitmap]::new(
        1024,
        1024,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $graphics.Clear([System.Drawing.Color]::Transparent)

        $shadowRect = [System.Drawing.RectangleF]::new(46, 30, 932, 962)
        $panelRect = [System.Drawing.RectangleF]::new(54, 34, 916, 950)
        $innerRect = [System.Drawing.RectangleF]::new(73, 154, 878, 646)
        $shadowPath = New-BlackjackRoundedPath -Rectangle $shadowRect -Radius 28
        $panelPath = New-BlackjackRoundedPath -Rectangle $panelRect -Radius 24
        $innerPath = New-BlackjackRoundedPath -Rectangle $innerRect -Radius 28
        $shadowBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(104, 0, 0, 0))
        $panelBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
            $panelRect,
            [System.Drawing.Color]::FromArgb(252, 18, 39, 36),
            [System.Drawing.Color]::FromArgb(252, 6, 18, 22),
            90)
        $feltBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
            $innerRect,
            [System.Drawing.Color]::FromArgb(252, 22, 93, 72),
            [System.Drawing.Color]::FromArgb(252, 8, 48, 45),
            90)
        $borderPen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(230, 209, 169, 83),
            2.5)
        $innerBorderPen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(115, 235, 198, 116),
            1.5)
        $goldBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(255, 235, 197, 115))
        $softGoldBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(190, 217, 178, 96))
        $whiteBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(255, 250, 246, 231))
        $mutedBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(220, 175, 198, 188))
        $redBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(255, 235, 118, 103))
        $dividerPen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(76, 235, 198, 116),
            1)
        $tableLinePen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(42, 248, 230, 184),
            1.5)
        $titleFont = [System.Drawing.Font]::new(
            "Georgia",
            38,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $labelFont = [System.Drawing.Font]::new(
            "Segoe UI Semibold",
            17,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $smallFont = [System.Drawing.Font]::new(
            "Segoe UI",
            14,
            [System.Drawing.FontStyle]::Regular,
            [System.Drawing.GraphicsUnit]::Pixel)
        $microFont = [System.Drawing.Font]::new(
            "Segoe UI Semibold",
            11,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $buttonFont = [System.Drawing.Font]::new(
            "Segoe UI Semibold",
            25,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $chipFont = [System.Drawing.Font]::new(
            "Georgia",
            32,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $suitFont = [System.Drawing.Font]::new(
            "Segoe UI Symbol",
            58,
            [System.Drawing.FontStyle]::Regular,
            [System.Drawing.GraphicsUnit]::Pixel)

        try {
            $graphics.FillPath($shadowBrush, $shadowPath)
            $graphics.FillPath($panelBrush, $panelPath)
            $graphics.DrawPath($borderPen, $panelPath)

            $graphics.FillPath($feltBrush, $innerPath)
            $graphics.DrawPath($innerBorderPen, $innerPath)

            $cornerPen = [System.Drawing.Pen]::new(
                [System.Drawing.Color]::FromArgb(120, 235, 197, 115),
                2)
            try {
                $graphics.DrawLine($cornerPen, 78, 58, 120, 58)
                $graphics.DrawLine($cornerPen, 78, 58, 78, 100)
                $graphics.DrawLine($cornerPen, 904, 58, 946, 58)
                $graphics.DrawLine($cornerPen, 946, 58, 946, 100)
                $graphics.DrawLine($cornerPen, 78, 940, 78, 964)
                $graphics.DrawLine($cornerPen, 78, 964, 102, 964)
                $graphics.DrawLine($cornerPen, 922, 964, 946, 964)
                $graphics.DrawLine($cornerPen, 946, 940, 946, 964)
            }
            finally {
                $cornerPen.Dispose()
            }

            $chipOuter = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(235, 9, 29, 31))
            $chipInner = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(255, 27, 78, 64))
            $chipPen = [System.Drawing.Pen]::new(
                [System.Drawing.Color]::FromArgb(230, 235, 197, 115),
                2)
            try {
                $graphics.FillEllipse($chipOuter, 86, 59, 68, 68)
                $graphics.FillEllipse($chipInner, 92, 65, 56, 56)
                $graphics.DrawEllipse($chipPen, 86, 59, 68, 68)
                $graphics.DrawString("21", $chipFont, $goldBrush, 100, 75)
            }
            finally {
                $chipPen.Dispose()
                $chipInner.Dispose()
                $chipOuter.Dispose()
            }

            $graphics.DrawString("BLACKJACK", $titleFont, $whiteBrush, 174, 58)
            $graphics.DrawString(
                "PRIVATE TABLE  •  1 DECK  •  DEALER STANDS ON 17",
                $smallFont,
                $mutedBrush,
                177,
                108)
            $graphics.DrawString("R  /  ESC", $microFont, $mutedBrush, 851, 77)
            $graphics.DrawString("CLOSE", $microFont, $softGoldBrush, 859, 96)

            $suitBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(20, 246, 229, 187))
            $suitRedBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(22, 255, 140, 124))
            try {
                $graphics.DrawString("♠", $suitFont, $suitBrush, 814, 197)
                $graphics.DrawString("♣", $suitFont, $suitBrush, 862, 202)
                $graphics.DrawString("♥", $suitFont, $suitRedBrush, 817, 522)
                $graphics.DrawString("♦", $suitFont, $suitRedBrush, 867, 526)
            }
            finally {
                $suitRedBrush.Dispose()
                $suitBrush.Dispose()
            }

            $graphics.DrawArc($tableLinePen, 270, 216, 650, 210, 196, 148)
            $graphics.DrawArc($tableLinePen, 270, 529, 650, 210, 196, 148)
            $graphics.DrawLine($dividerPen, 102, 468, 922, 468)

            $labelBackBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(175, 5, 34, 34))
            foreach ($labelInfo in @(
                    @{ Rect = [System.Drawing.RectangleF]::new(103, 180, 116, 36); Text = "DEALER"; X = 128; Y = 188; Brush = $goldBrush },
                    @{ Rect = [System.Drawing.RectangleF]::new(103, 493, 139, 36); Text = "YOUR HAND"; X = 119; Y = 501; Brush = $whiteBrush })) {
                $labelPath = New-BlackjackRoundedPath -Rectangle $labelInfo.Rect -Radius 18
                try {
                    $graphics.FillPath($labelBackBrush, $labelPath)
                    $graphics.DrawString(
                        $labelInfo.Text,
                        $labelFont,
                        $labelInfo.Brush,
                        $labelInfo.X,
                        $labelInfo.Y)
                }
                finally {
                    $labelPath.Dispose()
                }
            }
            $labelBackBrush.Dispose()

            $valueOuterBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(200, 5, 27, 28))
            $valueInnerBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(210, 14, 54, 48))
            $valuePen = [System.Drawing.Pen]::new(
                [System.Drawing.Color]::FromArgb(170, 235, 197, 115),
                2)
            try {
                foreach ($centerY in @(316, 628)) {
                    $graphics.FillEllipse($valueOuterBrush, 108, $centerY - 56, 112, 112)
                    $graphics.FillEllipse($valueInnerBrush, 116, $centerY - 48, 96, 96)
                    $graphics.DrawEllipse($valuePen, 108, $centerY - 56, 112, 112)
                    $graphics.DrawString("HAND VALUE", $microFont, $mutedBrush, 130, $centerY + 25)
                }
            }
            finally {
                $valuePen.Dispose()
                $valueInnerBrush.Dispose()
                $valueOuterBrush.Dispose()
            }

            $cardRailBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(58, 1, 18, 19))
            try {
                $graphics.FillEllipse($cardRailBrush, 244, 399, 648, 42)
                $graphics.FillEllipse($cardRailBrush, 244, 712, 648, 42)
            }
            finally {
                $cardRailBrush.Dispose()
            }

            $statusRect = [System.Drawing.RectangleF]::new(346, 738, 332, 56)
            $statusPath = New-BlackjackRoundedPath -Rectangle $statusRect -Radius 28
            $statusBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(220, 5, 30, 30))
            $statusPen = [System.Drawing.Pen]::new(
                [System.Drawing.Color]::FromArgb(105, 235, 197, 115),
                1.5)
            try {
                $graphics.FillPath($statusBrush, $statusPath)
                $graphics.DrawPath($statusPen, $statusPath)
            }
            finally {
                $statusPen.Dispose()
                $statusBrush.Dispose()
                $statusPath.Dispose()
            }

            $graphics.DrawString(
                "AIM TO CHOOSE   •   E / MOUSE1 SELECT",
                $smallFont,
                $mutedBrush,
                365,
                810)

            $hitRect = [System.Drawing.RectangleF]::new(96, 842, 386, 91)
            $standRect = [System.Drawing.RectangleF]::new(542, 842, 386, 91)
            $hitPath = New-BlackjackRoundedPath -Rectangle $hitRect -Radius 22
            $standPath = New-BlackjackRoundedPath -Rectangle $standRect -Radius 22
            $hitBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
                $hitRect,
                [System.Drawing.Color]::FromArgb(255, 37, 118, 86),
                [System.Drawing.Color]::FromArgb(255, 13, 65, 55),
                90)
            $standBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
                $standRect,
                [System.Drawing.Color]::FromArgb(255, 125, 57, 50),
                [System.Drawing.Color]::FromArgb(255, 70, 28, 31),
                90)
            $buttonPen = [System.Drawing.Pen]::new(
                [System.Drawing.Color]::FromArgb(155, 238, 203, 128),
                1.5)
            try {
                $graphics.FillPath($hitBrush, $hitPath)
                $graphics.FillPath($standBrush, $standPath)
                $graphics.DrawPath($buttonPen, $hitPath)
                $graphics.DrawPath($buttonPen, $standPath)
            }
            finally {
                $buttonPen.Dispose()
                $standBrush.Dispose()
                $hitBrush.Dispose()
                $standPath.Dispose()
                $hitPath.Dispose()
            }

            $buttonIconBrush = [System.Drawing.SolidBrush]::new(
                [System.Drawing.Color]::FromArgb(54, 255, 255, 255))
            try {
                $graphics.FillEllipse($buttonIconBrush, 119, 861, 52, 52)
                $graphics.FillEllipse($buttonIconBrush, 565, 861, 52, 52)
            }
            finally {
                $buttonIconBrush.Dispose()
            }
            $graphics.DrawString("+", $buttonFont, $whiteBrush, 132, 870)
            $graphics.DrawString("✓", $buttonFont, $whiteBrush, 575, 869)
            $graphics.DrawString("HIT", $buttonFont, $whiteBrush, 193, 852)
            $graphics.DrawString("Take another card", $smallFont, $mutedBrush, 194, 891)
            $graphics.DrawString("STAND", $buttonFont, $whiteBrush, 639, 852)
            $graphics.DrawString("Lock in your hand", $smallFont, $mutedBrush, 640, 891)
        }
        finally {
            $suitFont.Dispose()
            $chipFont.Dispose()
            $buttonFont.Dispose()
            $microFont.Dispose()
            $smallFont.Dispose()
            $labelFont.Dispose()
            $titleFont.Dispose()
            $tableLinePen.Dispose()
            $dividerPen.Dispose()
            $redBrush.Dispose()
            $mutedBrush.Dispose()
            $whiteBrush.Dispose()
            $softGoldBrush.Dispose()
            $goldBrush.Dispose()
            $innerBorderPen.Dispose()
            $borderPen.Dispose()
            $feltBrush.Dispose()
            $panelBrush.Dispose()
            $shadowBrush.Dispose()
            $innerPath.Dispose()
            $panelPath.Dispose()
            $shadowPath.Dispose()
        }

        Save-BlackjackBitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function New-BlackjackHighlightBitmap {
    param(
        [ValidateSet(0, 1)]
        [int]$ButtonIndex,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(
        1024,
        1024,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.Clear([System.Drawing.Color]::Transparent)
        $x = if ($ButtonIndex -eq 0) { 96 } else { 542 }
        $rect = [System.Drawing.RectangleF]::new($x, 842, 386, 91)
        $highlightPath = New-BlackjackRoundedPath -Rectangle $rect -Radius 22
        $outerGlowPen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(30, 255, 207, 100),
            16)
        $innerGlowPen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(92, 255, 218, 128),
            8)
        $edgePen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(255, 255, 231, 166),
            3)
        try {
            $graphics.DrawPath($outerGlowPen, $highlightPath)
            $graphics.DrawPath($innerGlowPen, $highlightPath)
            $graphics.DrawPath($edgePen, $highlightPath)
        }
        finally {
            $edgePen.Dispose()
            $innerGlowPen.Dispose()
            $outerGlowPen.Dispose()
            $highlightPath.Dispose()
        }

        Save-BlackjackBitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function New-BlackjackCardFrame {
    param(
        [Parameter(Mandatory)]
        [System.Drawing.Image]$SourceDeck,
        [ValidateRange(0, 4)]
        [int]$Row,
        [ValidateRange(0, 12)]
        [int]$Column,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(
        512,
        512,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.Clear([System.Drawing.Color]::Transparent)
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $graphics.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $sourceX = ($Column * 207) + 1
        $sourceY = ($Row * 283) + 1
        $sourceRect = [System.Drawing.Rectangle]::new($sourceX, $sourceY, 205, 281)
        $destinationRect = [System.Drawing.Rectangle]::new(171, 112, 170, 233)
        $farShadowRect = [System.Drawing.RectangleF]::new(181, 123, 170, 233)
        $nearShadowRect = [System.Drawing.RectangleF]::new(177, 118, 170, 233)
        $frameRect = [System.Drawing.RectangleF]::new(168, 109, 176, 239)
        $farShadowPath = New-BlackjackRoundedPath -Rectangle $farShadowRect -Radius 7
        $nearShadowPath = New-BlackjackRoundedPath -Rectangle $nearShadowRect -Radius 7
        $framePath = New-BlackjackRoundedPath -Rectangle $frameRect -Radius 7
        $farShadowBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(55, 0, 0, 0))
        $nearShadowBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(88, 0, 0, 0))
        $frameBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(210, 235, 197, 115))
        try {
            $graphics.FillPath($farShadowBrush, $farShadowPath)
            $graphics.FillPath($nearShadowBrush, $nearShadowPath)
            $graphics.FillPath($frameBrush, $framePath)
        }
        finally {
            $frameBrush.Dispose()
            $nearShadowBrush.Dispose()
            $farShadowBrush.Dispose()
            $framePath.Dispose()
            $nearShadowPath.Dispose()
            $farShadowPath.Dispose()
        }
        $graphics.DrawImage(
            $SourceDeck,
            $destinationRect,
            $sourceRect,
            [System.Drawing.GraphicsUnit]::Pixel)
        Save-BlackjackBitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function New-BlackjackTransparentBitmap {
    param(
        [int]$Size,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(
        $Size,
        $Size,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    try {
        Save-BlackjackBitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $bitmap.Dispose()
    }
}

function New-BlackjackScoreFrame {
    param(
        [Parameter(Mandatory)]
        [string]$Text,
        [bool]$IsStatus,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $bitmap = [System.Drawing.Bitmap]::new(
        512,
        512,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.Clear([System.Drawing.Color]::Transparent)
        $fontSize = if ($IsStatus) { 29 } else { 60 }
        $font = [System.Drawing.Font]::new(
            $(if ($IsStatus) { "Segoe UI Semibold" } else { "Georgia" }),
            $fontSize,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $brush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(255, 250, 237, 198))
        $shadowBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(150, 0, 0, 0))
        try {
            $size = $graphics.MeasureString($Text, $font)
            $x = 256.0 - ($size.Width * 0.5)
            $y = 256.0 - ($size.Height * 0.5)
            $graphics.DrawString(
                $Text,
                $font,
                $shadowBrush,
                $x + 2,
                $y + 3)
            $graphics.DrawString(
                $Text,
                $font,
                $brush,
                $x,
                $y)
        }
        finally {
            $shadowBrush.Dispose()
            $brush.Dispose()
            $font.Dispose()
        }

        Save-BlackjackBitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function New-BlackjackOutcomeFrame {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,
        [ValidateSet("Hidden", "Blackjack", "Win", "Lose", "Push", "Bust")]
        [string]$Style,
        [Parameter(Mandatory)]
        [string]$Path
    )

    if ($Style -eq "Hidden") {
        New-BlackjackTransparentBitmap -Size 512 -Path $Path
        return
    }

    $bitmap = [System.Drawing.Bitmap]::new(
        512,
        512,
        [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
    try {
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
        $graphics.Clear([System.Drawing.Color]::Transparent)

        $palette = switch ($Style) {
            "Blackjack" {
                @(
                    [System.Drawing.Color]::FromArgb(250, 123, 87, 24),
                    [System.Drawing.Color]::FromArgb(250, 45, 31, 52),
                    [System.Drawing.Color]::FromArgb(255, 255, 222, 135))
            }
            "Win" {
                @(
                    [System.Drawing.Color]::FromArgb(250, 29, 126, 86),
                    [System.Drawing.Color]::FromArgb(250, 7, 54, 49),
                    [System.Drawing.Color]::FromArgb(255, 255, 225, 143))
            }
            "Push" {
                @(
                    [System.Drawing.Color]::FromArgb(250, 54, 93, 119),
                    [System.Drawing.Color]::FromArgb(250, 18, 44, 59),
                    [System.Drawing.Color]::FromArgb(255, 202, 226, 235))
            }
            default {
                @(
                    [System.Drawing.Color]::FromArgb(250, 137, 55, 48),
                    [System.Drawing.Color]::FromArgb(250, 61, 24, 30),
                    [System.Drawing.Color]::FromArgb(255, 255, 190, 160))
            }
        }

        $glowBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(
                26,
                $palette[2].R,
                $palette[2].G,
                $palette[2].B))
        $shadowBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(105, 0, 0, 0))
        $borderPen = [System.Drawing.Pen]::new($palette[2], 2.5)
        $softPen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(
                142,
                $palette[2].R,
                $palette[2].G,
                $palette[2].B),
            3)
        $whitePen = [System.Drawing.Pen]::new(
            [System.Drawing.Color]::FromArgb(210, 255, 249, 232),
            2.5)
        $whiteBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(255, 255, 249, 232))
        $accentBrush = [System.Drawing.SolidBrush]::new($palette[2])
        $darkBrush = [System.Drawing.SolidBrush]::new(
            [System.Drawing.Color]::FromArgb(205, 7, 25, 25))
        $labelFont = [System.Drawing.Font]::new(
            "Segoe UI Semibold",
            14,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $resultFontSize = if ($Text.Length -gt 11) {
            32
        }
        elseif ($Text.Length -gt 9) {
            36
        }
        else {
            45
        }
        $resultFont = [System.Drawing.Font]::new(
            $(if ($Style -in @("Lose", "Bust")) { "Segoe UI Semibold" } else { "Georgia" }),
            $resultFontSize,
            [System.Drawing.FontStyle]::Bold,
            [System.Drawing.GraphicsUnit]::Pixel)
        $bannerBrush = $null
        $bannerPath = $null
        try {
            $isCelebration = $Style -in @("Win", "Blackjack")
            $isDefeat = $Style -in @("Lose", "Bust")
            $label = switch ($Style) {
                "Blackjack" { "NATURAL 21" }
                "Win" { "NICE HAND" }
                "Lose" { "ROUND LOST" }
                "Bust" { "OVER 21" }
                default { "EVEN HAND" }
            }

            if ($isCelebration) {
                $graphics.FillEllipse($glowBrush, 104, 142, 304, 228)

                foreach ($ray in @(
                        @(256, 164, 256, 123),
                        @(256, 348, 256, 389),
                        @(118, 256, 79, 256),
                        @(394, 256, 433, 256),
                        @(153, 185, 126, 154),
                        @(359, 185, 386, 154),
                        @(153, 327, 126, 358),
                        @(359, 327, 386, 358))) {
                    $graphics.DrawLine(
                        $softPen,
                        $ray[0],
                        $ray[1],
                        $ray[2],
                        $ray[3])
                }

                $shadowPoints = [System.Drawing.PointF[]]@(
                    [System.Drawing.PointF]::new(103, 218),
                    [System.Drawing.PointF]::new(133, 198),
                    [System.Drawing.PointF]::new(383, 198),
                    [System.Drawing.PointF]::new(413, 218),
                    [System.Drawing.PointF]::new(395, 306),
                    [System.Drawing.PointF]::new(352, 323),
                    [System.Drawing.PointF]::new(164, 323),
                    [System.Drawing.PointF]::new(121, 306)
                )
                $bannerPoints = [System.Drawing.PointF[]]@(
                    [System.Drawing.PointF]::new(99, 212),
                    [System.Drawing.PointF]::new(129, 192),
                    [System.Drawing.PointF]::new(379, 192),
                    [System.Drawing.PointF]::new(409, 212),
                    [System.Drawing.PointF]::new(391, 300),
                    [System.Drawing.PointF]::new(348, 317),
                    [System.Drawing.PointF]::new(160, 317),
                    [System.Drawing.PointF]::new(117, 300)
                )
                $bannerRect = [System.Drawing.RectangleF]::new(99, 192, 310, 125)
                $bannerBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
                    $bannerRect,
                    $palette[0],
                    $palette[1],
                    32)
                $graphics.FillPolygon($shadowBrush, $shadowPoints)
                $graphics.FillPolygon($bannerBrush, $bannerPoints)
                $graphics.DrawPolygon($borderPen, $bannerPoints)

                foreach ($sparkle in @(
                        @(84, 187, 9),
                        @(429, 184, 7),
                        @(76, 322, 6),
                        @(437, 326, 10))) {
                    $graphics.DrawLine(
                        $whitePen,
                        $sparkle[0],
                        $sparkle[1] - $sparkle[2],
                        $sparkle[0],
                        $sparkle[1] + $sparkle[2])
                    $graphics.DrawLine(
                        $whitePen,
                        $sparkle[0] - $sparkle[2],
                        $sparkle[1],
                        $sparkle[0] + $sparkle[2],
                        $sparkle[1])
                }
                foreach ($confetti in @(
                        @(108, 155, 120, 169),
                        @(405, 146, 393, 162),
                        @(70, 274, 85, 267),
                        @(442, 278, 428, 270),
                        @(174, 364, 181, 379),
                        @(338, 365, 330, 379))) {
                    $graphics.DrawLine(
                        $borderPen,
                        $confetti[0],
                        $confetti[1],
                        $confetti[2],
                        $confetti[3])
                }
                $labelY = 211
                $textY = 239
            }
            elseif ($isDefeat) {
                $graphics.FillEllipse($glowBrush, 108, 170, 296, 190)
                $bannerRect = [System.Drawing.RectangleF]::new(88, 211, 336, 108)
                $shadowRect = [System.Drawing.RectangleF]::new(92, 217, 336, 108)
                $shadowPath = New-BlackjackRoundedPath -Rectangle $shadowRect -Radius 22
                $bannerPath = New-BlackjackRoundedPath -Rectangle $bannerRect -Radius 22
                $bannerBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
                    $bannerRect,
                    $palette[0],
                    $palette[1],
                    90)
                $graphics.FillPath($shadowBrush, $shadowPath)
                $graphics.FillPath($bannerBrush, $bannerPath)
                $graphics.DrawPath($borderPen, $bannerPath)
                $shadowPath.Dispose()

                foreach ($mark in @(
                        @(62, 230, 80, 236),
                        @(62, 256, 78, 256),
                        @(62, 282, 80, 276),
                        @(450, 230, 432, 236),
                        @(450, 256, 434, 256),
                        @(450, 282, 432, 276))) {
                    $graphics.DrawLine(
                        $softPen,
                        $mark[0],
                        $mark[1],
                        $mark[2],
                        $mark[3])
                }
                foreach ($offset in @(0, 22)) {
                    $graphics.DrawLine($softPen, 236 + $offset, 341, 256 + $offset, 359)
                    $graphics.DrawLine($softPen, 256 + $offset, 359, 276 + $offset, 341)
                }
                $labelY = 225
                $textY = 252
            }
            else {
                $bannerRect = [System.Drawing.RectangleF]::new(105, 214, 302, 100)
                $bannerPath = New-BlackjackRoundedPath -Rectangle $bannerRect -Radius 42
                $bannerBrush = [System.Drawing.Drawing2D.LinearGradientBrush]::new(
                    $bannerRect,
                    $palette[0],
                    $palette[1],
                    25)
                $graphics.FillPath($bannerBrush, $bannerPath)
                $graphics.DrawPath($borderPen, $bannerPath)
                $graphics.FillEllipse($accentBrush, 119, 257, 8, 8)
                $graphics.FillEllipse($accentBrush, 385, 257, 8, 8)
                $labelY = 226
                $textY = 251
            }

            $labelSize = $graphics.MeasureString($label, $labelFont)
            $graphics.DrawString(
                $label,
                $labelFont,
                $accentBrush,
                256.0 - ($labelSize.Width * 0.5),
                $labelY)

            $textSize = $graphics.MeasureString($Text, $resultFont)
            $shadowOffset = if ($isDefeat) { 1.5 } else { 2.5 }
            $graphics.DrawString(
                $Text,
                $resultFont,
                $darkBrush,
                256.0 - ($textSize.Width * 0.5) + $shadowOffset,
                $textY + $shadowOffset)
            $graphics.DrawString(
                $Text,
                $resultFont,
                $whiteBrush,
                256.0 - ($textSize.Width * 0.5),
                $textY)
        }
        finally {
            if ($null -ne $bannerPath) {
                $bannerPath.Dispose()
            }
            if ($null -ne $bannerBrush) {
                $bannerBrush.Dispose()
            }
            $resultFont.Dispose()
            $labelFont.Dispose()
            $darkBrush.Dispose()
            $accentBrush.Dispose()
            $whiteBrush.Dispose()
            $whitePen.Dispose()
            $softPen.Dispose()
            $borderPen.Dispose()
            $shadowBrush.Dispose()
            $glowBrush.Dispose()
        }

        Save-BlackjackBitmapIfChanged -Bitmap $bitmap -Path $Path
    }
    finally {
        $graphics.Dispose()
        $bitmap.Dispose()
    }
}

function New-BlackjackTextureDefinition {
    param(
        [Parameter(Mandatory)]
        [string]$TextureName,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $content = Expand-Template `
        -RelativePath "materials/texture.vtex.tmpl" `
        -Values @{ TEXTURE_NAME = $TextureName }
    Save-TextFileIfChanged -Content $content -Path $Path
}

function New-SingleFrameSequenceDefinition {
    param(
        [Parameter(Mandatory)]
        [string]$FrameName,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $content = Expand-Template `
        -RelativePath "materials/sequence_single.mks.tmpl" `
        -Values @{ FRAME_NAME = $FrameName }
    Save-TextFileIfChanged -Content $content -Path $Path
}

function Expand-BlackjackDynamicSprite {
    param(
        [Parameter(Mandatory)]
        [string]$TextureResource,
        [string]$VisibilityOperator = "",
        [double]$CenterXOffset = 0.0,
        [double]$CenterYOffset = 0.0,
        [double]$DepthSortBias = 0.0
    )

    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    $operator = if ([string]::IsNullOrEmpty($VisibilityOperator)) {
        ""
    }
    else {
        $VisibilityOperator.TrimEnd("`r", "`n") + [System.Environment]::NewLine
    }
    $content = Expand-Template `
        -RelativePath "particles/dynamic_text_demo_sprite.vpcf.tmpl" `
        -Values @{
            TEXTURE_RESOURCE = $TextureResource
            VISIBILITY_OPERATOR = $operator
            CENTER_X_OUTPUT0 = (-5.0 + $CenterXOffset).ToString("0.000000", $culture)
            CENTER_X_OUTPUT1 = (5.0 + $CenterXOffset).ToString("0.000000", $culture)
            CENTER_Y_OUTPUT0 = (-5.0 + $CenterYOffset).ToString("0.000000", $culture)
            CENTER_Y_OUTPUT1 = (5.0 + $CenterYOffset).ToString("0.000000", $culture)
        }
    $depthSortLine = "`tm_flDepthSortBias = " +
        $DepthSortBias.ToString("0.000000", $culture)
    return $content.Replace(
        "`tm_bInfiniteBounds = true",
        "`tm_bInfiniteBounds = true" +
            [System.Environment]::NewLine +
            $depthSortLine)
}

function Expand-BlackjackSequenceSprite {
    param(
        [Parameter(Mandatory)]
        [string]$TextureResource,
        [Parameter(Mandatory)]
        [int]$SequenceControlPoint,
        [Parameter(Mandatory)]
        [int]$SequenceVectorComponent,
        [Parameter(Mandatory)]
        [double]$CenterXOffset,
        [Parameter(Mandatory)]
        [double]$CenterYOffset
    )

    $culture = [System.Globalization.CultureInfo]::InvariantCulture
    $sequenceOperator = Expand-Template `
        -RelativePath "particles/particle_ui_atlas_sequence.vpcf.fragment" `
        -Values @{
            SEQUENCE_CONTROL_POINT = $SequenceControlPoint
            SEQUENCE_VECTOR_COMPONENT = $SequenceVectorComponent
        }
    $content = Expand-Template `
        -RelativePath "particles/particle_ui_atlas_sprite.vpcf.tmpl" `
        -Values @{
            TEXTURE_RESOURCE = $TextureResource
            SEQUENCE_OPERATOR = $sequenceOperator.TrimEnd("`r", "`n") + [System.Environment]::NewLine
            CENTER_X_OUTPUT0 = (-5.0 + $CenterXOffset).ToString("0.000000", $culture)
            CENTER_X_OUTPUT1 = (5.0 + $CenterXOffset).ToString("0.000000", $culture)
            CENTER_Y_OUTPUT0 = (-5.0 + $CenterYOffset).ToString("0.000000", $culture)
            CENTER_Y_OUTPUT1 = (5.0 + $CenterYOffset).ToString("0.000000", $culture)
        }

    # The panel atlas is 1024x1024 while card/score atlases use 512x512
    # frames. A shared world-space sprite size therefore doubles the child
    # artwork in-game even though the offline pixel composite looks correct.
    # Map CP34.x to half size for these 512px sequence sprites.
    $sizePattern = '(?ms)\t\t\tm_flMinSize =\s*\{\s*' +
        'm_nType = "PF_TYPE_CONTROL_POINT_COMPONENT"\s*' +
        'm_flLiteralValue = 0\.020000\s*' +
        'm_nControlPoint = 34\s*' +
        'm_nVectorComponent = 0\s*\}'
    $sizeReplacement = @"
			m_flMinSize =
			{
				m_nType = "PF_TYPE_CONTROL_POINT_COMPONENT"
				m_nMapType = "PF_MAP_TYPE_REMAP"
				m_nControlPoint = 34
				m_nVectorComponent = 0
				m_flInput0 = 0.000000
				m_flInput1 = 2.000000
				m_flOutput0 = 0.000000
				m_flOutput1 = 1.000000
			}
"@
    if (![regex]::IsMatch($content, $sizePattern)) {
        throw "Blackjack sequence sprite template is missing the expected size block."
    }
    return [regex]::Replace($content, $sizePattern, $sizeReplacement, 1)
}

function Add-BlackjackChildren {
    param(
        [Parameter(Mandatory)]
        [string]$Content,
        [Parameter(Mandatory)]
        [string[]]$ChildNames
    )

    $childRefs = @(
        foreach ($childName in $ChildNames) {
            (Expand-Template `
                -RelativePath "particles/child_ref.vpcf.fragment" `
                -Values @{ CHILD_RESOURCE = $childName }).TrimEnd("`r", "`n")
        }
    ) -join [System.Environment]::NewLine
    $childrenBlock = Expand-Template `
        -RelativePath "particles/children.vpcf.fragment" `
        -Values @{ CHILD_REFS = $childRefs }
    if (![regex]::IsMatch($Content, '\r?\n}\s*$')) {
        throw "Blackjack root particle template is missing its closing brace."
    }

    return [regex]::Replace(
        $Content,
        '\r?\n}\s*$',
        [System.Environment]::NewLine +
            $childrenBlock.TrimEnd("`r", "`n") +
            [System.Environment]::NewLine +
            "}",
        1)
}

function New-BlackjackRootParticle {
    param(
        [Parameter(Mandatory)]
        [string]$TextureName,
        [Parameter(Mandatory)]
        [string[]]$ChildNames,
        [double]$DepthSortBias = 0.0,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $content = Expand-BlackjackDynamicSprite `
        -TextureResource "materials/swift_particle_menu/$TextureName.vtex" `
        -DepthSortBias $DepthSortBias
    $content = Add-BlackjackChildren -Content $content -ChildNames $ChildNames
    Save-TextFileIfChanged -Content $content -Path $Path
}

function New-BlackjackHighlightParticle {
    param(
        [ValidateRange(1, 2)]
        [int]$HoverIndex,
        [Parameter(Mandatory)]
        [string]$TextureName,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $visibility = Expand-Template `
        -RelativePath "particles/hover_visibility.vpcf.fragment" `
        -Values @{
            HOVER_TARGET = $HoverIndex.ToString(
                "0.000000",
                [System.Globalization.CultureInfo]::InvariantCulture)
            HOVER_MIN = ($HoverIndex - 0.25).ToString(
                "0.000000",
                [System.Globalization.CultureInfo]::InvariantCulture)
            HOVER_MAX = ($HoverIndex + 0.25).ToString(
                "0.000000",
                [System.Globalization.CultureInfo]::InvariantCulture)
        }
    $content = Expand-BlackjackDynamicSprite `
        -TextureResource "materials/swift_particle_menu/$TextureName.vtex" `
        -VisibilityOperator $visibility
    Save-TextFileIfChanged -Content $content -Path $Path
}

function New-BlackjackSequenceSlotParticle {
    param(
        [Parameter(Mandatory)]
        [string]$TextureName,
        [ValidateRange(0, 3)]
        [int]$SlotIndex,
        [Parameter(Mandatory)]
        [double]$CenterX,
        [Parameter(Mandatory)]
        [double]$CenterY,
        [Parameter(Mandatory)]
        [string]$Path
    )

    $controlPoint = if ($SlotIndex -lt 3) { 16 } else { 33 }
    $component = if ($SlotIndex -lt 3) { $SlotIndex } else { 2 }
    # Center offsets are measured in sprite-size units. Sequence children
    # render at half the panel sprite size, so double the normalized offsets
    # to preserve the 1024px blackjack_demo.png coordinates.
    $content = Expand-BlackjackSequenceSprite `
        -TextureResource "materials/swift_particle_menu/$TextureName.vtex" `
        -SequenceControlPoint $controlPoint `
        -SequenceVectorComponent $component `
        -CenterXOffset (($CenterX - 512.0) / 256.0) `
        -CenterYOffset ((512.0 - $CenterY) / 256.0)
    Save-TextFileIfChanged -Content $content -Path $Path
}

function New-BlackjackCardSequenceDefinition {
    param([Parameter(Mandatory)][string]$Path)

    $builder = [System.Text.StringBuilder]::new()
    for ($sequence = 0; $sequence -lt 52; $sequence++) {
        [void]$builder.AppendLine("sequence $sequence")
        [void]$builder.AppendLine()
        [void]$builder.AppendLine(("frame blackjack_card_{0:D2}.png 1" -f $sequence))
        [void]$builder.AppendLine()
    }
    [void]$builder.AppendLine("sequence 52")
    [void]$builder.AppendLine()
    [void]$builder.AppendLine("frame blackjack_card_back.png 1")
    [void]$builder.AppendLine()
    [void]$builder.AppendLine("sequence 53")
    [void]$builder.AppendLine()
    [void]$builder.AppendLine("frame blackjack_card_blank.png 1")
    Save-TextFileIfChanged -Content $builder.ToString() -Path $Path
}

function New-BlackjackScoreSequenceDefinition {
    param([Parameter(Mandatory)][string]$Path)

    $builder = [System.Text.StringBuilder]::new()
    for ($sequence = 0; $sequence -le 38; $sequence++) {
        [void]$builder.AppendLine("sequence $sequence")
        [void]$builder.AppendLine()
        [void]$builder.AppendLine(("frame blackjack_score_{0:D2}.png 1" -f $sequence))
        if ($sequence -lt 38) {
            [void]$builder.AppendLine()
        }
    }
    Save-TextFileIfChanged -Content $builder.ToString() -Path $Path
}

function New-BlackjackOutcomeSequenceDefinition {
    param([Parameter(Mandatory)][string]$Path)

    $builder = [System.Text.StringBuilder]::new()
    for ($sequence = 0; $sequence -le 5; $sequence++) {
        [void]$builder.AppendLine("sequence $sequence")
        [void]$builder.AppendLine()
        [void]$builder.AppendLine(("frame blackjack_outcome_{0:D2}.png 1" -f $sequence))
        if ($sequence -lt 5) {
            [void]$builder.AppendLine()
        }
    }
    Save-TextFileIfChanged -Content $builder.ToString() -Path $Path
}

function New-BlackjackPreview {
    param([Parameter(Mandatory)][string]$Path)

    $panel = [System.Drawing.Bitmap]::FromFile(
        (Join-Path $OutputDir "blackjack_panel.png"))
    $graphics = [System.Drawing.Graphics]::FromImage($panel)
    try {
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $previewCards = @(
            @{ File = "blackjack_card_00.png"; X = 318; Y = 304 },
            @{ File = "blackjack_card_back.png"; X = 420; Y = 304 },
            @{ File = "blackjack_card_08.png"; X = 318; Y = 616 },
            @{ File = "blackjack_card_45.png"; X = 420; Y = 616 }
        )
        foreach ($card in $previewCards) {
            $image = [System.Drawing.Image]::FromFile(
                (Join-Path $OutputDir $card.File))
            try {
                $graphics.DrawImage($image, $card.X - 256, $card.Y - 256, 512, 512)
            }
            finally {
                $image.Dispose()
            }
        }

        foreach ($score in @(
                @{ File = "blackjack_score_11.png"; X = 164; Y = 316 },
                @{ File = "blackjack_score_16.png"; X = 164; Y = 628 },
                @{ File = "blackjack_score_33.png"; X = 512; Y = 766 })) {
            $image = [System.Drawing.Image]::FromFile(
                (Join-Path $OutputDir $score.File))
            try {
                $graphics.DrawImage($image, $score.X - 256, $score.Y - 256, 512, 512)
            }
            finally {
                $image.Dispose()
            }
        }

        $highlight = [System.Drawing.Image]::FromFile(
            (Join-Path $OutputDir "blackjack_highlight_hit.png"))
        try {
            $graphics.DrawImage($highlight, 0, 0, 1024, 1024)
        }
        finally {
            $highlight.Dispose()
        }

        Save-BlackjackBitmapIfChanged -Bitmap $panel -Path $Path
    }
    finally {
        $graphics.Dispose()
        $panel.Dispose()
    }
}

function New-BlackjackOutcomePreview {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][int]$StatusSequence,
        [Parameter(Mandatory)][int]$OutcomeSequence
    )

    $preview = [System.Drawing.Bitmap]::FromFile(
        (Join-Path $PreviewDir "blackjack_demo.png"))
    $graphics = [System.Drawing.Graphics]::FromImage($preview)
    try {
        $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $panel = [System.Drawing.Image]::FromFile(
            (Join-Path $OutputDir "blackjack_panel.png"))
        try {
            $statusRect = [System.Drawing.Rectangle]::new(330, 730, 364, 72)
            $graphics.DrawImage(
                $panel,
                $statusRect,
                $statusRect,
                [System.Drawing.GraphicsUnit]::Pixel)
        }
        finally {
            $panel.Dispose()
        }

        $status = [System.Drawing.Image]::FromFile(
            (Join-Path $OutputDir ("blackjack_score_{0:D2}.png" -f $StatusSequence)))
        try {
            $graphics.DrawImage($status, 256, 510, 512, 512)
        }
        finally {
            $status.Dispose()
        }

        $outcome = [System.Drawing.Image]::FromFile(
            (Join-Path $OutputDir ("blackjack_outcome_{0:D2}.png" -f $OutcomeSequence)))
        try {
            $graphics.DrawImage($outcome, 256, 212, 512, 512)
        }
        finally {
            $outcome.Dispose()
        }

        Save-BlackjackBitmapIfChanged -Bitmap $preview -Path $Path
    }
    finally {
        $graphics.Dispose()
        $preview.Dispose()
    }
}

New-BlackjackPanelBitmap -Path (Join-Path $OutputDir "blackjack_panel.png")
New-BlackjackHighlightBitmap `
    -ButtonIndex 0 `
    -Path (Join-Path $OutputDir "blackjack_highlight_hit.png")
New-BlackjackHighlightBitmap `
    -ButtonIndex 1 `
    -Path (Join-Path $OutputDir "blackjack_highlight_stand.png")
New-BlackjackTransparentBitmap `
    -Size 4 `
    -Path (Join-Path $OutputDir "blackjack_transparent.png")

$sourceDeck = [System.Drawing.Image]::FromFile($sourceDeckFullPath)
try {
    if ($sourceDeck.Width -lt 2691 -or $sourceDeck.Height -lt 1415) {
        throw "Unexpected blackjack deck dimensions: $($sourceDeck.Width)x$($sourceDeck.Height)"
    }

    for ($row = 0; $row -lt 4; $row++) {
        for ($column = 0; $column -lt 13; $column++) {
            $sequence = ($row * 13) + $column
            New-BlackjackCardFrame `
                -SourceDeck $sourceDeck `
                -Row $row `
                -Column $column `
                -Path (Join-Path $OutputDir ("blackjack_card_{0:D2}.png" -f $sequence))
        }
    }
    New-BlackjackCardFrame `
        -SourceDeck $sourceDeck `
        -Row 4 `
        -Column 0 `
        -Path (Join-Path $OutputDir "blackjack_card_back.png")
}
finally {
    $sourceDeck.Dispose()
}
New-BlackjackTransparentBitmap `
    -Size 512 `
    -Path (Join-Path $OutputDir "blackjack_card_blank.png")

for ($score = 0; $score -le 31; $score++) {
    New-BlackjackScoreFrame `
        -Text $score.ToString([System.Globalization.CultureInfo]::InvariantCulture) `
        -IsStatus $false `
        -Path (Join-Path $OutputDir ("blackjack_score_{0:D2}.png" -f $score))
}
$statusFrames = [ordered]@{
    32 = "?"
    33 = "YOUR TURN"
    34 = "PLAY AGAIN?"
    35 = "PLAY AGAIN?"
    36 = "PLAY AGAIN?"
    37 = "PLAY AGAIN?"
    38 = "PLAY AGAIN?"
}
foreach ($entry in $statusFrames.GetEnumerator()) {
    New-BlackjackScoreFrame `
        -Text $entry.Value `
        -IsStatus $true `
        -Path (Join-Path $OutputDir ("blackjack_score_{0:D2}.png" -f $entry.Key))
}
$outcomeFrames = @(
    @{ Text = ""; Style = "Hidden" },
    @{ Text = "BLACKJACK!"; Style = "Blackjack" },
    @{ Text = "YOU WIN!"; Style = "Win" },
    @{ Text = "DEALER WINS"; Style = "Lose" },
    @{ Text = "PUSH"; Style = "Push" },
    @{ Text = "BUST!"; Style = "Bust" }
)
for ($index = 0; $index -lt $outcomeFrames.Count; $index++) {
    $frame = $outcomeFrames[$index]
    New-BlackjackOutcomeFrame `
        -Text $frame.Text `
        -Style $frame.Style `
        -Path (Join-Path $OutputDir ("blackjack_outcome_{0:D2}.png" -f $index))
}

foreach ($texture in @(
        "blackjack_panel",
        "blackjack_highlight_hit",
        "blackjack_highlight_stand",
        "blackjack_transparent",
        "blackjack_cards",
        "blackjack_scores",
        "blackjack_outcomes")) {
    New-BlackjackTextureDefinition `
        -TextureName $texture `
        -Path (Join-Path $OutputDir "$texture.vtex")
}
foreach ($texture in @(
        "blackjack_panel",
        "blackjack_highlight_hit",
        "blackjack_highlight_stand",
        "blackjack_transparent")) {
    New-SingleFrameSequenceDefinition `
        -FrameName "$texture.png" `
        -Path (Join-Path $OutputDir "$texture.mks")
}
New-BlackjackCardSequenceDefinition `
    -Path (Join-Path $OutputDir "blackjack_cards.mks")
New-BlackjackScoreSequenceDefinition `
    -Path (Join-Path $OutputDir "blackjack_scores.mks")
New-BlackjackOutcomeSequenceDefinition `
    -Path (Join-Path $OutputDir "blackjack_outcomes.mks")

New-BlackjackHighlightParticle `
    -HoverIndex 1 `
    -TextureName "blackjack_highlight_hit" `
    -Path (Join-Path $ParticleDir "blackjack_highlight_hit.vpcf")
New-BlackjackHighlightParticle `
    -HoverIndex 2 `
    -TextureName "blackjack_highlight_stand" `
    -Path (Join-Path $ParticleDir "blackjack_highlight_stand.vpcf")
New-BlackjackRootParticle `
    -TextureName "blackjack_panel" `
    -DepthSortBias 10 `
    -ChildNames @(
        "blackjack_highlight_hit.vpcf",
        "blackjack_highlight_stand.vpcf",
        "menu_cursor.vpcf") `
    -Path (Join-Path $ParticleDir "blackjack_hud_root.vpcf")

$cardCentersX = @(318, 398, 478, 558, 638, 718, 798, 878)
foreach ($owner in @("dealer", "player")) {
    $centerY = if ($owner -eq "dealer") { 304 } else { 616 }
    for ($index = 0; $index -lt 8; $index++) {
        New-BlackjackSequenceSlotParticle `
            -TextureName "blackjack_cards" `
            -SlotIndex ($index % 4) `
            -CenterX $cardCentersX[$index] `
            -CenterY $centerY `
            -Path (Join-Path $ParticleDir ("blackjack_{0}_card_{1}.vpcf" -f $owner, ($index + 1)))
    }

    for ($group = 0; $group -lt 2; $group++) {
        $childNames = @(
            for ($slot = 1; $slot -le 4; $slot++) {
                $cardNumber = ($group * 4) + $slot
                "blackjack_{0}_card_{1}.vpcf" -f $owner, $cardNumber
            }
        )
        New-BlackjackRootParticle `
            -TextureName "blackjack_transparent" `
            -DepthSortBias $(if ($group -eq 0) { 6 } else { 5 }) `
            -ChildNames $childNames `
            -Path (Join-Path $ParticleDir ("blackjack_{0}_cards_{1}_root.vpcf" -f $owner, ($group + 1)))
    }
}

# A dedicated foreground card lets HIT animate one new card independently.
# CP16.x selects its face while CP33.xy moves the carrier from the shoe to
# the exact player-hand slot. The persistent hand roots stay still and reveal
# the card only after this transition finishes.
New-BlackjackSequenceSlotParticle `
    -TextureName "blackjack_cards" `
    -SlotIndex 0 `
    -CenterX 512 `
    -CenterY 512 `
    -Path (Join-Path $ParticleDir "blackjack_deal_card.vpcf")
New-BlackjackRootParticle `
    -TextureName "blackjack_transparent" `
    -DepthSortBias 2 `
    -ChildNames @("blackjack_deal_card.vpcf") `
    -Path (Join-Path $ParticleDir "blackjack_deal_card_root.vpcf")

$scoreSlots = @(
    @{ Name = "dealer"; X = 164; Y = 316 },
    @{ Name = "player"; X = 164; Y = 628 },
    @{ Name = "status"; X = 512; Y = 766 }
)
for ($index = 0; $index -lt $scoreSlots.Count; $index++) {
    $slot = $scoreSlots[$index]
    New-BlackjackSequenceSlotParticle `
        -TextureName "blackjack_scores" `
        -SlotIndex $index `
        -CenterX $slot.X `
        -CenterY $slot.Y `
        -Path (Join-Path $ParticleDir ("blackjack_score_{0}.vpcf" -f $slot.Name))
}
New-BlackjackSequenceSlotParticle `
    -TextureName "blackjack_outcomes" `
    -SlotIndex 3 `
    -CenterX 512 `
    -CenterY 468 `
    -Path (Join-Path $ParticleDir "blackjack_score_outcome.vpcf")
New-BlackjackRootParticle `
    -TextureName "blackjack_transparent" `
    -DepthSortBias 4 `
    -ChildNames @(
        "blackjack_score_dealer.vpcf",
        "blackjack_score_player.vpcf",
        "blackjack_score_status.vpcf") `
    -Path (Join-Path $ParticleDir "blackjack_score_root.vpcf")
New-BlackjackRootParticle `
    -TextureName "blackjack_transparent" `
    -DepthSortBias 3 `
    -ChildNames @("blackjack_score_outcome.vpcf") `
    -Path (Join-Path $ParticleDir "blackjack_outcome_root.vpcf")

New-BlackjackPreview -Path (Join-Path $PreviewDir "blackjack_demo.png")
New-BlackjackOutcomePreview `
    -Path (Join-Path $PreviewDir "blackjack_result_demo.png") `
    -StatusSequence 35 `
    -OutcomeSequence 2
New-BlackjackOutcomePreview `
    -Path (Join-Path $PreviewDir "blackjack_loss_demo.png") `
    -StatusSequence 36 `
    -OutcomeSequence 3

Write-Host "Generated blackjack materials in $OutputDir"
Write-Host "Generated blackjack particles in $ParticleDir"
Write-Host "Blackjack preview: $(Join-Path $PreviewDir 'blackjack_demo.png')"
Write-Host "Blackjack result preview: $(Join-Path $PreviewDir 'blackjack_result_demo.png')"
Write-Host "Blackjack loss preview: $(Join-Path $PreviewDir 'blackjack_loss_demo.png')"
