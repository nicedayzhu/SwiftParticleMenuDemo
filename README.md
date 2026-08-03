# Swift Particle Blackjack Demo

Standalone SwiftlyS2 plugin for a server-authoritative, single-player blackjack table rendered entirely with Source 2 particles. It is intentionally independent from `SwiftParticleMenuDemo`.

## Commands

- `!bj`, `!blackjack`, `bj`, `blackjack`: open or close the table.
- Aim at **HIT** or **STAND**, then press `E` or Mouse1.
- Press `R` or `Esc` to close.

## Build and test

```powershell
dotnet build .\SwiftParticleBlackjackDemo.csproj
pwsh -NoProfile -File .\tools\verify_blackjack.ps1
pwsh -NoProfile -File .\tools\generate_blackjack_assets.ps1
pwsh -NoProfile -File .\tools\build_source2_assets.ps1
```

`resources_src/` contains generated Source 2 sources. Edit the generator and templates under `tools/`, then regenerate. The default compiled addon/VPK namespace is `swift_particle_blackjack_demo`.

See [the Chinese implementation guide](docs/blackjack-demo_CN.md) and [asset attribution](THIRD_PARTY_ASSETS.md).
