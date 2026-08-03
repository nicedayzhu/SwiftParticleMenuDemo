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
    "Coin",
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
    "CoinCollected",
    "BlockBumped",
    "BrickBroken",
    "PowerUpSpawned",
    "PowerUpCollected",
    "Fireball",
    "EnemyDefeated",
    "BowserDefeated",
    "OneUp",
    "TimeWarning",
    "LevelCompleted",
    "TimeBonusTick",
    "Firework",
    "PauseToggled",
    "Pipe",
    "Vine"
)

$requiredMusicTracks = @(
    "Overworld",
    "Underground",
    "Underwater",
    "Castle",
    "Invincible",
    "CourseClear",
    "WorldClear",
    "PlayerDown",
    "GameOver",
    "Ending",
    "OverworldHurry",
    "UndergroundHurry",
    "UnderwaterHurry",
    "CastleHurry",
    "InvincibleHurry",
    "SceneChange"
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

function Assert-HudWhitePixels {
    param(
        [Parameter(Mandatory)]
        [string]$Path,
        [Parameter(Mandatory)]
        [string]$Role
    )

    $bitmap = [System.Drawing.Bitmap]::new($Path)
    try {
        $visiblePixels = 0
        for ($y = 0; $y -lt $bitmap.Height; $y++) {
            for ($x = 0; $x -lt $bitmap.Width; $x++) {
                $color = $bitmap.GetPixel($x, $y)
                if ($color.A -eq 0) {
                    continue
                }
                $visiblePixels++
                if ($color.R -ne 236 -or
                    $color.G -ne 238 -or
                    $color.B -ne 236 -or
                    $color.A -ne 255) {
                    throw (
                        "$Role must use NES HUD white RGBA(236,238,236,255); " +
                        "found RGBA($($color.R),$($color.G),$($color.B),$($color.A)) " +
                        "at ($x,$y).")
                }
            }
        }
        if ($visiblePixels -eq 0) {
            throw "$Role contains no visible pixels."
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

# Keep the private source contract synchronized with the runtime enum without
# launching dotnet.  This catches a newly added SmbTileKind before an invalid
# manifest can be compiled and deployed.
$gameCorePath = Join-Path $PSScriptRoot "..\src\SmbGameCore.cs"
$gameCoreSource = Get-Content -Raw -LiteralPath $gameCorePath
$tileEnumMatch = [regex]::Match(
    $gameCoreSource,
    'public\s+enum\s+SmbTileKind\s*\{(?<Body>.*?)\}',
    [System.Text.RegularExpressions.RegexOptions]::Singleline)
if (!$tileEnumMatch.Success) {
    throw "Unable to locate SmbTileKind in $gameCorePath"
}
$runtimeTiles = @(
    $tileEnumMatch.Groups["Body"].Value -split ',' |
        ForEach-Object { ($_ -replace '=.*$', '').Trim() } |
        Where-Object { ![string]::IsNullOrWhiteSpace($_) }
)
$missingTileContracts = @($runtimeTiles | Where-Object { $_ -notin $requiredTiles })
$extraTileContracts = @($requiredTiles | Where-Object { $_ -notin $runtimeTiles })
if ($missingTileContracts.Count -gt 0 -or $extraTileContracts.Count -gt 0) {
    throw (
        "SMB semantic tile contract disagrees with SmbTileKind: " +
        "missing=$($missingTileContracts -join ','); " +
        "extra=$($extraTileContracts -join ',')")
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

foreach ($theme in @("overworld", "underground", "water", "castle")) {
    $property = $manifest.backgrounds.PSObject.Properties[$theme]
    if ($null -eq $property) {
        throw "Missing themed SMB background: $theme"
    }
    $path = Resolve-SourceAssetPath -RelativePath ([string]$property.Value)
    Assert-PngDimensions `
        -Path $path `
        -Width 256 `
        -Height 240 `
        -Role "$theme background"
}

$hudStaticPath = Resolve-SourceAssetPath `
    -RelativePath ([string]$manifest.hud.static)
Assert-PngDimensions `
    -Path $hudStaticPath `
    -Width 256 `
    -Height 240 `
    -Role "HUD static layer"
Assert-HudWhitePixels `
    -Path $hudStaticPath `
    -Role "HUD static layer"
$courseClearPath = Resolve-SourceAssetPath `
    -RelativePath ([string]$manifest.hud.courseClear)
Assert-PngDimensions `
    -Path $courseClearPath `
    -Width 256 `
    -Height 240 `
    -Role "course-clear card"
foreach ($card in @("worldClear", "gameComplete")) {
    $property = $manifest.hud.PSObject.Properties[$card]
    if ($null -eq $property) {
        throw "Missing SMB settlement card: $card"
    }
    $path = Resolve-SourceAssetPath -RelativePath ([string]$property.Value)
    Assert-PngDimensions `
        -Path $path `
        -Width 256 `
        -Height 240 `
        -Role "$card card"
}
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
    Assert-HudWhitePixels `
        -Path $digitPath `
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
$spriteProperties = @($manifest.sprites.PSObject.Properties)
if ($spriteProperties.Count -ne 147) {
    throw "SMB sprite pack must contain 147 frames; found $($spriteProperties.Count)."
}
foreach ($property in $spriteProperties) {
    $path = Resolve-SourceAssetPath -RelativePath ([string]$property.Value)
    Assert-PngDimensions `
        -Path $path `
        -Width 32 `
        -Height 32 `
        -Role "sprite '$($property.Name)'"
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

$musicCount = if ($null -eq $manifest.music) {
    0
}
else {
    @($manifest.music.PSObject.Properties).Count
}
if ($musicCount -ne $requiredMusicTracks.Count) {
    throw (
        "SMB music pack must define exactly $($requiredMusicTracks.Count) " +
        "tracks; found $musicCount.")
}
foreach ($trackName in $requiredMusicTracks) {
    $property = $manifest.music.PSObject.Properties[$trackName]
    if ($null -eq $property) {
        throw "Missing SMB music track: $trackName"
    }
    $track = $property.Value
    $musicPath = Resolve-SourceAssetPath -RelativePath ([string]$track.file)
    if ([System.IO.Path]::GetExtension($musicPath) -ne ".mp3") {
        throw "SMB music track must be MP3: $musicPath"
    }
    $musicHeader = [System.IO.File]::ReadAllBytes($musicPath)
    $hasId3Header = $musicHeader.Length -ge 3 -and
        [System.Text.Encoding]::ASCII.GetString($musicHeader, 0, 3) -eq "ID3"
    $hasMpegFrameSync = $musicHeader.Length -ge 2 -and
        $musicHeader[0] -eq 0xFF -and
        ($musicHeader[1] -band 0xE0) -eq 0xE0
    if (!$hasId3Header -and !$hasMpegFrameSync) {
        throw "SMB music track is not a recognizable MP3 file: $musicPath"
    }
    if ([double]$track.durationSeconds -le 0) {
        throw "SMB music duration must be positive: $trackName"
    }
}

Write-Host (
    "SMB source pack '$($manifest.packId)' is valid: " +
    "$($requiredTiles.Count) tiles, $($spriteProperties.Count) sprites, " +
    "$soundCount event sounds, $musicCount music tracks, " +
    "four themed backgrounds.")
