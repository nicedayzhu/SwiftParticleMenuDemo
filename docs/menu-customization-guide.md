# Menu Customization Guide

[Chinese](menu-customization-guide_CN.md)

This guide uses the current `!pmenu` ScreenLocked menu to explain how to change content and appearance, add pages, replace items, connect business actions, tune the cursor, and generate and deploy resources.

## Understand the Four Responsibility Layers

| Layer | Responsibility | Main files |
| --- | --- | --- |
| Menu content | Titles, hints, pages, item text, and colors | `menu_config.json` |
| Runtime interaction | Menu position/scale, cursor sensitivity, W/S, and network thresholds | SwiftlyS2 plugin `config.jsonc` |
| Business actions | What happens after an item is selected | `src/SwiftParticleMenuDemoPlugin.cs` |
| Source 2 resources | PNG rendering and MKS/VTEX/VPCF structure | `tools/generate_menu_assets.ps1`, `tools/templates` |

For ordinary customization, edit JSON and application C# only. `resources_src` contains generated output and should not be edited manually. Changing text, items, or pages does not require VPCF edits.

## 1. Change Shared Content and Style

Open `menu_config.json` at the repository root:

```json
{
  "title": "My Server Menu",
  "eyebrow": "MY SERVER",
  "closeGlyph": "X",
  "hint": "MOUSE AIM   E SELECT   R / ESC CLOSE",
  "footer": "MY COMMUNITY",
  "itemsPerPage": 6,
  "style": {
    "panelTopAlpha": 248,
    "panelBottomAlpha": 245,
    "panelTopColor": "#343532",
    "panelBottomColor": "#282927",
    "panelShadowAlpha": 0,
    "panelLeftAccentWidth": 5,
    "rowBackgroundAlpha": 30,
    "rowBackgroundColor": "#F1EEE7",
    "backgroundTextureOpacity": 0.0,
    "backgroundTextureTileSize": 576,
    "backgroundTextureTint": "#D6D0C4"
  }
}
```

Common fields:

- `title`: main heading.
- `eyebrow`: small text above the heading.
- `hint`: input instructions. Keep this synchronized with any server-specific key convention.
- `footer`: footer branding.
- `panelTopColor` and `rowBackgroundColor`: shell and item background colors.
- `panelLeftAccentWidth`: width of the left accent rail.
- `backgroundTextureOpacity`: opacity of the optional dot texture; `0` is the clearest default.

Colors use `#RRGGBB`, and alpha values use `0–255`. Text and colors are baked into PNG/VTEX resources, so changing them requires resource regeneration and deployment. Reloading only the plugin does not update compiled textures.

## 2. Change or Add an Item

Each item has this shape:

```json
{
  "number": "1",
  "title": "Inventory",
  "subtitle": "Browse player items",
  "accent": "#E4AE39"
}
```

- `number`: display text only; it is not a business route.
- `title`: visible title. The current runtime also reads this field as the selection-feedback label.
- `subtitle`: supporting text used only when generating the image.
- `accent`: row accent color.

Every page must currently contain exactly six items. Put a seventh feature on a new page. Do not change `itemsPerPage` to seven: the generator rejects it, and the plugin falls back to built-in pages when the runtime menu configuration is invalid.

If a page currently needs only four features, retain all six slots. Use placeholders such as `Coming Soon` and return an explicit unavailable message from the action dispatcher instead of deleting two rows.

## 3. Add a Page

Append another object containing exactly six items to the `pages` array:

```json
{
  "pages": [
    {
      "items": [
        { "number": "1", "title": "Inventory", "subtitle": "Browse items", "accent": "#E4AE39" },
        { "number": "2", "title": "Loadout", "subtitle": "Equip presets", "accent": "#E4AE39" },
        { "number": "3", "title": "Market", "subtitle": "Open market", "accent": "#E4AE39" },
        { "number": "4", "title": "Craft", "subtitle": "Combine materials", "accent": "#E4AE39" },
        { "number": "5", "title": "Settings", "subtitle": "Tune options", "accent": "#E4AE39" },
        { "number": "6", "title": "Help", "subtitle": "View guidance", "accent": "#E4AE39" }
      ]
    },
    {
      "items": [
        { "number": "1", "title": "Profile", "subtitle": "View profile", "accent": "#65B8FF" },
        { "number": "2", "title": "Collection", "subtitle": "Saved collection", "accent": "#65B8FF" },
        { "number": "3", "title": "Favorites", "subtitle": "Favorite items", "accent": "#65B8FF" },
        { "number": "4", "title": "Offers", "subtitle": "Active offers", "accent": "#65B8FF" },
        { "number": "5", "title": "History", "subtitle": "Recent activity", "accent": "#65B8FF" },
        { "number": "6", "title": "About", "subtitle": "Plugin information", "accent": "#65B8FF" }
      ]
    }
  ]
}
```

