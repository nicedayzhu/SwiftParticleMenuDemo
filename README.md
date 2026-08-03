# SwiftParticleMenuDemo

[Chinese](README_CN.md)

SwiftParticleMenuDemo is a SwiftlyS2 example that implements a CS2 particle menu without loading custom Panorama XML. It combines Source 2 particles, image materials, and server-side input events to create a HUD-like menu.

The same plugin also includes a private four-tile entertainment sound menu. Enter `!box`, move the mouse to select a tile, and press `E` or `Mouse1` to play its bundled sound. See the [Box Sound feature guide](docs/box-sound-feature_CN.md).

It also contains a server-authoritative single-player blackjack demo. On
2026-07-27 its current visual, input, animation, sound, and result flow passed
an in-game acceptance test. See the [Chinese blackjack guide](docs/blackjack-demo_CN.md).

![Box Sound menu running in CS2](docs/images/box-sound-menu-in-game.png)

The recommended player entry point is the chat command:

```text
!pmenu
```

The player must be alive. After the menu opens, move the mouse to control the cursor, press `E` or `Mouse1` to activate the current target, and press `R` or `Esc` to close. Previous, Next, and Close are also selectable footer actions.

> This repository is a menu framework and resource-pipeline example. Most developers only edit `menu_definition.json` and register leaf callbacks in `RegisterMenuHandlers()` in `src/MenuActions.cs`; pagination, submenu navigation, and Source 2 resources are generated automatically. Start with the [Menu Customization Guide](docs/menu-customization-guide.md).

> The project distinguishes implementation, automated verification,
> ResourceCompiler verification, and in-game acceptance. See the
> [technical whitepaper](docs/technical-whitepaper_CN.md) for the current
> evidence boundaries.

## In-Game Preview

| Page 1: item hover | Page 2: footer hover |
| :---: | :---: |
| ![Swift Particle Menu page 1 with the Loadout item highlighted](screenshoot_1.png) | ![Swift Particle Menu page 2 with the Close action highlighted](screenshoot_2.png) |

## Current Features

- `!bj` or `!blackjack` opens the in-game-accepted single-player blackjack demo with animated dealing/results and event-timed sound.
- `!smb` opens the 60 Hz private Super Mario Bros. campaign with all 32 formal courses plus 13 pipe/bonus/cloud/water/transition areas, four themes, 20 event-sound mappings, and 16 per-player SoundEvent music tracks. Area routes and warp-zone worlds come from the 6502 disassembly; `S` enters pipes. It includes flagpole/castle/final settlement flows, expanded enemies and platforms, water movement, dynamic WORLD-stage HUD digits, and `F` as the reliable close key that also stops the active music GUID. Seam-free rendering, audible recipient-local music, and `F`-driven music cleanup passed single-client acceptance on 2026-07-28; exhaustive campaign and two-client isolation testing remain separate acceptance work.
- `!box`, `.box`, or `box` opens a private four-tile sound menu with bundled images and MP3-derived VSND resources.
- The Box Sound HUD uses one ScreenLocked root particle; CP33/CP34 carry its cursor and hover state, and only changed control points are synchronized.
- The retained Breakout-case drop, trace, and use-key implementation is disabled in the current direct-open mode.
- `!pmenu` opens a ScreenLocked particle HUD that follows the player's view. The plugin consumes the chat command, so it is not broadcast to other players.
- Developers provide either a flat list or a tree using `children`. The authoring tool creates six-row pages, submenu targets, parent-page return paths, and invisible disabled padding automatically; up to 64 generated pages are supported.
- Mouse/view movement drives a continuous cursor. `E` or `Mouse1` activates the target; `R` or `Esc` closes the menu.
- Optional W/S navigation is disabled by default, so opening the menu does not freeze player movement.
- Fixed, FollowPosition, and built-in-particle fallback modes are available for debugging input, entities, and resource installation.
- Menu particles are transmitted only to the player who opened the menu.
- Custom particles and materials are registered through `OnPrecacheResource`; the client and dedicated server must install identical resources.
- Menu content, PNGs, VTEX, MKS, and VPCF resources can all be regenerated from configuration and templates.

