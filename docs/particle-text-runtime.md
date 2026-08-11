# Particle Text Runtime v2

> The current runtime uses a transparent static-text sprite for the title, labels, and footer, plus CP-backed glyph segments only for live values. There is no opaque background panel. The static chrome and live rows share the same text-space CP33/CP34 layout contract, eliminating drift without spawning one glyph-bank entity per fixed CJK character.

`!ptext` is a configurable, non-interactive Particle HUD independent from
`!pmenu`, `!pspeed`, and custom Panorama XML/VSS/VJS.

Developers author one logical panel with an arbitrary `rows[]` list. Rows may be
added, removed, and reordered. Each row has a baked label, stable ID, data source,
maximum length, alignment, optional supplemental glyphs, and refresh policy. The generator owns
panel height, row spacing, particle entities, and control-point placement.

Each internal text segment exposes seven Unicode glyph slots. A row may request
1–21 glyphs and is automatically split into one to three segments. Speed, player
name, level, and SteamID64 are examples, not a fixed schema.

## In-game example

![Configurable information panel running in CS2](images/information-panel-in-game.png)

## Authoring

Run `menu-studio.cmd`, select **Information panel**, configure the rows, and choose
**Generate project**. Live Preview displays the generator's actual
`build/previews/particle_text_runtime.png`; it is not a CSS approximation.

The generated Version 2 definition contains:

```json
{
  "Version": 2,
  "ResourceName": "particle_text_runtime",
  "CharacterSetPreset": "full-common",
  "MaximumSequences": 4096,
  "Layout": { "X": 0, "Y": 0, "Scale": 0.45 },
  "Panel": {
    "Title": "PLAYER INFORMATION",
    "Subtitle": "LIVE PLAYER DATA",
    "Footer": "PARTICLE HUD · SERVER CONTROLLED",
    "StylePreset": "midnight-blue"
  },
  "Rows": [
    {
      "Id": "speed",
      "Label": "速度",
      "Source": "player_speed",
      "DataKind": "integer",
      "Sample": "250",
      "LabelFontSize": 24,
      "LabelAlignment": "Left",
      "MaxCharacters": 4,
      "SegmentCount": 1,
      "Alignment": "Right",
      "ExtraGlyphs": "",
      "RefreshMode": "Poll",
      "UpdateIntervalMs": 250
    }
  ]
}
```

`SegmentCount` is derived by Studio. The current limits are eight developer rows,
21 Unicode glyphs per row, and 4096 global glyph IDs. Glyph frames are 64x64
with transparent padding and each physical atlas bank contains **64 sequences**.
The 3630-glyph `full-common` preset therefore generates **57 banks** (not five
large banks). This keeps every active sequence table small and avoids the
oversized client texture expansion and forced alpha cropping caused by the
former 512x512 source frames.
`LabelAlignment` controls the baked label while `Alignment` controls the dynamic
value. Studio calls `Sample` **Preview content** and `ExtraGlyphs` **Supplemental
characters outside the selected pack**. Field IDs and character counts remain authoring
hints and are not baked beneath the row label.

Each row selects a `RefreshMode`:

- `Once` resolves its provider when the panel opens and then stays unchanged.
- `Poll` checks at `UpdateIntervalMs`; an unchanged string writes no particle CPs.
- `Push` starts with `Sample` and changes only through `ptext_set` or a plugin push.

Defaults are `Poll/250ms` for speed, `Once` for player identity, and `Push` for
custom rows. A static information panel therefore has no ongoing glyph refresh.

## Runtime binding

Built-in sources are `player_speed`, `player_name`, `steamid64`, and `literal`.
Rows using `custom` call:

```csharp
BuildCustomParticleTextRowValue(player, rowId)
```

Studio writes the required cases to
`build/menu-authoring/ParticleTextBinding.generated.cs.txt`; implement them in
`src/ParticleTextRowValues.cs`.

Commands:

```text
!ptext
ptext_set <rowId> <text>
ptext_auto [rowId]
ptext_layout [x y scale|reload]
```

`ptext_layout reload` reloads the global manifest contract. It atomically closes
all open information panels before reopening the command caller's panel, so no
session can keep a VPCF/sequence-bank mapping from the previous manifest.

`ptext_set` updates only the selected row. `ptext_auto` resumes the configured
provider for one row or every row.
Plugin events can call
`TryPushParticleTextRowValue(playerSlot, rowId, text)` on the game thread.

