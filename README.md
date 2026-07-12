# SwiftParticleMenuDemo

This is a SwiftlyS2 proof of concept for a screen-locked menu made from image materials and particle feedback. It deliberately avoids Panorama XML/custom layout loading.

The custom HUD renderer uses one root VPCF with an ordered child list: the root renders the outer shell and owns one reusable highlight, six item cards, and one reusable cursor. Source 2 creates and starts the whole collection from one network entity, eliminating cross-entity start ordering without duplicating focus assets per row.

The shell styling mirrors the proven `menu_panel` language: clean neutral gunmetal, restrained CS2 amber, warm off-white text, a full-height gold rail, and readable Segoe UI typography. The optional native `bluedots_large` texture remains in `tools/assets/` for reproducible variants, but the default theme disables it to keep the particle panel crisp over detailed maps.

## What It Does

- Spawns one networked root particle with eight children: one highlight, six ordered item cards, and one cursor.
- Uses the child list for deterministic render order: outer shell below, six static item cards, then the single highlight and cursor overlays.
- Sends the selected item through CP34.y; the highlight maps that index onto the shared 1024px row grid.
- Sends continuous cursor X/Y through CP33.z and CP34.z, so view movement moves one pointer instead of switching row-specific particles.
- Uses one `menu_highlight` and one `menu_cursor` PNG/MKS/VTEX/VPCF set; selected item PNG frames are not used at runtime.
- Default mode is a game-overlay particle HUD: move the mouse to highlight, then press E or Mouse1 to select.
- Optional W/S item navigation can be enabled through the runtime plugin configuration.
- Optional fixed/follow-position modes still use player view ray vs. a menu plane for hover.
- Uses `R`/`Esc` as close when those buttons are visible to the server.
- Sends particle effects on open, hover, and selection.
- Sends local UI sounds to the player on open, select, and close through the client `play` command.
- Sets transmit state so spawned menu sprites are visible only to the opening player.
- Adds custom materials and particles to the server precache manifest through `OnPrecacheResource`.

## Commands

```text
swift_particle_menu
pmenu
swift_particle_menu_hud
swift_particle_menu_fixed
swift_particle_menu_follow
swift_particle_menu_builtin
swift_particle_menu_builtin_hud
swift_particle_menu_builtin_fixed
swift_particle_menu_builtin_follow
swift_particle_menu_close
```

`swift_particle_menu`, `pmenu`, and `swift_particle_menu_hud` open the screen-locked pseudo HUD. They expect the custom materials to exist on the client. Use `swift_particle_menu_builtin` or `swift_particle_menu_builtin_hud` to test the entity/input chain without installing custom assets.

`swift_particle_menu_fixed` opens the old fixed world panel. `swift_particle_menu_follow` follows player position but keeps the opening view angle, which preserves aim-hover behavior while moving.

## Runtime Plugin Configuration

Runtime tuning uses SwiftlyS2's plugin configuration service rather than compile-time constants. On first load the plugin creates `config.jsonc` under its SwiftlyS2 plugin configuration directory and watches it with `reloadOnChange`.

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

Reloaded values are validated and clamped before use. Cursor sensitivity/range, input behavior, and network timing changes apply to open menus on the next server tick. `Input.EnableWsNavigation` defaults to `false`, making mouse-pointer navigation the standard behavior and leaving player movement unrestricted while the menu is open. Set it to `true` only when W/S row navigation is desired; in that mode player movement is frozen so navigation input cannot also move the player. Toggling the option at runtime immediately synchronizes movement state for open menus. HUD layout and world-interaction values are captured as a validated session snapshot; close and reopen an existing menu to apply those changes without creating a display/hitbox mismatch. Resource paths, the fixed six-row topology, and texture-grid coordinates remain compile-time constants because they must match the generated VPCF/PNG assets.

This runtime `config.jsonc` is separate from repository `menu_config.json`: the latter drives generated menu artwork and item labels.

## Generate And Compile Assets

Generate PNGs in this repo:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

Menu text and style inputs live in `menu_config.json`. The same file is copied with the plugin publish output so server-side selection feedback uses the same item titles as the generated particle art. To generate with another menu definition:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1 -ConfigPath .\menu_config.json
```

More details are in `docs/menu-resource-generator.md`.

Compile them into a CS2 addon with Valve's resource compiler:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

The build script copies the material source files to:

```text
<CS2>\content\csgo_addons\swift_particle_menu_demo\materials\swift_particle_menu
```

and asks `resourcecompiler.exe` to output compiled assets under:

```text
<CS2>\game\csgo_addons\swift_particle_menu_demo
```

For this demo, the override VPK must be mounted by both the dedicated server and the local client. The server needs the material resources to be resident before it can serialize sprite material handles, and the client needs the same resources to render them. For a public server, ship the compiled `.vmat_c` and `.vtex_c` resources through your normal addon/VPK/workshop distribution path. The plugin cannot make a stock client render arbitrary new images by itself.

The plugin also registers the custom materials and particles in `OnPrecacheResource`. Both pieces matter: the VPK/SearchPath makes the files findable, while the precache manifest makes Source 2 treat the referenced material handles as resident for network serialization. UI sounds are not added to the server manifest; they are played locally through the client `play` command with stock `sounds/ui/...` paths.

The custom menu materials intentionally mirror CS2's stock sprite materials such as `materials/sprites/640hud1.vmat_c`: they use `csgo_unlitgeneric.vfx`, alpha blending, and disabled Z buffering so the menu reads like a screen overlay instead of a lit world surface.

## Build Plugin

```powershell
dotnet build .\SwiftParticleMenuDemo.csproj
```

The output goes to `build/`.

## Build And Deploy

```powershell
powershell -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

By default this publishes the SwiftlyS2 plugin to `F:\csgoserver_win\cs2`, recompiles the Source 2 menu materials, repacks the local override VPK, copies that VPK to the dedicated server, and ensures both `gameinfo.gi` files mount it.

Restart the dedicated server after changing `gameinfo.gi` or replacing the override VPK. Restart the local client too if it was already running while the local `gameinfo.gi` was changed.

Useful switches:

```powershell
powershell -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipAssetBuild -SkipLocalVpk -SkipGameInfo
powershell -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipServerVpk -SkipServerGameInfo
powershell -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ServerRoot F:\csgoserver_win\cs2 -Cs2Root "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive"
powershell -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -MenuConfigPath .\menu_config.json
```

## Practical Limits

- This is not real Panorama UI. There is no DOM or client-side layout engine; the visible pointer is a particle driven by a server-side virtual cursor.
- HUD mode uses mouse-pointer navigation and E/Mouse1 confirmation without freezing player movement. Optional W/S row navigation is disabled by default; enabling it also freezes movement while the menu is open.
- Fixed/follow-position modes still have hover based on aim direction.
- Asset paths must be preinstalled or distributed on both sides. If the dedicated server cannot resolve a custom material, CS2 can assert with `Serialized nonresident asset`.
