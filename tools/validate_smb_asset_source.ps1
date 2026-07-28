# Validates the private local SMB extraction contract.
param(
    [string]$SourceDir = (Join-Path $PSScriptRoot "..\smb_asset_source")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    throw "PowerShell 7+ (pwsh) is required."
}

Add-Type -AssemblyName System.Drawing

$requiredTiles = @(
    "Empty",
    "Ground",
    "Brick",
    "QuestionCoin",
    "QuestionPower",
    "HiddenCoin",
    "HiddenOneUp",
    "UsedBlock",
    "HardBlock",
    "Pipe",
    "FlagPole",
    "Castle"
)

$requiredSprites = @(
    "PlayerSmallIdleRight",
    "PlayerSmallIdleLeft",
    "PlayerSmallRun1Right",
    "PlayerSmallRun1Left",
    "PlayerSmallRun2Right",
    "PlayerSmallRun2Left",
    "PlayerSmallRun3Right",
    "PlayerSmallRun3Left",
    "PlayerSmallJumpRight",
    "PlayerSmallJumpLeft",
    "PlayerLargeIdleRight",
    "PlayerLargeIdleLeft",
    "PlayerLargeRun1Right",
    "PlayerLargeRun1Left",
    "PlayerLargeRun2Right",
    "PlayerLargeRun2Left",
    "PlayerLargeRun3Right",
    "PlayerLargeRun3Left",
    "PlayerLargeJumpRight",
    "PlayerLargeJumpLeft",
    "PlayerFireIdleRight",
    "PlayerFireIdleLeft",
    "PlayerFireRun1Right",
    "PlayerFireRun1Left",
    "PlayerFireRun2Right",
    "PlayerFireRun2Left",
    "PlayerFireRun3Right",
    "PlayerFireRun3Left",
    "PlayerFireJumpRight",
    "PlayerFireJumpLeft",
    "PlayerSmallFlagpole1",
    "PlayerSmallFlagpole2",
    "PlayerSmallFlagpoleTurn",
    "PlayerLargeFlagpole1",
    "PlayerLargeFlagpole2",
    "PlayerLargeFlagpoleTurn",
    "PlayerFireFlagpole1",
    "PlayerFireFlagpole2",
    "PlayerFireFlagpoleTurn",
    "PlayerDeath",
    "GoombaWalk1",
    "GoombaWalk2",
    "GoombaSquashed",
    "KoopaWalk1Left",
    "KoopaWalk1Right",
    "KoopaWalk2Left",
    "KoopaWalk2Right",
    "KoopaShell",
    "Mushroom",
    "FireFlower1",
    "FireFlower2",
    "Star1",
    "Star2",
    "OneUp",
    "Coin1",
    "Coin2",
    "Coin3",
    "Fireball1",
    "Fireball2",
    "GoalFlag",
    "CastleFlag",
    "Firework1",
    "Firework2",
    "Firework3",
    "Score100",
    "Score400",
    "Score800",
    "Score2000",
    "Score5000"
)

$requiredSoundEvents = @(
    "JumpSmall",
    "Jump",
    "Stomp",
    "PlayerHurt",
    "PlayerDied",
    "CoinCollected",
    "BlockBumped",
    "BrickBroken",
    "PowerUpSpawned",
    "PowerUpCollected",
    "Fireball",
    "EnemyDefeated",
    "OneUp",
    "TimeWarning",
    "LevelCompleted",
    "TimeBonusTick",
    "Firework",
    "GameOver",
    "PauseToggled"
)

