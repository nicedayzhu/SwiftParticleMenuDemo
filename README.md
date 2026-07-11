# SwiftParticleMenuDemo

This is a SwiftlyS2 proof of concept for a screen-locked menu made from image materials and particle feedback. It deliberately avoids Panorama XML/custom layout loading.

The custom HUD renderer uses a composite particle layout: one opaque shell particle draws the complete panel background, while six transparent item particles share the exact same canvas, screen offset, and scale. Each item texture has an idle frame and a selected frame. This keeps the menu visually continuous while allowing every row to be animated or tinted independently.

The shell styling mirrors the Panorama prototype under `swift_menu_poc`: charcoal chrome, CS2 gold and ice-blue accents, condensed UI typography, and the native `bluedots_large` background texture stored in `tools/assets/` for reproducible asset generation.

## What It Does

- Spawns one shell particle and six independently controlled item particles.
- Every layer uses the same 1024x1024 coordinate space, so rows align without runtime offset math.
- Each item switches between texture frame 0 (idle) and frame 1 (selected); the duplicated final frame is a resourcecompiler sentinel.
- Default mode is screen-locked: sprites are rebuilt every tick on a near plane parallel to the player's screen, and numeric keys select items.
- Optional fixed/follow-position modes still use player view ray vs. a menu plane for hover.
- Uses `slot1` through `slot6` client commands for reliable numeric selection.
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
swift_particle_menu_select <1-6>
```

`swift_particle_menu`, `pmenu`, and `swift_particle_menu_hud` open the screen-locked pseudo HUD. They expect the custom materials to exist on the client. Use `swift_particle_menu_builtin` or `swift_particle_menu_builtin_hud` to test the entity/input chain without installing custom assets.

`swift_particle_menu_fixed` opens the old fixed world panel. `swift_particle_menu_follow` follows player position but keeps the opening view angle, which preserves aim-hover behavior while moving.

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

- This is not real Panorama UI. There is no DOM, no mouse cursor, and no client-side layout engine.
- HUD mode uses W/S or A/D navigation and numeric selection; it is rendered in the game overlay and does not move with the player's view.
- Fixed/follow-position modes still have hover based on aim direction.
- Asset paths must be preinstalled or distributed on both sides. If the dedicated server cannot resolve a custom material, CS2 can assert with `Serialized nonresident asset`.
