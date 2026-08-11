# Menu Resource Generator

[Chinese](menu-resource-generator_CN.md)

This document explains how generated `config/runtime/menu_config.json` produces PNG, MKS, VTEX, and VPCF resources and describes the ScreenLocked particle topology. Ordinary developers should start from `config/authoring/menu_definition.json` and the [Menu Customization Guide](menu-customization-guide.md); this document is for advanced resource work. Players still open the runtime menu with `!pmenu`.

## Why the Final Asset Is PNG

Source 2's VTEX pipeline consumes raster image frames, and VPCF resources see compiled texture frames. Even when an SVG is used as the design source, it must be rasterized before compilation. The current recommended flow is:

```text
JSON menu data/style -> PowerShell + System.Drawing PNG rendering -> VTEX -> compiled texture
```

SVG remains useful for source icons or vector decoration, but the final layer should be converted to PNG. Do not treat manually edited PNG files as the only source of truth.

## Authoring and Generator Entry Points

The normal authoring command converts a menu tree into pages, hidden disabled padding, stable action IDs, `config/runtime/menu_config.json`, an action-case stub, resources, and an offline preview:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1
```

The lower-level resource generator accepts the complete `config/runtime/menu_config.json` format.

The default configuration is `config/runtime/menu_config.json`.

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

Use another configuration:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1 -ConfigPath .\menu_config.inventory.json
```

The script requires PowerShell 7. When started from Windows PowerShell 5.1, it relaunches itself with `pwsh` to avoid font-antialiasing differences between System.Drawing runtimes.

PowerShell/System.Drawing continues to render images; template extraction applies only to Source 2 text resources. The generator normalizes line endings before comparing output, so LF/CRLF-only differences do not rewrite files or create meaningless Git changes.

## Configuration Structure

```json
{
  "title": "Swift Particle Menu",
  "eyebrow": "SERVER MENU",
  "closeGlyph": "X",
  "hint": "MOUSE AIM   E SELECT   R / ESC CLOSE",
  "footer": "SWIFT MENU",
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
  },
  "pages": [
    {
      "items": [
        { "id": "inventory", "number": "1", "title": "Inventory", "subtitle": "Browse player items", "accent": "#E4AE39", "enabled": true },
        { "number": "2", "title": "Loadout", "subtitle": "Equip saved presets", "accent": "#E4AE39" },
        { "number": "3", "title": "Market", "subtitle": "Open trade actions", "accent": "#E4AE39" },
        { "number": "4", "title": "Craft", "subtitle": "Combine materials", "accent": "#E4AE39" },
        { "number": "5", "title": "Settings", "subtitle": "Tune menu options", "accent": "#E4AE39" },
        { "number": "6", "title": "Help", "subtitle": "View menu guidance", "accent": "#E4AE39" }
      ]
    }
  ]
}
```

Field responsibilities:

- `title`, `eyebrow`, `hint`, `footer`, and `closeGlyph`: shared menu text.
- `style`: shell, row background, accents, and the optional background texture.
- `pages`: the page array; total pages are always derived from `pages.length`.
- `id`: runtime business routing key.
- `number`, `title`, `subtitle`, and `accent`: display data for one item.
- `enabled`: disabled slots render as transparent layers and cannot be targeted; normally generated only as final-page padding.

The particle topology requires `itemsPerPage` to equal `6`, and the lower-level configuration must contain exactly six slots per page. `build_menu.ps1` hides this constraint by paginating a flat list and adding disabled transparent slots automatically. The generator supports 1–64 pages. Previous, Next, and Close do not consume item rows. A legacy top-level `items` array is still accepted as a single page.

`config/runtime/menu_config.json` generates the artwork and is published as `menu_config.json` in the plugin directory so runtime code can read each item's `id`, `title`, and `enabled` state. Menu position, cursor behavior, World hit testing, and network thresholds belong to SwiftlyS2 runtime `config.jsonc`. Business behavior is implemented in `src/MenuActions.cs`.

## Style Fields

`menu_shell` uses `panelTopColor`/`panelTopAlpha` as a continuous gunmetal surface. `panelBottomColor`/`panelBottomAlpha` remain available to the legacy panel generator. `panelShadowAlpha` defaults to `0`, and `panelLeftAccentWidth` defaults to `5`. `rowBackgroundColor` and `rowBackgroundAlpha` control the idle item background.

