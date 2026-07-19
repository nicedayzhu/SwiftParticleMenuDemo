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
definition -> generator -> manifest + 57 shared 64-sequence VTEX/VPCFs
                                  |
                                  v
player session -> baked root + current (logical segment, bank) live batches
                                  |
                                  v
                       control-point updates only when a value changes
```

A logical segment contains seven glyph slots. At runtime there is one persistent
`segment_live_bank_M` entity per *currently required* `(segment, bank)` pair,
not one entity per character. A seven-character Chinese value normally needs
one live batch; a value that spans banks needs one batch per bank. When a later
value leaves a bank, that old batch is torn down, so a session cannot grow just
because a player typed values from many CJK ranges.

The renderer receives all seven global glyph IDs through CP16/17/33/34. It
maps only IDs in its own 64-sequence bank to local frames; every other slot is
fully transparent. Every glyph batch uses the same screen plane as the panel
and a foreground renderer depth bias, so independent `info_particle_system`
collections cannot be blended behind the translucent card. Updating a changed
value writes the same replicated CP contract and does not Stop/Start per digit.
This is why the panel should have the same steady visual behavior for speed as
any other dynamic row.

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
- The server starts an entity only after its initial CP state has a short
  replication grace period. Close writes the VPCF teardown signal before the
  entity is removed.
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