function Resolve-SourceAssetPath {
    param(
        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    if ([System.IO.Path]::IsPathRooted($RelativePath)) {
        throw "Asset paths must be relative to the source directory: $RelativePath"
    }

    $root = [System.IO.Path]::GetFullPath($SourceDir)
    $candidate = [System.IO.Path]::GetFullPath((Join-Path $root $RelativePath))
    $prefix = $root.TrimEnd(
        [System.IO.Path]::DirectorySeparatorChar,
        [System.IO.Path]::AltDirectorySeparatorChar) +
        [System.IO.Path]::DirectorySeparatorChar
    if (!$candidate.StartsWith(
            $prefix,
            [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Asset path escapes the source directory: $RelativePath"
    }
    if (!(Test-Path -LiteralPath $candidate -PathType Leaf)) {
        throw "Asset file not found: $candidate"
    }
    return $candidate
}

function Assert-PngDimensions {
    param(
        [Parameter(Mandatory)]
        [string]$Path,
        [Parameter(Mandatory)]
        [int]$Width,
        [Parameter(Mandatory)]
        [int]$Height,
        [Parameter(Mandatory)]
        [string]$Role
    )

    $bitmap = [System.Drawing.Bitmap]::new($Path)
    try {
        if ($bitmap.Width -ne $Width -or $bitmap.Height -ne $Height) {
            throw (
                "$Role must be ${Width}x${Height}px, but " +
                "'$Path' is $($bitmap.Width)x$($bitmap.Height).")
        }
    }
    finally {
        $bitmap.Dispose()
    }
}

$manifestPath = Join-Path $SourceDir "source_manifest.json"
if (!(Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "SMB source manifest not found: $manifestPath"
}

$manifest = Get-Content -Raw -LiteralPath $manifestPath |
    ConvertFrom-Json -Depth 100
if ($manifest.schemaVersion -ne 1) {
    throw "Unsupported SMB source schema: $($manifest.schemaVersion)"
}
if ([string]::IsNullOrWhiteSpace([string]$manifest.packId)) {
    throw "packId must be a non-empty identifier."
}

$backgroundPath = Resolve-SourceAssetPath -RelativePath ([string]$manifest.background)
Assert-PngDimensions `
    -Path $backgroundPath `
    -Width 256 `
    -Height 240 `
    -Role "background"
$backgroundBitmap = [System.Drawing.Bitmap]::new($backgroundPath)
try {
    $topLeft = $backgroundBitmap.GetPixel(0, 0)
    if ($topLeft.R -ne 148 -or
        $topLeft.G -ne 148 -or
        $topLeft.B -ne 255 -or
        $topLeft.A -ne 255) {
        throw (
            "overworld HUD rows must retain the NES sky color; got " +
            "RGBA($($topLeft.R),$($topLeft.G),$($topLeft.B),$($topLeft.A)).")
    }
}
finally {
    $backgroundBitmap.Dispose()
}

$hudStaticPath = Resolve-SourceAssetPath `
    -RelativePath ([string]$manifest.hud.static)
Assert-PngDimensions `
    -Path $hudStaticPath `
    -Width 256 `
    -Height 240 `
    -Role "HUD static layer"
$courseClearPath = Resolve-SourceAssetPath `
    -RelativePath ([string]$manifest.hud.courseClear)
Assert-PngDimensions `
    -Path $courseClearPath `
    -Width 256 `
    -Height 240 `
    -Role "course-clear card"
foreach ($digit in 0..9) {
    $property = $manifest.hud.digits.PSObject.Properties[[string]$digit]
    if ($null -eq $property) {
        throw "Missing HUD digit: $digit"
    }
    $digitPath = Resolve-SourceAssetPath `
        -RelativePath ([string]$property.Value)
    Assert-PngDimensions `
        -Path $digitPath `
        -Width 8 `
        -Height 8 `
        -Role "HUD digit '$digit'"
}

foreach ($tile in $requiredTiles) {
    $property = $manifest.tiles.PSObject.Properties[$tile]
    if ($null -eq $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) {
        throw "Missing tile frame: $tile"
    }
    $path = Resolve-SourceAssetPath -RelativePath ([string]$property.Value)
    Assert-PngDimensions -Path $path -Width 16 -Height 16 -Role "tile '$tile'"
}

foreach ($sprite in $requiredSprites) {
    $property = $manifest.sprites.PSObject.Properties[$sprite]
    if ($null -eq $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) {
        throw "Missing sprite frame: $sprite"
    }
    $path = Resolve-SourceAssetPath -RelativePath ([string]$property.Value)
    Assert-PngDimensions -Path $path -Width 32 -Height 32 -Role "sprite '$sprite'"
}

$soundCount = if ($null -eq $manifest.sounds) {
    0
}
else {
    @($manifest.sounds.PSObject.Properties).Count
}
if ($soundCount -gt 0) {
    if ($soundCount -ne $requiredSoundEvents.Count) {
        throw (
            "SMB sound pack must define exactly $($requiredSoundEvents.Count) " +
            "runtime events; found $soundCount.")
    }
    foreach ($eventName in $requiredSoundEvents) {
        $property = $manifest.sounds.PSObject.Properties[$eventName]
        if ($null -eq $property -or
            [string]::IsNullOrWhiteSpace([string]$property.Value)) {
            throw "Missing SMB event sound: $eventName"
        }
        $soundPath = Resolve-SourceAssetPath `
            -RelativePath ([string]$property.Value)
        if ([System.IO.Path]::GetExtension($soundPath) -ne ".wav") {
            throw "SMB event sound must be WAV: $soundPath"
        }
        $header = [System.IO.File]::ReadAllBytes($soundPath)
        if ($header.Length -lt 44 -or
            [System.Text.Encoding]::ASCII.GetString($header, 0, 4) -ne "RIFF" -or
            [System.Text.Encoding]::ASCII.GetString($header, 8, 4) -ne "WAVE") {
            throw "SMB event sound is not a valid RIFF/WAVE file: $soundPath"
        }
    }
}

Write-Host (
    "SMB source pack '$($manifest.packId)' is valid: " +
    "$($requiredTiles.Count) tiles, $($requiredSprites.Count) sprites, " +
    "$soundCount event sounds, background 256x240.")