`backgroundTextureOpacity`, `backgroundTextureTileSize`, and `backgroundTextureTint` control the optional `bluedots_large` texture baked into `menu_shell.png`. The default opacity is `0`, because fine dots can become noisy after particle compression and over detailed maps. This texture is not a runtime CSS layer.

The current typography uses Segoe UI/Segoe UI Semibold. Each item layer contains a complete row background, number, accent, title, and subtitle. The shell contains only page-independent structure and empty footer-button surfaces.

## Generated Output and Incremental Behavior

For each page, the generator creates:

- Six single-frame item PNG/MKS/VTEX/VPCF resource sets.
- One single-frame page-status PNG/MKS/VTEX/VPCF resource set.
- Seven corresponding direct child references in the root.

The page-independent shell, total-page layer, highlights, and cursor are updated by content. Appending a page does not needlessly rewrite existing item resources whose content did not change; it adds the new page resources and updates the root, total-page layer, and the previous final page's Next state.

The same generator also emits the separate dynamic-text demo namespace: one panel, ten reusable digit textures, forty slot/digit selector particles, and `dynamic_text_demo_root.vpcf`. These resources are not children of `menu_hud_root.vpcf`.

The generator also emits the isolated `!patlas` validation resources: one PoC panel, one shared VTEX containing eleven `0–9 + blank` sequences, four glyph-slot particles, and `particle_ui_atlas_poc_root.vpcf`. They validate sequence-atlas behavior and are not part of either the normal menu or `!pspeed` session.

The generator also invokes `generate_particle_text_assets.ps1`. Version 2
developer `Rows` determine panel height and glyph capacity. It emits one baked
panel, 64-sequence micro-banks (57 for the current 3630-glyph full pack), one
renderer-less seven-slot `segment_bank_M` root per bank, its seven direct
slot/bank glyph-child VPCFs, a panel root, a whole-panel preview, and the runtime
manifest. Each row is automatically split into one to three logical seven-glyph
segments. Runtime text is batched by `(segment, bank)`: one stable bank-root
entity owns all seven slots for that pair and receives sequence and visibility CP
updates. It does not create one entity per glyph. The baked panel remains intact
as the only visible background; there is no per-segment backdrop or panel cutout.
This namespace belongs to `!ptext`.

`resources_src` is reproducible output. Do not directly edit its MKS, VTEX, or VPCF files for normal customization; the next generator run will replace those edits.

## Runtime VPCF Topology

`menu_hud_root.vpcf` is the entry point for the ScreenLocked HUD opened by `!pmenu`. It draws the static shell itself and directly owns:

- Every `menu_page_N_status.vpcf`.
- Six `menu_page_N_item_M.vpcf` particles per page.
- The total-page particle.
- One row highlight.
- Three single-frame Previous, Next, and Close highlights.
- One continuous cursor.

The topology is intentionally flat. Source 2 reliably propagates the root CP16/17 and CP33/34 values to direct children; an intermediate page container does not reliably propagate them to grandchildren.

Control-point contract:

| Control point | Meaning |
| --- | --- |
| CP17.z | One-based current page |
| CP34.y | Hover: `0` none, `1..6` items, `7..9` Previous/Next/Close |
| CP33.z | Continuous cursor X |
| CP34.z | Continuous cursor Y |

For the complete input-to-hit-test-to-control-point-to-VPCF path, see
[Menu Interaction Internals](menu-interaction-internals.md).
For extending this protocol to a three-image or N-image card menu, see
[Reusable Virtual-Cursor Particle Menus](reusable-particle-menu-guide.md).

Page items and page-status resources each contain one real texture frame. Page visibility comes from comparing CP17.z and producing a 0/1 alpha mask, not from changing texture frames or restarting particles. Changing pages updates only the root control point and creates no additional network entity.

`dynamic_text_demo_root.vpcf` belongs to the independent `!pspeed` demo, not to the menu session. CP16.xyz select thousands/hundreds/tens, CP33.z selects ones, CP17.xy retain lifetime/alpha teardown semantics, and CP34.x carries the demo scale. Leading positions use the sentinel value `10`, which matches no `0..9` child and therefore renders transparent. Its standalone server session samples horizontal velocity every 100 ms and writes these control points only when the rounded integer changes.

`particle_ui_atlas_poc_root.vpcf` uses the same four CP data components, but each slot owns only one particle. Its `C_OP_SetFloat` copies the selected CP component into output field 9, `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`. The MKS compiles eleven single-frame sequences into one shared sheet; runtime changes update CPs every 750ms without creating another entity.

