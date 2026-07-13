# Menu Resource Generator

## PNG vs SVG

For this CS2 particle menu, PNG is the right final asset format because Source 2's `vtex` pipeline consumes raster image frames for the sprite material. The VPCF layer only sees compiled texture frames, so SVG would still need to be rasterized before resource compilation.

For long-term maintenance, avoid treating hand-edited PNGs as the source of truth. Use a template/config generator:

- JSON stores menu data: title, eyebrow, hint, footer, pages, item numbers, item titles, subtitles, and colors.
- PowerShell/System.Drawing draws the final 1024x1024 PNG layers.
- Templates under `tools/templates` define `.mks`, `.vtex`, and `.vpcf` structure; PowerShell supplies resource names, page/hover values, and the dynamic root-child list.
- The official Panorama `bluedots_large` PNG remains available as an optional background texture input. The default theme disables it because fine dots become noisy after particle texture compression and over detailed game scenes.

SVG is still useful as an intermediate design format for icons or complex vector decorations. If we add custom icons later, the best flow is `SVG source -> rasterized PNG layer -> VTEX`, with JSON still driving text and layout.

## Current Generator

Default config:

```text
F:\cs2dev\SkinTools\res\SwiftParticleMenuDemo\menu_config.json
```

Generate source assets and previews:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

The build scripts standardize on PowerShell 7/`pwsh`. If they are launched from Windows PowerShell 5.1, they re-exec themselves with `pwsh` before generating PNG assets. This keeps `System.Drawing` output consistent with the tracked resources and prevents tiny cross-runtime antialiasing differences from making generated images look dirty after deploy builds.

The generator intentionally keeps image rendering in PowerShell/System.Drawing. Template extraction applies only to Source 2 text resources, avoiding a second rasterizer with different font metrics or alpha-compositing behavior. Template output is compared after line-ending normalization so an LF/CRLF-only difference does not rewrite files or produce phantom Git modifications.

