# Particle Text Panel Architecture

This document is the maintenance contract for the configurable `!ptext`
information panel. It explains the intended design boundary after the first
generation of experiments was consolidated into one supported renderer.

## Product and visual contract

The panel is a small, screen-locked information card: baked labels provide the
stable visual rhythm; dynamic values occupy a dedicated value column. Labels
use the same 24 px source typography in the default definition, while dynamic
glyphs use one compensated runtime scale. Value alignment is a row decision:
numbers are normally right-aligned; names are normally left-aligned. A value
that appears on the right is therefore configuration (`Alignment: Right`), not
a renderer workaround.

Author rows in `particle_text_ui.json` or in Menu Studio. Do not edit generated
PNG, MKS, VTEX, VPCF, or manifest layout coordinates by hand.

## Supported runtime topology

```text
definition -> generator -> manifest + 57 shared 64-sequence VTEX banks
                                  |
                                  v
player session -> full panel root + current (logical segment, bank) roots
                                  |
                                  v
                 control-point updates only when a value changes
```

A logical segment contains seven glyph slots. At runtime there is one persistent
`${ResourceName}_segment_bank_M.vpcf` network entity per *currently required*
`(segment, bank)` pair, not one entity per character. A bank root has no visible
renderer; it owns exactly seven direct `segment_slot_N_bank_M` glyph children.
A seven-character Chinese value normally needs one bank root; a value that spans
banks needs one root per bank. When a later value leaves a bank, that root is
torn down, so a session cannot grow merely because a player entered text from
many CJK ranges.

The complete `${ResourceName}_root.vpcf` panel remains the only background
surface. There is intentionally no per-segment backdrop or panel cut-out. Each
glyph child receives its global sequence through CP16/17/33/34, maps IDs in its
own 64-sequence bank to a local frame, and remains transparent for blank or
non-matching slots. Glyph children are rendered above the intact panel via cross-collection
`m_flDepthSortBias` ordering: the panel root VPCF uses `+10` (drawn first,
backmost), each bank root uses `-10` (drawn last, frontmost). Within a bank
root the seven direct children share one `CParticleCollection`, giving their
group a stable internal draw relationship. Per-slot X offsets are baked at
generation time and share the same text-space coordinate system as CP33.xy
(all three — panel, segment, VPCF slot — divide by `TextScale` uniformly);
`TextScale` governs both particle size (CP34.x) and the coordinate scale. Updating a changed value writes the same
replicated CP contract and does not Stop/Start per digit.

## Why 64 sequences per bank remains the default

The default `full-common` pack has 3630 glyphs, which becomes 57 banks at 64
sequences. Reducing the size to 32 creates 114 VPCFs/VTEXs; 16 creates 227.
That increases precache records, loading work, resource-table pressure, and
state changes without reducing the current panel's seven-slot update payload.

Keep 64 as the production default. Test 32 only when a profile on representative
clients demonstrates a concrete texture-memory or compile-time benefit that
outweighs doubling the resource count. Do not use one VTEX/VPCF per glyph.

## Refresh, lifecycle, and ownership rules

- `Once` samples when the panel opens; `Poll` compares at its configured
  interval; `Push` changes only through `TryPushParticleTextRowValue` or
  `ptext_set`. Equal values do not write CPs.
- The server assigns and replicates every initial CP before `Start`. Panel roots
  receive the persistent lifetime value; bank roots receive CP17.x = `1`, an
  activation marker that their VPCFs map to the persistent lifetime. Close uses
  the shared particle cleanup path before entity removal.
- Every panel entity is transmit-filtered to its owner. Round transitions,
  disconnects, explicit close, invalid handles, and manifest reload close the
  session through the same cleanup path.
- `ptext_layout reload` closes all sessions before applying a new manifest;
  only the caller's panel is reopened. This prevents an old glyph mapping from
  surviving a generator change.

## Development workflow

1. Edit `particle_text_ui.json` or use `menu-studio.cmd`.
2. Run `pwsh -File .\tools\build_menu.ps1 -NoOpen` to validate and regenerate
   panel assets and preview.
3. Run `dotnet build --no-restore` and the Menu Studio Node tests.
4. Run `pwsh -File .\tools\build_source2_assets.ps1`, deploy, reload the
   plugin/server, and test `!ptext` with static, speed, cross-bank CJK, and
   close/reopen cases.

Generated Source 2 panel outputs are ignored because they are reproducible;
commit definitions, generator code, templates, manifest, runtime code, and
documentation. The retired native RenderText fallback and static per-glyph
segment generator were deliberately removed: CS2 reported an unusable font
handle and keeping an unreachable second renderer made testing and maintenance
ambiguous.
