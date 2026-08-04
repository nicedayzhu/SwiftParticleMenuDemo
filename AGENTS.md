# AGENTS.md — SwiftParticleBlackjackDemo

Standalone SwiftlyS2 particle blackjack plugin. It must not depend on menu, SMB, box-sound, particle-text, or studio code.

- Runtime: .NET 10 / C# 13 / SwiftlyS2.
- Build: `dotnet build .\SwiftParticleBlackjackDemo.csproj`.
- Verify: `pwsh -NoProfile -File .\tools\verify_blackjack.ps1`.
- Full development deployment: `pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ForceAssetRebuild`.
- The deployment must keep `swift_particle_blackjack_demo.vpk` independent, install matching client/server copies, and verify VPK/DLL hashes.
- Game core: `src/BlackjackGameCore.cs`; keep it renderer-independent and deterministic under fixed decks.
- Runtime/particle bridge: `src/BlackjackDemo.cs`.
- Plugin lifecycle and shared particle cleanup: `src/SwiftParticleBlackjackDemoPlugin.cs`.
- Resource source of truth: `tools/generate_blackjack_assets.ps1` and `tools/templates/`.
- `resources_src/` is generated; do not hand-edit it.
- Every independent root must keep explicit `m_flDepthSortBias`, and each entity must stay within four replicated control-point vector slots.