Use another config:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1 -ConfigPath .\menu_config.json
```

Build and deploy with another config:

```powershell
powershell -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -MenuConfigPath .\menu_config.json
```

## Config Fields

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
        { "number": "1", "title": "Inventory", "subtitle": "Browse player items", "accent": "#E4AE39" },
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

The current SwiftlyS2 plugin and VPCF paths use `itemsPerPage: 6`. The generator accepts 1–64 pages and fails fast if that value changes or a page does not contain exactly six entries. Total pages are derived from `pages.length`; there is deliberately no second `totalPages` field that could drift out of sync. PNG output is content-compared before writing, so unchanged shell and existing item frames keep their files and timestamps when a page is appended. Previous, Next, and Close are generated footer controls and do not consume item rows. A legacy top-level `items` array is still accepted as a single page.

`menu_config.json` is the source for generated artwork and item labels. Runtime positions, cursor behavior, world hit testing, and network update thresholds are configured separately through SwiftlyS2's generated plugin `config.jsonc`; see the runtime configuration section in the project README.

The modular `menu_shell` uses `panelTopColor`/`panelTopAlpha` as one continuous flat gunmetal surface, matching the legacy `menu_panel` look without introducing a large compression-sensitive gradient. `panelBottomColor`/`panelBottomAlpha` remain available to the legacy panel generator. `panelShadowAlpha` defaults to `0`, and `panelLeftAccentWidth` defaults to `5` for the full-height gold rail. `rowBackgroundColor` and `rowBackgroundAlpha` define the flat idle-item fill.

The root-composite shell and item layers intentionally use the same Segoe UI/Segoe UI Semibold typography as `menu_panel`. The old Panorama-style tabs are omitted because particle pages have a fixed six-row capacity. Item layers use a flat row fill, darker number cell, gold leading rail, and a single bottom separator instead of independently outlined cards. The reusable row highlight and three single-frame navigation highlights remain separate text-free particles.

`backgroundTextureOpacity`, `backgroundTextureTileSize`, and `backgroundTextureTint` control the optional Panorama-like `bluedots_large` texture baked into `menu_shell.png`. Keep opacity at `0` for the clean default theme; raise it only for deliberate variants. The texture is not layered at runtime like CSS; it is rasterized into the shell child's sprite texture before `.vtex` compilation.

## Runtime VPCF Topology

The generator writes `menu_hud_root.vpcf` as the HUD entry point. It renders the static shell itself and directly owns every `menu_page_N_status.vpcf` and `menu_page_N_item_M.vpcf`, followed by the total-page particle, one row highlight, three navigation-highlight particles, and the cursor. The topology is intentionally flat: Source 2 reliably inherits the root's CP16/17 and CP33/34 values to direct children, while an intermediate page container does not reliably forward them to grandchildren.

CP17.z is the one-based page parameter. Every runtime page item and page status MKS contains exactly one frame. Page-specific VPCFs compare CP17.z with their fixed page number and multiply particle alpha by either zero or one; there is no page-to-texture-frame remap. `menu_shell` and `menu_page_total` are page-independent. Self illumination is constant, leaving CP17.x/y responsible for lifetime and lifecycle alpha.

Generated overlay renderers must retain `m_bOnlyRenderInEffecsGameOverlay`, `m_flMinSize`, and `m_flMaxSize`. The generator validates all three fields after each transformation; losing the size blocks makes a valid, networked particle emit a zero-sized invisible sprite even though menu input and sounds continue to work.

The pre-pagination `menu_item_1..6` family is not part of the ScreenLocked root tree, but it is not purely historical: custom Fixed and FollowPosition modes still spawn those VPCFs directly. Their `menu_item_N_idle.png` images are also shared by page 1's `menu_page_1_item_N.mks` files. The generator therefore keeps the legacy VPCF/VTEX/MKS compatibility set valid, including the duplicate terminal MKS frame required by the Source 2 sequence compiler. Page 2 and later use separate `menu_item_N_page_P_idle.png` images and page-specific resource names.

CP34.y is the public hover parameter: `0` means no hover, `1..6` identifies an item row, and `7..9` identifies Previous, Next, and Close. The row highlight remaps `1..6` to the shared 1024px row grid. Three independent single-frame navigation particles each compare CP34.y with one footer target. All visibility masks use `PARTICLE_SET_SCALE_CURRENT_VALUE`, so lifecycle alpha still wins during teardown.

Each page-specific item layer owns one complete row card (background, number cell, accent, and text). The shell owns only page-independent chrome and empty footer-button surfaces. `menu_page_N_status` owns `PAGE N`, navigation labels, and that page's disabled states; `menu_page_total` separately owns `/ n`. Adding a page creates six new item resource sets and one new page-status resource, changes the small total layer, updates only the former last page's Next state, and appends the seven new direct children to the generated root. It does not change previous page item MKS/VTEX/VPCFs. Switching pages updates only the root control point; no child restart or extra network entity is required.

The HUD cursor uses CP33.z for horizontal movement and CP34.z for vertical movement. Vertical input remains server-side as a logical row position and is converted once using the same canvas constants as the generator. No `ShowMenu`, `menuselect`, numeric bind, extra network particle entity, or child restart is required.

## Template Strategy

The reusable surface has three levels:

1. **Menu data and styling**: edit a JSON config. This is the normal path for changing labels, adding a page, or replacing an item.
2. **Particle behavior variants**: add a small `*.vpcf.fragment` and the minimal renderer overrides in `New-MenuParticleDefinition`.
3. **Source 2 renderer topology**: edit the single `sprite.vpcf.tmpl` skeleton only when the underlying particle renderer itself changes.

Particle Editor exports roughly 1,600 lines because it writes every nested schema default. Those defaults are optional source fields: Valve's resource compiler and particle runtime provide them from the reflected class schema. The shared sprite template therefore keeps only the operators and values this menu actually uses. Normal generated VPCFs are about 149–169 lines, while the root is slightly longer because it lists its children. Item, page-status, shell, highlight, and cursor particles compose that minimal skeleton with small visibility fragments and renderer overrides. The MKS templates remain 3–4 lines and the VTEX template remains about 46 lines.

### Add or change an item

Change one entry under `pages[n].items`. Each page currently has exactly six slots because the runtime hit testing and CP34 hover mapping use indices `1..6`:

```json
{
  "number": "3",
  "title": "New action",
  "subtitle": "Explain what this action does",
  "accent": "#E4AE39"
}
```

A seventh item belongs on another page; changing `itemsPerPage` is a topology change that also requires coordinated plugin layout and hit-testing changes.

### Add a page

Append another object to `pages` with six items, then regenerate. `pages.length` becomes the total automatically. The generator creates the six item resource sets, page-status resources and root child references for the new page; no VPCF template editing is needed.

### Create another menu variant

Copy `menu_config.json` to a named config such as `menu_config.inventory.json`, change its data, then pass it to both generation and deployment:

```powershell
pwsh -NoProfile -File .\tools\generate_menu_assets.ps1 -ConfigPath .\menu_config.inventory.json
pwsh -NoProfile -File .\build_and_deploy.ps1 -MenuConfigPath .\menu_config.inventory.json
```

This replaces the content of the current `swift_particle_menu` resource namespace. Multiple independently addressable menus in the same addon require distinct resource namespaces plus corresponding plugin particle names; cloning only the JSON config is not enough.

### Add a particle behavior variant

Keep the minimal VPCF skeleton shared. Add a focused operator fragment under `tools/templates/particles`, expand it in `New-MenuParticleDefinition`, and pass only fields that differ through `RendererOverrides`. The highlight and cursor branches are the reference examples. Do not copy Particle Editor's default-filled serialization into generated files.

Keep source control on:

- JSON configs
- generator script
- `tools/templates` VPCF, VTEX, MKS, and fragment templates
- optional source SVG/icon assets

Treat generated PNG/MKS/VTEX/VPCF outputs as reproducible build outputs unless a resource compiler quirk requires keeping a checked-in template. Legacy `menu_panel_x`, `menu_panel`, and `menu_header` artwork/material sources remain as visual references, but their unused standalone VPCFs were removed from the active particle directory.
