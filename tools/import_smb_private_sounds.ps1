param(
    [string]$SoundDirectory = (
        Join-Path $PSScriptRoot "..\..\res_sound\super-mario-bros"),
    [string]$SourceDir = (Join-Path $PSScriptRoot "..\smb_asset_source")
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne "Core" -or $PSVersionTable.PSVersion.Major -lt 7) {
    throw "PowerShell 7+ (pwsh) is required."
}

$eventEntries = [ordered]@{
    JumpSmall        = "jumpsmall.wav"
    Jump             = "jump.wav"
    Stomp            = "stompswim.wav"
    PlayerHurt       = "pipepowerdown.wav"
    CoinCollected    = "coin.wav"
    BlockBumped      = "bump.wav"
    BrickBroken      = "brick.wav"
    PowerUpSpawned   = "item.wav"
    PowerUpCollected = "powerup.wav"
    Fireball         = "fireball.wav"
    EnemyDefeated    = "kickkill.wav"
    BowserDefeated   = "bowserfall.wav"
    OneUp            = "1up.wav"
    TimeWarning      = "hurryup.wav"
    LevelCompleted   = "flagpole.wav"
    TimeBonusTick    = "beep.wav"
    Firework         = "billfirework.wav"
    PauseToggled     = "pause.wav"
    Pipe             = "pipepowerdown.wav"
    Vine             = "vine.wav"
}

$musicEntries = @(
    [ordered]@{ Key = "Overworld";         File = "01. Ground Theme.mp3";                    Output = "music_overworld.mp3";          Loop = $true }
    [ordered]@{ Key = "Underground";       File = "02. Underground Theme.mp3";               Output = "music_underground.mp3";        Loop = $true }
    [ordered]@{ Key = "Underwater";        File = "03. Underwater Theme.mp3";                Output = "music_underwater.mp3";         Loop = $true }
    [ordered]@{ Key = "Castle";            File = "04. Castle Theme.mp3";                    Output = "music_castle.mp3";             Loop = $true }
    [ordered]@{ Key = "Invincible";        File = "05. Invincibility Theme.mp3";             Output = "music_invincible.mp3";         Loop = $true }
    [ordered]@{ Key = "CourseClear";       File = "06. Level Complete Theme.mp3";            Output = "music_course_clear.mp3";       Loop = $false }
    [ordered]@{ Key = "WorldClear";        File = "07. Castle Complete Theme.mp3";           Output = "music_world_clear.mp3";        Loop = $false }
    [ordered]@{ Key = "PlayerDown";        File = "08. Lost A Life Theme.mp3";               Output = "music_player_down.mp3";        Loop = $false }
    [ordered]@{ Key = "GameOver";          File = "09. Game Over Theme.mp3";                 Output = "music_game_over.mp3";          Loop = $false }
    [ordered]@{ Key = "Ending";            File = "11. Saved the Princess (NES).mp3";        Output = "music_ending.mp3";             Loop = $false }
    [ordered]@{ Key = "OverworldHurry";    File = "12. Ground Theme (Hurry Up!).mp3";        Output = "music_overworld_hurry.mp3";    Loop = $true }
    [ordered]@{ Key = "UndergroundHurry";  File = "13. Underground Theme (Hurry Up!).mp3";   Output = "music_underground_hurry.mp3";  Loop = $true }
    [ordered]@{ Key = "UnderwaterHurry";   File = "14. Underwater Theme (Hurry Up!).mp3";    Output = "music_underwater_hurry.mp3";   Loop = $true }
    [ordered]@{ Key = "CastleHurry";       File = "15. Castle Theme (Hurry Up!).mp3";        Output = "music_castle_hurry.mp3";       Loop = $true }
    [ordered]@{ Key = "InvincibleHurry";   File = "16. Invincibility Theme (Hurry Up!).mp3"; Output = "music_invincible_hurry.mp3";   Loop = $true }
    [ordered]@{ Key = "SceneChange";       File = "17. Into the Pipe (Hurry Up!).mp3";       Output = "music_scene_change.mp3";       Loop = $false }
)

$soundRoot = [System.IO.Path]::GetFullPath($SoundDirectory)
$sourceRoot = [System.IO.Path]::GetFullPath($SourceDir)
$manifestPath = Join-Path $sourceRoot "source_manifest.json"
$outputDirectory = Join-Path $sourceRoot "sounds"
$eventSourceDirectory = Join-Path $soundRoot (
    "NES - Super Mario Bros. - Miscellaneous - Sound Effects")