Do not add a `totalPages` field. The generator derives it from `pages.length` and generates the correct Previous/Next enabled state. The current maximum is 64 pages.

## 4. Connect Real Functionality to an Item

Changing JSON does not automatically open an inventory, market, or settings service. The default `SelectItem` behavior is:

1. Read `(PageIndex, item index)` and `title`.
2. Play the selection sound.
3. Report the selection in player chat.
4. Close the menu.

Find `SelectItem` in `src/SwiftParticleMenuDemoPlugin.cs` and dispatch application logic by page and item index. Indices are zero-based:

```csharp
private void ExecuteMenuAction(IPlayer player, int pageIndex, int itemIndex)
{
    switch ((pageIndex, itemIndex))
    {
        case (0, 0):
            player.SendChat("[Menu] Opening inventory...");
            // Call the inventory service.
            break;
        case (0, 1):
            player.SendChat("[Menu] Opening loadout...");
            // Call the loadout service.
            break;
        case (1, 0):
            player.SendChat("[Menu] Opening profile...");
            // Call the player-profile service.
            break;
        default:
            player.SendChat("[Menu] This action is not implemented yet.");
            break;
    }
}
```

After `SelectItem` obtains a valid `player`, call:

```csharp
ExecuteMenuAction(player, session.PageIndex, index);
```

If the action should close the menu, retain the final `session.Closing = true` and `CloseSession(...)` calls. If it should keep the menu open, enter a custom subflow, or wait asynchronously, adjust the session lifecycle so the menu is not destroyed first.

### Recommended Production Extension: Stable Action IDs

Dispatching by `(pageIndex, itemIndex)` works with the current code, but reordering items changes business meaning. For long-term maintenance, add a stable field to each JSON item:

```json
{
  "id": "inventory.open",
  "number": "1",
  "title": "Inventory",
  "subtitle": "Browse player items",
  "accent": "#E4AE39"
}
```

The current loader does not read `id`. Adopting this design requires extending the `MenuPage`/item model, `TryReadMenuPage`, and `SelectItem`, then dispatching by ID. Adding the JSON field alone has no runtime effect.

## 5. Tune Menu Position, Scale, and Cursor

After the plugin has run once, SwiftlyS2 creates `config.jsonc`. The server log entry `Particle menu config loaded from ...` reports its exact path.

### Cursor Sensitivity

```jsonc
{
  "ParticleMenu": {
    "Hud": {
      "CursorSensitivityX": 0.042,
      "CursorRowsPerPitchDegree": 0.20,
      "CursorXLimit": 0.66
    }
  }
}
```

- Horizontal movement too slow: increase `CursorSensitivityX`, for example from `0.042` to `0.055`.
- Horizontal movement too fast: decrease `CursorSensitivityX`.
- Vertical row movement too slow: increase `CursorRowsPerPitchDegree`, for example from `0.20` to `0.24`.
- Vertical movement too sensitive: decrease `CursorRowsPerPitchDegree`.
- Cannot reach the side buttons: check `CursorXLimit`; it controls travel range, not speed.

Valid ranges are `CursorSensitivityX 0.001–0.25`, `CursorRowsPerPitchDegree 0.01–1.0`, and `CursorXLimit 0.05–2.0`. Values are automatically clamped.

Adjust one value at a time by roughly 10%–25%. Sensitivity and range hot-reload and apply to an already open menu on the next tick.

### HUD Layout

| Field | Purpose |
| --- | --- |
| `PanelScale` | Overall composite-menu scale |
| `PanelY` | Overall composite-menu vertical position |
| `ItemX` | Menu/cursor initial horizontal position |
| `ItemScale` | Legacy/fallback item scale |
| `HighlightScale` | Legacy/fallback highlight scale |
| `ItemSpacing` | Legacy/fallback item spacing |
| `HighlightYOffset` | Legacy/fallback highlight Y offset |

