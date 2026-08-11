# Menu Customization Guide

[Chinese](menu-customization-guide_CN.md)

This guide covers the shortest path for turning the current `!pmenu` example into an application menu. For ordinary work, a developer provides the menu title and options, implements the option handlers, and leaves pagination and Source 2 resources to the tools.

## The Three Files Most Developers Need

| File | Purpose |
| --- | --- |
| `config/authoring/menu_definition.json` | Author-friendly title and menu tree |
| `src/MenuActions.cs` | Application behavior after an option is selected |
| SwiftlyS2 `config.jsonc` | Optional runtime layout and cursor tuning |

`config/runtime/menu_config.json`, PNG, MKS, VTEX, and VPCF files are generated or advanced implementation details. Do not edit files under `resources_src` for normal menu customization.

## 1. Define the Menu

The minimum definition is:

```json
{
  "title": "My Server Menu",
  "options": [
    "Inventory",
    "Loadout",
    "Market",
    "Settings",
    "Help",
    "About"
  ]
}
```

The list is flat. It may contain any number from 1 to 384; the author does not create pages or placeholders.

The included `config/schemas/menu_definition.schema.json` provides validation and autocomplete in editors that support JSON Schema.

For each string option, the tool derives an action ID such as `Inventory` → `inventory` and `Trade Offers` → `trade_offers`. When an ID must remain unchanged after renaming the visible title, use the optional object form:

```json
{
  "id": "inventory.open",
  "title": "Player Inventory",
  "subtitle": "Browse player items",
  "accent": "#65B8FF"
}
```

Only `title` is required in an object. `id`, `subtitle`, and `accent` are optional. Explicit IDs must start with a letter, may contain letters, digits, `.`, `_`, or `-`, and must be unique.

Optional menu-wide fields include:

```json
{
  "title": "My Server Menu",
  "eyebrow": "MY SERVER",
  "hint": "MOUSE AIM   E SELECT   R / ESC CLOSE",
  "footer": "MY COMMUNITY",
  "closeGlyph": "X",
  "accent": "#E4AE39",
  "options": ["Inventory", "Settings"]
}
```

## 2. Generate and Preview

Run one command from the repository root:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1
```

It performs all authoring boilerplate:

1. Validates `config/authoring/menu_definition.json`.
2. Splits the flat options into six-row pages.
3. Adds invisible disabled slots to an incomplete final page.
4. Writes the runtime/resource input `config/runtime/menu_config.json`.
5. Writes ready-to-paste action cases to `build/menu-authoring/MenuActions.generated.cs.txt`.
6. Regenerates the PNG layers and opens the offline interactive preview.

Use `-NoOpen` in automation to generate the preview without launching a browser, or `-NoPreview` when only `config/runtime/menu_config.json` and the action stub are needed. Custom paths are available through `-DefinitionPath`, `-OutputPath`, and `-ActionStubPath`.

The six-row shape remains an internal particle-layout constraint. Disabled padding is not drawn and cannot be hovered, selected, or reached with W/S navigation.

## 3. Implement Option Handlers

Edit only `HandleMenuAction` in `src/MenuActions.cs`:

```csharp
private void HandleMenuAction(IPlayer player, MenuActionContext action)
{
    switch (action.Id)
    {
        case "inventory.open":
            player.SendChat("[Menu] Opening inventory...");
            OpenInventory(player);
            break;

        case "settings":
            OpenSettings(player);
            break;

        default:
            player.SendChat($"[Menu] No handler for '{action.Id}'.");
            break;
    }
}
```

The generated action-case file can be pasted into this method and then filled in. `MenuActionContext` supplies:

| Property | Meaning |
| --- | --- |
| `Id` | Stable business routing key |
| `Label` | Current visible title |
| `PageIndex` | Zero-based generated page index |
| `ItemIndex` | Zero-based slot index on that page |
| `Source` | Input source such as mouse/button |

Route by `Id`, not page and index. Reordering options then does not change behavior. The menu closes after the handler returns. Handler exceptions are logged and reported to the player instead of escaping the selection event.

## Code Integration API

Code holding a `SwiftParticleMenuDemoPlugin` instance can open or close the menu
on the game thread without synthesizing a chat command:

```csharp
plugin.TryOpenParticleMenu(player);
plugin.TryCloseParticleMenu(player.Slot);
```

Opening safely replaces the player's existing session. Both methods return a
`bool` for invalid/dead players or absent sessions rather than requiring
exception control flow.

The same pattern applies to the information panel:

```csharp
plugin.TryOpenParticleTextPanel(player);
plugin.TryPushParticleTextRowValue(player.Slot, "notice", "Round starts soon");
plugin.TrySetParticleTextRowValue(player.Slot, "notice", "Maintenance");
plugin.TryCloseParticleTextPanel(player.Slot);
```

`TryPush...` is for continuously supplied `Push` values; `TrySet...` is the
equivalent of `ptext_set` and remains a manual override until `ptext_auto`
resumes the provider. All methods return `false` for invalid players, closed
panels, or unknown rows. `notice` is the compatibility alias for the default
`custom_4` row; production projects should use their own stable row IDs.

## 4. Optional Styling

Most projects should begin with the defaults. If needed, add a `style` object to `config/authoring/menu_definition.json`:

```json
"style": {
  "panelTopAlpha": 248,
  "panelTopColor": "#343532",
  "panelLeftAccentWidth": 5,
  "rowBackgroundAlpha": 30,
  "rowBackgroundColor": "#F1EEE7",
  "backgroundTextureOpacity": 0.0,
  "backgroundTextureTileSize": 576,
  "backgroundTextureTint": "#D6D0C4"
}
```

Colors use `#RRGGBB`; alpha values use `0–255`. Re-run `build_menu.ps1` after changing baked text or style.