ScreenLocked mode creates one networked root particle. The root directly owns the static shell, every page status and item layer, the total-page layer, highlights, footer highlights, and cursor. CP17.z carries the page, CP34.y carries the hover target, and CP33.z/CP34.z carry the continuous cursor position. See [Menu Resource Generator](docs/menu-resource-generator.md) for the detailed topology.

## Player Quick Start

1. Join the server and remain alive.
2. Enter `!pmenu` in chat.
3. Move the mouse over an item or footer action.
4. Press `E` or `Mouse1` to activate it.
5. Press `R` or `Esc` to close at any time.

The chat hook also accepts `!pmenu`, `.pmenu`, `pmenu`, `!swift_particle_menu`, and `.swift_particle_menu`. Documentation, server hints, and future development should consistently use `!pmenu`.

For the sound menu, enter `!box`, select one of the four image tiles, press `E` or `Mouse1` to play it, and press `R` or `Esc` to close.

For blackjack, enter `!bj`, aim at `HIT` or `STAND`, and press `E` or
`Mouse1`. After settlement, the left target starts a new round and the right
target closes the table.

## Commands

| Command | Purpose |
| --- | --- |
| `!bj` / `!blackjack` / `bj` / `blackjack` | Open the server-authoritative single-player blackjack demo |
| `!box` / `.box` / `box` | Open the private four-tile entertainment sound menu |
| `!pmenu` | Recommended player chat command; opens the custom ScreenLocked menu |
| `pmenu` / `swift_particle_menu` / `swift_particle_menu_hud` | Console/raw-command entry points for the same custom ScreenLocked menu |
| `swift_particle_menu_fixed` | Opens the legacy fixed world panel |
| `swift_particle_menu_follow` | Follows player position while preserving the opening view angle |
| `swift_particle_menu_builtin` / `swift_particle_menu_builtin_hud` | Tests the ScreenLocked entity/input chain with built-in particles |
| `swift_particle_menu_builtin_fixed` / `swift_particle_menu_builtin_follow` | Tests the other follow modes with built-in particles |
| `swift_particle_menu_prev` / `swift_particle_menu_next` | Debug commands that move the current item selection |
| `swift_particle_menu_confirm` | Debug command that activates the current target |
| `swift_particle_menu_close` | Closes the active menu |
| `swift_particle_menu_test` / `swift_particle_menu_overlay_test` | Particle and overlay-position tests |
| `!patlas` / `patlas` | Isolated sequence-atlas PoC that cycles digit and blank sequences from one VTEX at runtime |
| `patlas_layout [x y scale\|reload]` | Inspect, live-tune, or reload the atlas PoC placement and scale |
| `!ptext` / `ptext` | Open the independent configurable information panel |
| `ptext_set <rowId> <text>` / `ptext_auto [rowId]` | Override one existing row, or resume one/all configured data providers |
| `ptext_layout [x y scale\|reload]` | Inspect, live-tune, or reload Particle Text placement and scale |

## Configuration Layers

Keep these responsibilities separate:

| What to change | Where | Regeneration/deployment |
| --- | --- | --- |
| Menu title, tree, and visual style | `menu_definition.json` | Run `tools/build_menu.ps1`; pages, navigation, padding, config, resources, and preview are generated |
| Advanced baked appearance and generated pages | `menu_config.json` | Advanced path; regenerate and deploy resources |
| Menu position/scale, cursor sensitivity, W/S, and network thresholds | SwiftlyS2 plugin `config.jsonc` | Hot-reloaded; some layout values require closing and reopening the menu |
| What a leaf item does | `RegisterMenuHandlers()` in `src/MenuActions.cs` | Rebuild and redeploy the plugin |
| Box Sound paths, range, lifetime, and broadcast mode | `box_sounds.json` | Rebuild/redeploy the plugin for config changes; rebuild Source 2 assets when MP3 files change |
| Dynamic Particle Text panel/character pack | `particle_text_ui.json` | Regenerate, compile, and deploy resources; the generated manifest ships with the plugin |
| New particle behavior or renderer structure | `tools/templates` and the generator | Regenerate, compile, and deploy resources |