HUD layout and World settings are captured as a session snapshot when the menu opens. After saving these settings, close the menu and enter `!pmenu` again to apply them completely.

### W/S Navigation

```jsonc
"Input": {
  "EnableWsNavigation": true
}
```

The default is `false`. When enabled, W/S moves between item rows and player movement is frozen while the menu is open so navigation input does not also move the character. Mouse cursor navigation remains the recommended primary interaction.

## 6. Generate, Build, and Deploy

### Recommended: Modify the Default Menu

Save the version being shipped as the root `menu_config.json`, then run:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

This publishes the plugin, generates and compiles resources, creates the local VPK, copies it to the dedicated server, and installs both SearchPaths.

Generate files only for inspection:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

Generate the same resources and inspect them in the interactive offline preview:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1
```

See [Offline Menu Preview](menu-preview.md) for named configurations, controls, and accuracy limits.

Compile Source 2 resources only:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

### Named Menu Configurations

Multiple design files can be retained:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1 -ConfigPath .\menu_config.inventory.json
```

However, `-MenuConfigPath` currently controls only resource generation/compilation. `dotnet publish` still publishes the root `menu_config.json`. When releasing a named configuration, ensure the same file is installed as `menu_config.json` in the plugin publish/server directory, or the image text and runtime selection feedback can differ. The plugin reads this menu configuration only during load, so reload the plugin or restart the server after replacing it; unlike runtime `config.jsonc`, it is not hot-reloaded.

The safest release workflow is to use named configurations during design, copy the chosen version to the root `menu_config.json`, and then run the complete deployment.

## 7. Decide What “Another Menu” Means

There are two distinct requirements:

### Replace the Existing `!pmenu`

Replace `menu_config.json`, update the `SelectItem` actions, and redeploy. Resources continue to use the `particles/swift_particle_menu` namespace.

### Provide Multiple Independent Menus in One Plugin

Copying JSON is not sufficient because generation would overwrite the same resource namespace. This requires further work:

1. Give the new menu an independent material/particle resource prefix.
2. Let the generator accept an output namespace or menu ID.
3. Add the corresponding root-particle constant and precache entries to the plugin.
4. Add a chat/application entry point and route it to the correct page and resource set.
5. Give each menu its own action IDs or dispatcher.

The current repository demonstrates one replaceable, pageable `!pmenu`; it is not a multi-namespace menu registry.

## 8. Validation Checklist

After deployment, verify that:

- An alive player can open the menu with `!pmenu`.
- `!pmenu` is not broadcast in public chat.
- Every page contains exactly six items and Previous/Next states are correct.
- The cursor can reach all six rows and Previous, Next, and Close.
- `E` and `Mouse1` activate targets; `R` and `Esc` close the menu.
- Visible item titles match server-side feedback labels.
- Every implemented item executes the correct business action, and unimplemented items provide explicit feedback.
- Only the player who opened the menu sees its particles.
- Client and server use the same VPK and no stale resources remain after restart.

## Troubleshooting

### Input and Sounds Work, but the Menu Is Invisible

Confirm that the client and server both install and mount the same override VPK, that the plugin precaches the referenced particles, and that VPCF overlay renderers retain their size fields. A server-side `Serialized nonresident asset` error usually means the server cannot resolve the material.

### Text Changed, but the Game Still Shows the Old Version

Text is baked into PNG/VTEX resources. Regenerate, recompile, repack the VPK, and restart the client. Reloading only the C# plugin does not update textures.

### Selection Feedback Does Not Match the Image

The plugin reads `menu_config.json` from its deployment directory, while the image comes from the configuration passed to the generator. Ensure both are the same file, especially when using `-MenuConfigPath`.

### An Invalid Configuration Still Produces a Menu

The plugin falls back to built-in pages when `menu_config.json` is missing or invalid. Check server warnings. Every page must contain exactly six items with non-empty `title` values.

### Cursor Motion Is Noisy or Produces Too Many Network Updates

Tune sensitivity first, then consider `Network.CursorXStep`, `CursorRowStep`, and `CursorSyncIntervalMs`. These are synchronization thresholds, not feel/sensitivity controls. Values that are too small increase updates; values that are too large make cursor motion appear stepped.