`src/ParticleTextDemo.cs` owns the panel session, row segmentation, independent
update intervals, owner-only transmit filtering, and cleanup.
`ParticleGlyphAtlas` performs Rune-safe encoding, fallback, alignment, and
configured-length truncation. `ParticleTextControlPointCodec` updates replicated
control points and calls their `Updated()` methods.

## Particle topology

One session contains:

- one `${ResourceName}_root.vpcf` for the baked panel;
- one stable `${ResourceName}_segment_bank_M.vpcf` bank root for each active
  `(seven-character segment, atlas bank)` pair; it is reused while the panel is
  open and has no visible renderer of its own;
- seven direct `segment_slot_N_bank_M` glyph children per bank root; blank or
  non-matching-bank slots remain transparent;
- 57 shared 64-sequence glyph VTEX banks for the current `full-common` preset.

This is per-segment/per-bank batching, not one networked entity per glyph.
The root is a transparent static-text surface, not a background: there is no
segment backdrop or opaque fill. Cross-collection overlay ordering is controlled
by `m_flDepthSortBias`: the static-text root uses `+10` (backmost, drawn first),
each bank root uses `-10` (frontmost, drawn last), guaranteeing live glyphs appear
above the static chrome. Changing a value updates retained bank-root
control points; it does not create, stop, or replace a particle entity for each
changed character.

The seven-slot CP contract is unchanged:

| Data | CP component |
| --- | --- |
| Glyphs 1–3 | CP16.xyz |
| Glyph 4 | CP17.z |
| Glyph 5 | CP33.z |
| Glyphs 6–7 | CP34.yz |
| HUD X/Y | CP33.xy segment center |
| HUD scale | CP34.x |
| CP17.x | Panel: persistent lifetime; bank root: activation marker `1` |
| CP17.y | Shared alpha/cleanup component |

Particle Text configures and replicates server CPs before sending `Start`.
Panel roots use the persistent lifetime directly. Bank-root and glyph VPCFs map
CP17.x = `1` to that persistent lifetime; any other activation value makes the
root decay. The shared cleanup path ends particles before server entity removal.

Long rows still use logical seven-slot segments. A segment may address more than
one atlas bank, but only the banks required by its current value have a live
batch. Later values update sequence and visibility CPs in retained batches and
remove batches for banks no longer present, preventing a session from growing
as a player enters names from many CJK banks. Per-slot X offsets are baked
into the VPCF during generation.

Dynamic segments use the text-space coordinate system: positions and slot offsets
all divide by `TextScale` (typically ~0.045) before writing to CP33.xy. Glyph-slot
VPCFs use REMAP to add the baked slot offset to CP33.x. The panel root VPCF has
slope=1 REMAP (range [-1000, 1000]) on both `m_flCenterXOffset` and
`m_flCenterYOffset`; the runtime sends raw `layout.X` / `layout.Y` (not divided
by TextScale), and the VPCF REMAP handles the overlay coordinate mapping.

When `ptext_layout` repositions the panel, the panel root CP33.xy updates to
`(layout.X, layout.Y)` while dynamic segments update to
`((layout.X+row.X)/ts, (layout.Y+row.Y)/ts)`. Both REMAPs use the same slope,
so overlay-space movement stays synchronized without drift.

Multi-segment rows compute segment offsets by `Alignment`: Left places the first
segment center at `row.X` with subsequent segments advancing right by
`SegmentAdvance`; Right places the last segment center at `row.X` with preceding
segments shifting left; Center maintains symmetric spread. `TextScale` governs
the CP34.x per-particle size multiplier (segments: `layout.Scale * TextScale`;
panel root: `layout.Scale`).

### Overlay coordinate system

The panel uses `C_OP_SetControlPointToPlayer` to follow the player's view and
renders in the CS2 effects game overlay. Screen position is determined by
CenterOffset:

```
Player eye pos  ──project──▶  Overlay virtual plane (distance D from camera)
                                   │
                         CenterOffset shift ◀── CP33.xy
                                   │
                                   ▼
                             Visible screen area
```

The overlay uses its own length units—not pixels, not percentages. One reference
is `m_flMinSize`: the panel is set to 0.45 units. Empirical testing shows the
visible overlay range is approximately X∈[-2, 2], Y∈[-1.1, 1.1] (X is ~1.78× wider
than Y due to 16:9 aspect).

