# SwiftParticleMenuDemo

[Chinese](README_CN.md)

SwiftParticleMenuDemo is a SwiftlyS2 example that implements a CS2 particle menu without loading custom Panorama XML. It combines Source 2 particles, image materials, and server-side input events to create a HUD-like menu.

The recommended player entry point is the chat command:

```text
!pmenu
```

The player must be alive. After the menu opens, move the mouse to control the cursor, press `E` or `Mouse1` to activate the current target, and press `R` or `Esc` to close. Previous, Next, and Close are also selectable footer actions.

> This repository is a menu framework and resource-pipeline example. Most developers only need to edit `menu_definition.json` and implement business cases in `src/MenuActions.cs`; pagination and Source 2 resources are generated automatically. See the [Menu Customization Guide](docs/menu-customization-guide.md).

## Current Features

- `!pmenu` opens a ScreenLocked particle HUD that follows the player's view. The plugin consumes the chat command, so it is not broadcast to other players.
- Developers provide a flat option list. The authoring tool automatically creates six-row pages and invisible disabled padding for the final page. Previous, Next, and Close are separate footer actions; up to 64 pages are supported.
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

## Commands

| Command | Purpose |
| --- | --- |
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

## Configuration Layers

Keep these responsibilities separate:

| What to change | Where | Regeneration/deployment |
| --- | --- | --- |
| Menu title and flat option list | `menu_definition.json` | Run `tools/build_menu.ps1`; pages, padding, config, resources, and preview are generated |
| Advanced baked appearance and generated pages | `menu_config.json` | Advanced path; regenerate and deploy resources |
| Menu position/scale, cursor sensitivity, W/S, and network thresholds | SwiftlyS2 plugin `config.jsonc` | Hot-reloaded; some layout values require closing and reopening the menu |
| What an item actually does | `HandleMenuAction` in `src/MenuActions.cs` | Rebuild and redeploy the plugin |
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

## Customizing the Menu

Start with these documents:

- [Menu Customization Guide](docs/menu-customization-guide.md): change content/style, add pages, implement actions, tune the cursor, and deploy.
- [Offline Menu Preview](docs/menu-preview.md): inspect the generated menu, pagination, hover, cursor, and contrast without starting CS2.
- [Menu Resource Generator](docs/menu-resource-generator.md): PNG, MKS, VTEX, and VPCF generation rules and runtime topology.
- [Source 2 Template Reference](tools/templates/README.md): needed only when adding particle behavior.

The fastest development flow is:

```powershell
# 1. Edit menu_definition.json: normally only title and options
# 2. Generate pages/resources, an action-case stub, and open the preview
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1
# 3. Implement cases in src/MenuActions.cs
# 4. Generate and deploy the plugin and resources
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
# 5. Restart the required client/server processes and validate with !pmenu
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

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

By default, this publishes the SwiftlyS2 plugin, incrementally generates and compiles Source 2 resources, repacks the local override VPK, copies the VPK to the dedicated server, and ensures that both client and server `gameinfo.gi` files mount it.

Common options:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipAssetBuild -SkipLocalVpk -SkipGameInfo
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipServerVpk -SkipServerGameInfo
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ServerRoot F:\csgoserver_win\cs2 -Cs2Root "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive"
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ForceAssetRebuild -VerboseAssetCompiler
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -IncludeLegacyAssets
```

Restart the dedicated server after replacing the VPK or changing `gameinfo.gi`. Restart the client if its VPK or mount configuration changed while it was running. The server must resolve and serialize material handles, and the client must render the same resources. Mismatched resources can produce an invisible menu with working input/sounds or a `Serialized nonresident asset` error.

## Current Boundaries

- This is not real Panorama UI. There is no DOM or client-side layout engine; a server-side virtual cursor drives a particle.
- The runtime particle topology remains fixed at six slots per page, but `build_menu.ps1` hides this constraint by paginating and adding disabled transparent padding automatically.
- Runtime actions use stable item IDs and dispatch through `src/MenuActions.cs`. String options receive derived IDs; use an explicit object `id` when a visible title may be renamed.
- The current resource namespace represents one custom menu. A named config can replace that menu, but multiple independently addressable menus require separate resource namespaces, particle constants, precache entries, and command routing.
- `resources_src` contains generated output; `tools/templates` is the source of truth for Source 2 text-resource structure.
