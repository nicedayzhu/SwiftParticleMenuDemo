$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
$projectRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))

Push-Location $projectRoot
try {
    dotnet build .\SwiftParticleBlackjackDemo.csproj --nologo
    if ($LASTEXITCODE -ne 0) { throw "Plugin build failed." }
    dotnet run --project .\tests\BlackjackCoreSmoke\BlackjackCoreSmoke.csproj --nologo
    if ($LASTEXITCODE -ne 0) { throw "Blackjack core tests failed." }

    $materials = @(Get-ChildItem .\resources_src\materials\swift_particle_menu -File -Filter "blackjack_*.vtex")
    $particles = @(Get-ChildItem .\resources_src\particles\swift_particle_menu -File -Filter "blackjack_*.vpcf")
    $sounds = @(Get-ChildItem .\resources_src\sounds\dagou\blackjack -File -Filter "blackjack_*.mp3")
    if ($materials.Count -ne 7 -or $particles.Count -ne 31 -or $sounds.Count -ne 9) {
        throw "Asset contract mismatch: $($materials.Count)/7 VTEX, $($particles.Count)/31 VPCF, $($sounds.Count)/9 MP3."
    }

    $tokens = @(rg -n '\{\{[A-Z0-9_]+\}\}' .\resources_src\particles\swift_particle_menu)
    if ($LASTEXITCODE -notin @(0, 1)) { throw "Template token scan failed." }
    if ($tokens.Count -ne 0) { throw "Unresolved VPCF template token(s): $($tokens -join '; ')" }
    Write-Host "Blackjack verification passed."
}
finally {
    Pop-Location
}
