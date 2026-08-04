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

## One-command development deployment

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ForceAssetRebuild
```

This publishes `SwiftParticleBlackjackDemo.dll` to the dedicated server, builds the standalone
`swift_particle_blackjack_demo.vpk`, installs matching VPK copies and `gameinfo.gi` search paths
on the client and server, and verifies the DLL/VPK SHA-256 hashes. VPK staging is driven by the
exact compiled-asset manifest, so stale or foreign addon files are not packaged.

Restart both the CS2 client and dedicated server after particle or VPK changes. Use the `-Skip*`
switches exposed by `build_and_deploy.ps1` only when deliberately reusing an existing build.

See [the Chinese implementation guide](docs/blackjack-demo_CN.md) and [asset attribution](THIRD_PARTY_ASSETS.md).
