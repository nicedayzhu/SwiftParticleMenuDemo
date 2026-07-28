param(
    [string]$ZipPath = (
        Join-Path $PSScriptRoot (
            "..\..\res_sound\NES - Super Mario Bros. - Miscellaneous - Sound Effects.zip")),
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
    PlayerDied       = "death.wav"
    CoinCollected    = "coin.wav"
    BlockBumped      = "bump.wav"
    BrickBroken      = "brick.wav"
    PowerUpSpawned   = "item.wav"
    PowerUpCollected = "powerup.wav"
    Fireball         = "fireball.wav"
    EnemyDefeated    = "kickkill.wav"
    OneUp            = "1up.wav"
    TimeWarning      = "hurryup.wav"
    LevelCompleted   = "flagpole.wav"
    TimeBonusTick    = "beep.wav"
    Firework         = "billfirework.wav"
    GameOver         = "gameover.wav"
    PauseToggled     = "pause.wav"
}

$zipFullPath = [System.IO.Path]::GetFullPath($ZipPath)
$sourceRoot = [System.IO.Path]::GetFullPath($SourceDir)
$manifestPath = Join-Path $sourceRoot "source_manifest.json"
$soundDirectory = Join-Path $sourceRoot "sounds"

if (!(Test-Path -LiteralPath $zipFullPath -PathType Leaf)) {
    throw "SMB sound ZIP not found: $zipFullPath"
}
if (!(Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "SMB source manifest not found: $manifestPath"
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::OpenRead($zipFullPath)
try {
    $entriesByName = @{}
    foreach ($entry in $archive.Entries) {
        if ([string]::IsNullOrWhiteSpace($entry.Name)) {
            continue
        }
        $entriesByName[$entry.Name.ToLowerInvariant()] = $entry
    }

    New-Item -ItemType Directory -Force -Path $soundDirectory | Out-Null
    $manifestSounds = [ordered]@{}
    foreach ($mapping in $eventEntries.GetEnumerator()) {
        $archiveName = [string]$mapping.Value
        $entry = $entriesByName[$archiveName.ToLowerInvariant()]
        if ($null -eq $entry) {
            throw "Required SMB sound is missing from ZIP: $archiveName"
        }

        $destination = Join-Path $soundDirectory $archiveName
        [System.IO.Compression.ZipFileExtensions]::ExtractToFile(
            $entry,
            $destination,
            $true)

        $header = [System.IO.File]::ReadAllBytes($destination)
        if ($header.Length -lt 44 -or
            [System.Text.Encoding]::ASCII.GetString($header, 0, 4) -ne "RIFF" -or
            [System.Text.Encoding]::ASCII.GetString($header, 8, 4) -ne "WAVE") {
            throw "Extracted file is not a valid RIFF/WAVE sound: $destination"
        }

        $manifestSounds[$mapping.Key] = "sounds/$archiveName"
    }

    $manifest = Get-Content -Raw -LiteralPath $manifestPath |
        ConvertFrom-Json -AsHashtable -Depth 100
    $manifest["sounds"] = $manifestSounds
    $manifest["attribution"] = (
        "Graphics and level data were locally extracted from the user's ROM; " +
        "event sounds were locally imported from the user's sound archive. " +
        "Do not redistribute.")
    $json = $manifest | ConvertTo-Json -Depth 100
    [System.IO.File]::WriteAllText(
        $manifestPath,
        $json + [System.Environment]::NewLine,
        [System.Text.UTF8Encoding]::new($false))
}
finally {
    $archive.Dispose()
}

$zipHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zipFullPath).Hash.ToLowerInvariant()
Write-Host (
    "Imported {0} private SMB event sounds from ZIP (sha256={1})." -f
    $eventEntries.Count,
    $zipHash)