if (!(Test-Path -LiteralPath $soundRoot -PathType Container)) {
    throw "SMB sound directory not found: $soundRoot"
}
if (!(Test-Path -LiteralPath $eventSourceDirectory -PathType Container)) {
    throw "SMB event sound directory not found: $eventSourceDirectory"
}
if (!(Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "SMB source manifest not found: $manifestPath"
}

$ffprobe = Get-Command ffprobe -ErrorAction Stop
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null

function Copy-FileIfChanged {
    param(
        [Parameter(Mandatory = $true)][string]$Source,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    if (Test-Path -LiteralPath $Destination -PathType Leaf) {
        $sourceInfo = Get-Item -LiteralPath $Source
        $destinationInfo = Get-Item -LiteralPath $Destination
        if ($sourceInfo.Length -eq $destinationInfo.Length) {
            $sourceHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Source).Hash
            $destinationHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $Destination).Hash
            if ($sourceHash -eq $destinationHash) {
                return
            }
        }
    }

    Copy-Item -LiteralPath $Source -Destination $Destination -Force
}

$expectedOutputNames = [System.Collections.Generic.HashSet[string]]::new(
    [System.StringComparer]::OrdinalIgnoreCase)
foreach ($fileName in $eventEntries.Values) {
    [void]$expectedOutputNames.Add([string]$fileName)
}
foreach ($entry in $musicEntries) {
    [void]$expectedOutputNames.Add([string]$entry.Output)
}

$manifestSounds = [ordered]@{}
foreach ($mapping in $eventEntries.GetEnumerator()) {
    $sourcePath = Join-Path $eventSourceDirectory ([string]$mapping.Value)
    if (!(Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "Required SMB event sound is missing: $sourcePath"
    }

    $destination = Join-Path $outputDirectory ([string]$mapping.Value)
    Copy-FileIfChanged -Source $sourcePath -Destination $destination
    $manifestSounds[$mapping.Key] = "sounds/$($mapping.Value)"
}

$manifestMusic = [ordered]@{}
foreach ($entry in $musicEntries) {
    $sourcePath = Join-Path $soundRoot ([string]$entry.File)
    if (!(Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "Required SMB music track is missing: $sourcePath"
    }

    $destination = Join-Path $outputDirectory ([string]$entry.Output)
    # ResourceCompiler accepts MP3 directly. Preserve the compressed source
    # instead of expanding it to 44.1 kHz stereo PCM WAV first.
    Copy-FileIfChanged -Source $sourcePath -Destination $destination

    $durationText = & $ffprobe.Source -v error `
        -show_entries format=duration `
        -of default=noprint_wrappers=1:nokey=1 $destination
    if ($LASTEXITCODE -ne 0) {
        throw "ffprobe failed while reading $destination"
    }
    $duration = [double]::Parse(
        ([string]$durationText).Trim(),
        [System.Globalization.CultureInfo]::InvariantCulture)
    $manifestMusic[[string]$entry.Key] = [ordered]@{
        file = "sounds/$($entry.Output)"
        durationSeconds = [Math]::Round($duration, 3)
        loop = [bool]$entry.Loop
    }
}

foreach ($staleFile in Get-ChildItem -LiteralPath $outputDirectory -File) {
    if (!$expectedOutputNames.Contains($staleFile.Name)) {
        Remove-Item -LiteralPath $staleFile.FullName -Force
        Write-Host "Removed stale SMB imported sound: $($staleFile.Name)"
    }
}

$manifest = Get-Content -Raw -LiteralPath $manifestPath |
    ConvertFrom-Json -AsHashtable -Depth 100
$manifest["sounds"] = $manifestSounds
$manifest["music"] = $manifestMusic
$manifest["attribution"] = (
    "Graphics and level data were locally extracted from the user's ROM; " +
    "event sounds and music were locally imported from the user's sound directory. " +
    "Do not redistribute.")
$json = $manifest | ConvertTo-Json -Depth 100
[System.IO.File]::WriteAllText(
    $manifestPath,
    $json + [System.Environment]::NewLine,
    [System.Text.UTF8Encoding]::new($false))

Write-Host (
    "Imported {0} SMB event sounds and {1} music tracks from {2}." -f
    $eventEntries.Count,
    $musicEntries.Count,
    $soundRoot)