Do not manually edit generated MKS, VTEX, or VPCF files under `resources_src` for ordinary item, page, text, or style changes. They are reproducible outputs, and no particle-template edit is required for those changes.

## Runtime Plugin Configuration

On first load, the plugin creates `config.jsonc` through the SwiftlyS2 configuration service and watches it for changes. The `Particle menu config loaded from ...` log entry reports the exact path.

```jsonc
{
  "ParticleMenu": {
    "Hud": {
      "ItemScale": 0.18,
      "HighlightScale": 0.18,
      "ItemX": 0.0,
      "TopY": 1.35,
      "PanelY": 0.10,
      "PanelScale": 0.44,
      "ItemSpacing": 0.54,
      "HighlightYOffset": 0.0,
      "CursorSensitivityX": 0.042,
      "CursorRowsPerPitchDegree": 0.20,
      "CursorXLimit": 0.66
    },
    "World": {
      "ScreenDistance": 72.0,
      "WorldDistance": 115.0,
      "ItemHalfWidth": 32.0,
      "ItemHalfHeight": 4.2,
      "ItemSpacing": 8.2,
      "HighlightDepthOffset": 0.65,
      "MaxInteractDistance": 260.0
    },
    "Input": {
      "EnableWsNavigation": false
    },
    "Network": {
      "CursorXStep": 0.004,
      "CursorRowStep": 0.02,
      "CursorSyncIntervalMs": 15,
      "TransmitRefreshIntervalMs": 1000
    }
  }
}
```

Cursor feel is primarily controlled by:

- `CursorSensitivityX`: horizontal sensitivity. Larger values move faster. Valid range: `0.001–0.25`.
- `CursorRowsPerPitchDegree`: vertical sensitivity. Larger values cross rows faster. Valid range: `0.01–1.0`.
- `CursorXLimit`: horizontal travel range, not sensitivity.

Sensitivity, range, input, and network values apply to open menus on the next tick. HUD layout and World values are captured as a session snapshot; close the menu and enter `!pmenu` again after changing them.

## Standalone Dynamic Text Demo

Enter `!pspeed` to open a separate owner-only overlay that displays the player's live horizontal speed. Enter `!pspeed` again, or press `R`/`Esc`, to close it.

This demo is intentionally independent from `!pmenu`: it has its own command, session dictionary, particle root, generated panel/digit assets, tick/update path, transmit filtering, and cleanup lifecycle in `src/DynamicTextDemo.cs`. The normal menu does not create or update any speed entity.

The server samples every 100 ms, rounds the value to `0–9999`, and updates four control-point components only when the displayed integer changes. The fixed VPCF tree contains four digit positions × ten reusable digit selectors; a value update does not create a new entity. See [Particle Experiments and Validation](docs/particle-experiments.md).

The information panel has no mouse, hover, or selection behavior. Its independent `dynamic_text_demo.json` controls screen position, scale, sampling interval, and maximum value. Use `pspeed_layout <x> <y> <scale>` to tune an open panel live, or `pspeed_layout reload` after editing the file.

## Sequence-atlas proof of concept

Enter `!patlas` to open the isolated atlas PoC. It cycles every 750ms through `0123`, `1234`, …, `9012`, and one all-blank step without respawning its particle entity.

The PoC uses one shared digit VTEX and four glyph slots. Each slot copies a CP component into `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER` (attribute 9) through `C_OP_SetFloat`, reducing the resource topology from the current speed demo's 41 particle systems to 5. See [Particle Experiments and Validation](docs/particle-experiments.md) for exact pass/fail criteria.

The standalone `particle_atlas_poc.json` controls placement and scale. Its centered defaults are `X=0`, `Y=0`, and `Scale=0.45`. Run `patlas_layout <x> <y> <scale>` while the panel is open for live tuning, or edit the JSON and run `patlas_layout reload`. It neither reads nor modifies `dynamic_text_demo.json`.

## Reusable Particle Text Runtime

Enter `!ptext` to open the independent configurable information panel. Its
developer-defined `Rows` may be added, removed, or reordered; speed, name, level,
and SteamID are only examples. `ptext_set <rowId> <text>` overrides one existing
row and `ptext_auto [rowId]` resumes one or all configured data providers.