Thus `ptext_layout` X means "horizontal offset from screen center in overlay
units." X=-2 places the panel's left edge at the screen left boundary,
X=2 at the right boundary. Y=1 at the top, Y=-1 at the bottom.

The REMAP `[-5,5]` or `[-1000,1000]` ranges are clamping guards only—they do
NOT define the visible range. The visible range is determined by CS2's internal
overlay projection pipeline (camera FOV and virtual rendering plane distance).
These parameters are not exposed in VPCF, so coordinate mapping requires
in-game calibration.

## Full common character pack

The default `full-common` preset reads `tools/charset/symbols.txt` and
`tools/charset/3500.txt` (sourced from `wy-luke/All-Chinese-Character-Set`). It produces 3630 unique
glyphs covering uppercase and lowercase English, digits, Chinese/English
punctuation, common symbols, and 3500 common Chinese characters. Rare characters
or project-specific symbols are appended through `ExtraGlyphs`; unknown scalars
still fall back to `?`.

The 3630 generated 64x64 PNG frames total about 2.4 MB. A glyph fingerprint
cache avoids redrawing the pack when only panel content or layout changes.
Confirm upstream redistribution rights before shipping third-party character
lists or font attachments.
The former 1024-by-512x512-frame banks forced ResourceCompiler to alpha-crop and
created excessive client texture cost. Current 64x64 frames retain their padding
and runtime scale is compensated against the logical 512px canvas.

## Generated resources

The generator writes the Version 2 manifest (including `StaticTexts` with
pre-encoded `EncodedSequences` for the title, subtitle, labels, and footer),
intact baked panel texture, 64-sequence glyph banks (57 for the current full
pack), the panel root VPCF, 57 reusable renderer-less bank roots plus their
seven-slot glyph-child VPCFs, and the whole-panel preview. Files under
`resources_src` are reproducible outputs and should not be edited by hand.

### Authoring guidance

- Keep `MaxCharacters` close to the real maximum. Seven glyphs make one logical
  segment; 8–14 make two and 15–21 make three.
- Prefer `Poll` or `Push` for genuinely changing fields and set a realistic
  interval. An unchanged value sends no new batch CP payload.
- Use the full pack for player-facing names. For a project subset, include every
  possible runtime character in `ExtraGlyphs`; missing scalars still render as
  `?`.
- Treat `MaximumSequences` as the global glyph budget, not the size of one
  texture. The generator packs it into banks of 64 sequences.

## Maintenance contract

- The Unicode-to-sequence map in `config/runtime/particle_text_ui_manifest.json` is shared by
  runtime code and compiled VPCFs. Generation preserves existing sequence order
  and appends only new glyphs; never hand-reorder glyph PNGs.
- Keep one renderer-less root per currently needed `(segment, bank)` pair. Tear
  down roots for banks a later value leaves; do not create entities per glyph or
  let prior CJK-bank input accumulate roots indefinitely.
- Assign and replicate initial CPs before `Start`. Panel roots use the persistent
  lifetime value and bank roots use CP17.x=`1`; close, map change, disconnect,
  manifest reload, and invalid handles must share one cleanup path.
- The transparent static-text root uses `m_flDepthSortBias=+10` and draws
  before live bank roots at `-10`; do not restore opaque backgrounds or per-segment backdrops.
- The panel root VPCF relies on slope=1 REMAP (range [-1000,1000]) on both
  `m_flCenterXOffset` and `m_flCenterYOffset`. The runtime sends raw `layout.X/Y`
  (not divided by TextScale); dynamic segments still use `((layout+row)/ts)` for
  CP33.xy. Do not redesign to a unified TextScale division—the panel root
  overlay sprite needs smaller CenterOffset values.
- Multi-segment rows must dispatch segment offsets by `Alignment`:
  Left→`segmentIndex`, Right→`segmentIndex-(count-1)`, Center→symmetric.
  Do not apply the same centering logic to all rows.

After changing rows, a character pack, or supplemental glyphs, run:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\verify_menu.ps1 -IncludeParticleTextAssetGeneration
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

Deploy, then test static/Poll rows, cross-bank CJK, close/reopen, and
`ptext_layout reload`. Ordinary developers never need to edit generated PNG,
MKS, VTEX, VPCF, or manifest files.
