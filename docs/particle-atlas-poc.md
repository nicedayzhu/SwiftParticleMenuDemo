# Particle Sequence Atlas Proof of Concept

`!patlas` is an isolated runtime sequence-atlas proof of concept. It does not share sessions or runtime logic with `!pmenu` or `!pspeed`.

Its only question is whether a live particle can continuously copy networked control-point values into `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER` and select glyphs from one VTEX.

## Topology

The PoC contains:

- one panel material;
- one digit VTEX with sequences `0–9` and transparent sequence `10`;
- one networked root particle;
- four glyph-slot child particles.

Each slot uses `C_OP_SetFloat` with:

```text
m_nOutputField = 9
```

Particle attribute 9 is `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER` in the CS2 SDK. Slots 1–3 read `CP16.xyz`; slot 4 reads `CP33.z`. `CP33.xy`, `CP34.x`, and `CP17.xy` remain available for overlay placement, scale, lifetime, and alpha.

## Placement and scale

The PoC uses its own `particle_atlas_poc.json`:

```json
{
  "X": 0.0,
  "Y": 0.0,
  "Scale": 0.45
}
```

`0,0` is the screen-center baseline. Live-tune an open panel with:

```text
patlas_layout <x> <y> <scale>
```

With no arguments, the command reports the current values. After editing the JSON, run `patlas_layout reload` to reload and apply it immediately. This configuration, command, and session state are independent from `!pspeed`.

Digit sequences use proportional `512×512` supersampled frames before ResourceCompiler packs them into the shared VTEX. Their normalized geometry matches `!pspeed`, while the higher source pixel density reduces blur from upscaling and DXT5 filtering.

## In-game test

Deploy the current plugin DLL and addon assets, then enter:

```text
!patlas
```

Expected behavior:

1. The panel starts at `0123`.
2. It advances every 750ms through `1234`, `2345`, and so on to `9012`.
3. All four slots become blank for one step.
4. It returns to `0123`.
5. The entity is not respawned while sequences change.
6. Enter `!patlas` again, or press `R`/`Esc`, to close it.

The PoC is transmitted only to its owner.

If the digits continue changing, a four-digit display can be reduced from the current `1 + 4×10 = 41` particle systems to `1 + 4 = 5` systems. That result is the prerequisite for a reusable glyph-atlas Particle UI runtime.

Valve ResourceCompiler has accepted the format and packed all 11 sequences into one DXT5 sheet. The in-game test confirms whether sequence attribute 9 remains live after emission and checks the final sampling sharpness.

Primary files:

- `src/ParticleAtlasPoc.cs`
- `src/ParticleAtlasPocConfig.cs`
- `particle_atlas_poc.json`
- `tools/templates/particles/particle_ui_atlas_sprite.vpcf.tmpl`
- `tools/templates/particles/particle_ui_atlas_sequence.vpcf.fragment`
- `resources_src/materials/swift_particle_menu/particle_ui_atlas_poc_digits.mks`
- `resources_src/particles/swift_particle_menu/particle_ui_atlas_poc_root.vpcf`