![Configurable information panel running in CS2](docs/images/information-panel-in-game.png)

The generator derives panel height and row layout. Each internal text root exposes
seven glyph slots; a row may request 1–21 Unicode glyphs and is automatically split
into one to three roots. Runtime updates mutate their existing control points
without respawning. See [Particle Text Runtime](docs/particle-text-runtime.md).

The default full character pack uses `tools/charset/` (sourced from
[wy-luke/All-Chinese-Character-Set](https://github.com/wy-luke/All-Chinese-Character-Set), with thanks)
to generate 57 automatically sharded 64-sequence glyph banks covering 3500 common
Chinese characters plus English, digits, punctuation, and common symbols. Runtime
creates only the currently used per-segment/per-bank `segment_bank_M` roots; each
renderer-less root owns seven direct glyph children. The intact baked panel remains
the sole background—there are no text-region cutouts or per-segment backdrops.
Developers only list rare supplemental glyphs; plugin code still passes ordinary
strings.

## Customizing the Menu

For content-first authoring, run or double-click `menu-studio.cmd`. The local visual designer covers both interactive `!pmenu` screens and non-interactive `!ptext` information panels, with live previews, automatic pagination/glyph collection, safe theme presets, validation, one-click project generation, and C# handler stubs. See [Swift Particle Menu Studio](docs/menu-studio.md).

Start with these documents:

- [Swift Particle Menu Studio](docs/menu-studio.md): visually design interactive menus and dynamic information panels without editing layout, PNG, VTEX, or VPCF files.
- [Menu Interaction Internals](docs/menu-interaction-internals.md): how view-angle input becomes a virtual cursor, hover CPs, particle highlights, and debounced activation.
- [Reusable Virtual-Cursor Particle Menus](docs/reusable-particle-menu-guide.md): current reuse boundaries, a three-image tutorial, and the recommended data-driven architecture.
- [Menu Customization Guide](docs/menu-customization-guide.md): change content/style, add pages, implement actions, tune the cursor, and deploy.
- [Offline Menu Preview](docs/menu-preview.md): inspect the generated menu, pagination, hover, cursor, and contrast without starting CS2.
- [Particle Experiments and Validation](docs/particle-experiments.md): the rate-limited `!pspeed` HUD and live sequence-atlas `!patlas` validation.
- [Particle Text Runtime](docs/particle-text-runtime.md): configure the full common character pack, use the runtime encoder, and add rare supplemental glyphs when needed.
- [Workshop Deployment](docs/workshop-deployment.md): publish resources through CS2 Workshop Tools and distribute them with SwiftlyS2 AddonsManager without a menu-specific `gameinfo.gi` edit.
- [Menu Resource Generator](docs/menu-resource-generator.md): PNG, MKS, VTEX, and VPCF generation rules and runtime topology.
- [Source 2 Template Reference](tools/templates/README.md): needed only when adding particle behavior.

The fastest development flow is:

```powershell
# 1. Open Menu Studio and edit content visually
.\menu-studio.cmd
# 2. Click Generate project in the browser
# 3. Implement the generated interactive/dynamic-text stubs
# 4. Publish/compile without installing a local override VPK or gameinfo.gi entry
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
# 5. Publish the addon with CS2 Workshop Manager and add its ID to AddonsManager
# 6. Deploy the plugin, restart/reload as required, and validate with !pmenu
```

## Offline Preview

Generate the current assets and open an interactive browser preview without entering a server:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1
```

The preview composes the actual generated PNG layers, supports mouse hover, selection, Previous/Next/Close, scale adjustment, and custom screenshot backgrounds. It writes `build/menu-preview/index.html`; no local web server or network connection is required. See [Offline Menu Preview](docs/menu-preview.md) for options and accuracy limits.

## Generate or Compile Resources Only

Generate PNG, MKS, VTEX, and VPCF source files in the repository:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

Synchronize the addon content and compile it with Valve's `resourcecompiler.exe`:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

Resource builds are incremental. Unchanged sources and compiled outputs are preserved, and the compiler is skipped when nothing changed. Use `-ForceAssetRebuild` for a full rebuild and `-VerboseAssetCompiler` for compiler diagnostics.

## Build the Plugin

```powershell
dotnet build .\SwiftParticleMenuDemo.csproj
```

Output is written under `build/`.

## Build and Deploy

### Production: Workshop + AddonsManager (Recommended)

Production resource delivery should use CS2 Workshop Tools and [SwiftlyS2-Plugins/AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager). Do not add this project's local override-VPK SearchPath to either client or server `gameinfo.gi`.

Build and deploy the plugin/compiled addon while skipping every local override step:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
```

Then publish or update `swift_particle_menu_demo` through Workshop Manager in CS2 Workshop Tools, and place the resulting Workshop item ID in:

```text
game/csgo/addons/swiftlys2/configs/plugins/AddonsManager/config.jsonc
Main.Addons
```

The Workshop contains the particle/material resources. The `SwiftParticleMenuDemo` C# plugin and its runtime `menu_config.json` are still deployed separately to the server. See [Workshop Deployment](docs/workshop-deployment.md) for the complete steps, AddonsManager commands, and update workflow.

### Local Override Test Only

Running the script with no switches is intended for deliberate local/in-game override testing:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

This default path builds `game/csgo/overrides/swift_particle_menu_demo.vpk`, copies it to the configured dedicated server, and inserts the following line before `Game csgo` in both configured `gameinfo.gi` files:

```text
Game    csgo/overrides/swift_particle_menu_demo.vpk
```

Do not use this menu-specific SearchPath for normal Workshop deployment. If it remains from a previous local test, remove it before validating Workshop delivery so a stale override cannot shadow the Workshop version. This does not apply to SwiftlyS2's own required loader line, `Game csgo/addons/swiftlys2`, which must remain on the server.

Other local-build options:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ServerRoot F:\csgoserver_win\cs2 -Cs2Root "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive"
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ForceAssetRebuild -VerboseAssetCompiler
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -IncludeLegacyAssets
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -IncludePrivateSmb
```

User-supplied private SMB graphics, level, and sound resources are excluded
from VPKs by default. `-IncludePrivateSmb` is only for the asset owner's local development
client/server and must not be used for Workshop or public deployment.

Restart the dedicated server/client after changing a local override VPK or its `gameinfo.gi` mount. Workshop deployment instead relies on AddonsManager to download and mount the same Workshop resource for the server and connecting clients.

## Current Boundaries

- This is not real Panorama UI. There is no DOM or client-side layout engine; a server-side virtual cursor drives a particle.
- Blackjack's current single-player visual and interaction flow passed an in-game acceptance test on 2026-07-27. Multiplayer matches, systematic edge-case rule tests, two-client isolation, and performance benchmarks remain outside that result.
- The private SMB runtime enables the 32 extracted formal courses from WORLD 1-1 through 8-4 and 13 attached auxiliary areas. Compact tile atlases use per-area-set global-to-local sequence maps and stay below the ResourceCompiler-safe 920-sequence ceiling. The expanded campaign, music state machine, special enemies, settlement flows, and two-client isolation still require in-game acceptance before any Git commit.
- The Particle Text runtime supports up to eight developer rows, 21 Unicode glyphs
  per row, and a build-time project-specific atlas. Arbitrary unbounded strings,
  runtime-generated textures, paragraphs, and automatic wrapping remain outside
  the Particle approach.
- The runtime particle topology remains fixed at six slots per page, but `build_menu.ps1` hides this constraint by paginating and adding disabled transparent padding automatically.
- Runtime actions use stable item IDs and dispatch through `src/MenuActions.cs`. String options receive derived IDs; use an explicit object `id` when a visible title may be renamed.
- The current resource namespace represents one custom menu. A named config can replace that menu, but multiple independently addressable menus require separate resource namespaces, particle constants, precache entries, and command routing.
- `resources_src` contains generated output; `tools/templates` is the source of truth for Source 2 text-resource structure.

## Support

If this project is useful to you, you can support its continued development on Ko-fi:

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/K6C623WHCQ)