Advanced authors may edit the generated `config/runtime/menu_config.json` directly and run `tools/preview_menu.ps1` or `tools/generate_menu_assets.ps1`. Do not alternate between that advanced path and `build_menu.ps1`, because the authoring tool intentionally replaces the runtime config from the simpler definition.

## 5. Cursor and Layout Tuning

SwiftlyS2 creates the plugin `config.jsonc` on first load. The server log reports its exact path.

```jsonc
{
  "ParticleMenu": {
    "Hud": {
      "PanelScale": 0.44,
      "PanelY": 0.10,
      "CursorSensitivityX": 0.042,
      "CursorRowsPerPitchDegree": 0.20,
      "CursorXLimit": 0.66
    },
    "Input": {
      "EnableWsNavigation": false
    }
  }
}
```

- Increase `CursorSensitivityX` for faster horizontal movement; decrease it for slower movement.
- Increase `CursorRowsPerPitchDegree` to cross rows faster vertically.
- `CursorXLimit` changes horizontal travel range, not sensitivity.
- `PanelScale` and `PanelY` change size and vertical position.

Sensitivity and range hot-reload. Close and reopen `!pmenu` after changing layout values so the session uses a fresh layout snapshot.

For the runtime path from view-angle deltas through hit testing and CP replication
to VPCF highlights, see [Menu Interaction Internals](menu-interaction-internals.md).

## 6. Build and Deploy

For production/community servers, distribute Source 2 resources through CS2 Workshop Tools and [SwiftlyS2 AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager). Build without installing the repository's local override VPK or its menu-specific `gameinfo.gi` entry:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
```

Publish or update the compiled `swift_particle_menu_demo` addon with Workshop Manager, then configure its numeric item ID under `Main.Addons` in:

```text
game/csgo/addons/swiftlys2/configs/plugins/AddonsManager/config.jsonc
```

The Workshop item delivers particle/material resources to the server and clients. Deploy the C# plugin and its runtime `menu_config.json` separately to `game/csgo/addons/swiftlys2/plugins/SwiftParticleMenuDemo`.

Do not add `Game csgo/overrides/swift_particle_menu_demo.vpk` to a production client or server `gameinfo.gi`. That line is created only by the optional local override test flow. SwiftlyS2's own `Game csgo/addons/swiftlys2` loader entry is separate and must remain installed on the server.

See [Workshop Deployment](workshop-deployment.md) for Workshop Manager steps, the complete AddonsManager configuration, server-console commands, updates, and the local-test alternative.

The plugin reads deployed `menu_config.json` on load, not by hot reload. Reload the plugin or restart the server after replacing it.

## Advanced Boundary: Multiple Independent Menus

The authoring tool creates one pageable menu in the existing `particles/swift_particle_menu` namespace. Replacing the menu behind `!pmenu` is supported directly.

Running several independent menus at the same time requires separate resource namespaces, root-particle constants, precache entries, and command routing. Copying `config/authoring/menu_definition.json` alone is not sufficient because the generated resources would otherwise overwrite each other.

## Validation Checklist

- `tools/build_menu.ps1` reports the expected option, page, and hidden-padding counts.
- The offline preview shows the correct text and no visible padding rows.
- Every production option has a case in `src/MenuActions.cs`.
- `dotnet build` completes without errors.
- An alive player can open the menu with `!pmenu`.
- Reordering options does not change the action reached by an explicit ID.
- Previous, Next, Close, `E`, `Mouse1`, `R`, and `Esc` behave correctly.
- The Workshop item ID is present in AddonsManager `Main.Addons`, and `sw_searchpath` confirms it is mounted.
- Production `gameinfo.gi` has no menu-specific `Game csgo/overrides/swift_particle_menu_demo.vpk` line.

## Troubleshooting

### The generated handler ID changed after renaming an option

String options derive IDs from their title. Convert that option to the object form and assign an explicit `id` before wiring long-lived behavior.

### Text changed in JSON but the game still shows old text

Text is baked into PNG/VTEX resources. Run `build_menu.ps1`, compile again, and update the existing Workshop item. Keep the same Workshop ID in AddonsManager.

### Input and sounds work, but the menu is invisible

Use AddonsManager's `sw_searchpath` server-console command to confirm that the Workshop VPK is mounted. Also verify that the configured Workshop ID is correct and that the server has downloaded the current item. `Serialized nonresident asset` usually indicates that the server cannot resolve the resource.

### Invalid configuration still opens a menu

The plugin falls back to built-in pages when deployed `menu_config.json` is missing or invalid. Check server warnings. Generated pages contain exactly six slots; enabled slots require a title, while disabled padding slots may be blank.