`particle_text_runtime_root.vpcf` renders only the intact baked panel. The plugin
maps Unicode scalars through `ParticleGlyphAtlas`, then uses one stable
`particle_text_runtime_segment_bank_M.vpcf` root per seven-character segment and
actually used bank. This root has no renderer; its seven direct
`segment_slot_N_bank_M.vpcf` glyph children read CP16.xyz, CP17.z, CP33.z, and
CP34.yz. CP33.xy carry the segment center, CP34.x carries scale, and CP17.xy
retain teardown semantics. CP17.x is the activation marker `1`, which the bank
root and glyph children map to their persistent lifetime. The bank root persists
until the panel closes; empty slot sequences simply render no glyph, avoiding
per-glyph entity churn and any visible text backdrop.

Overlay renderers must retain `m_bOnlyRenderInEffecsGameOverlay`, `m_flMinSize`, and `m_flMaxSize`. The generator validates these fields. Without the size fields, a valid networked particle can still render as an invisible zero-sized sprite while input and sounds continue to work.

The `menu_item_1..6` family is not part of the ScreenLocked root, but Fixed and FollowPosition modes still spawn it directly. It also shares images with page one, so the legacy MKS/VTEX/VPCF compatibility set remains active and must not be deleted.

## Template Strategy

Maintenance is divided into three levels:

1. Menu data and style: normally edit `config/authoring/menu_definition.json` and run `build_menu.ps1`; edit full `config/runtime/menu_config.json` only for advanced control.
2. Particle behavior variants: add a small `*.vpcf.fragment` and compose it in `New-MenuParticleDefinition`.
3. Renderer topology: edit `sprite.vpcf.tmpl` only when the underlying sprite renderer changes.

Particle Editor exports are commonly about 1,600 lines because they serialize many schema defaults. Valve's resource compiler and runtime supply omitted defaults, so this project's templates retain only the operators and fields that affect the menu. Normal generated VPCFs are about 149–172 lines; the root is slightly longer because it lists child particles. MKS templates are 3–4 lines, and the VTEX template is about 46 lines.

Do not paste a complete default-filled Particle Editor export back into the template. To add behavior:

1. Identify the smallest operator or field set that changes the behavior.
2. Add a minimal fragment or only the required renderer overrides.
3. Regenerate all resources.
4. Compile them with Valve's `resourcecompiler` and inspect the result with `resourceinfo`.

See [tools/templates/README.md](../tools/templates/README.md) for the template-by-template reference.

## Compilation and Deployment

Compile Source 2 resources only:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

For production, publish the compiled addon with CS2 Workshop Manager and mount it through [SwiftlyS2 AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager). If `build_and_deploy.ps1` is used to publish the plugin and compile the addon, skip every local override step:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
```

`build_source2_assets.ps1` synchronizes source files to:

```text
<CS2>\content\csgo_addons\swift_particle_menu_demo
```

Valve's compiled output is written under:

```text
<CS2>\game\csgo_addons\swift_particle_menu_demo
```

Workshop Manager packages the compiled addon for Workshop distribution. Add its item ID to AddonsManager `Main.Addons`; AddonsManager downloads/mounts the resource on the server and participates in the client addon-download flow. Plugin precache remains required so Source 2 treats referenced material handles as resident before network serialization.

Do not add the local-test line `Game csgo/overrides/swift_particle_menu_demo.vpk` to production `gameinfo.gi`. The no-switch `build_and_deploy.ps1` path and `tools/install_gameinfo_override.ps1` are only for an intentional local/direct override test. SwiftlyS2's own `Game csgo/addons/swiftlys2` loader entry is separate and must remain on the server.

See [Workshop Deployment](workshop-deployment.md) for the exact SearchPath distinction, Workshop Manager procedure, and AddonsManager configuration.

### Named Configuration Limitation

`-MenuConfigPath` passes a named configuration to resource generation/compilation, but `dotnet publish` publishes `config/runtime/menu_config.json` as the flat runtime file `menu_config.json`. Therefore:

- The recommended release workflow is to save the menu being shipped as `config/runtime/menu_config.json`, compile it, update the existing Workshop item, and deploy the same runtime configuration with the C# plugin.
- If resources are generated from `menu_config.inventory.json`, the same file must also be installed as `menu_config.json` in the plugin publish/server directory. Reload the plugin or restart the server afterward.
- One resource namespace represents one menu version at a time. Multiple independently addressable menus need separate resource namespaces and plugin routing; copying JSON alone is not sufficient.
