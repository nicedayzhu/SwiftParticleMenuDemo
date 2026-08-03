param(
    [string]$Cs2Root = "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive",
    [string]$AddonName = "swift_particle_blackjack_demo"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

$gameInfoPath = Join-Path $Cs2Root "game\csgo\gameinfo.gi"
$searchPathLine = "`t`t`tGame`tcsgo/overrides/$AddonName.vpk"
$anchorLine = "`t`t`tGame`tcsgo"

if (!(Test-Path -LiteralPath $gameInfoPath)) {
    throw "gameinfo.gi not found: $gameInfoPath"
}

$content = Get-Content -Raw -LiteralPath $gameInfoPath
if ($content.Contains("csgo/overrides/$AddonName.vpk")) {
    Write-Host "gameinfo.gi already contains override SearchPath for $AddonName."
    return
}

$backupPath = "$gameInfoPath.bak.$(Get-Date -Format 'yyyyMMdd_HHmmss')"
Copy-Item -LiteralPath $gameInfoPath -Destination $backupPath -Force

$lines = [System.Collections.Generic.List[string]]::new()
$lines.AddRange([string[]](Get-Content -LiteralPath $gameInfoPath))
$anchorIndex = -1

for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -eq $anchorLine) {
        $anchorIndex = $i
        break
    }
}

if ($anchorIndex -lt 0) {
    throw "Could not find SearchPath anchor line: $anchorLine"
}

$lines.Insert($anchorIndex, $searchPathLine)
Set-Content -LiteralPath $gameInfoPath -Value $lines -Encoding UTF8

Write-Host "Added SearchPath: Game csgo/overrides/$AddonName.vpk"
Write-Host "Backup: $backupPath"
