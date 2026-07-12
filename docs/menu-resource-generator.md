# Menu Resource Generator

## PNG vs SVG

For this CS2 particle menu, PNG is the right final asset format because Source 2's `vtex` pipeline consumes raster image frames for the sprite material. The VPCF layer only sees compiled texture frames, so SVG would still need to be rasterized before resource compilation.

For long-term maintenance, avoid treating hand-edited PNGs as the source of truth. Use a template/config generator:

- JSON stores menu data: title, eyebrow, hint, footer, tabs, item numbers, item titles, subtitles, and colors.
- PowerShell/System.Drawing draws the final 1024x1024 PNG layers.
- The script writes `.mks`, `.vtex`, and `.vpcf` files that match the current composite-particle renderer.
- The official Panorama `bluedots_large` PNG is reused as a background texture input, not edited by hand.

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
  "hint": "MOUSE AIM   W/S HIGHLIGHT   E SELECT   R CLOSE",
  "footer": "SWIFT MENU",
  "tabs": [
    { "label": "ALL", "active": true }
  ],
  "style": {
    "panelTopAlpha": 232,
    "panelBottomAlpha": 226,
    "panelTopColor": "#30302E",
    "panelBottomColor": "#252422",
    "panelShadowAlpha": 0,
    "panelLeftAccentWidth": 0,
    "backgroundTextureOpacity": 0.065,
    "backgroundTextureTileSize": 576,
    "backgroundTextureTint": "#A8B4B8"
  },
  "items": [
    {
      "number": "1",
      "title": "Inventory",
      "subtitle": "Browse player items",
      "accent": "#E4AE39"
    }
  ]
}
```

The current SwiftlyS2 plugin and VPCF paths are fixed to six menu rows. The generator validates this and fails fast if `items` does not contain exactly six entries. Supporting arbitrary item counts is the next runtime step: generate namespaced particle paths, make `ItemCount` dynamic, and precache resources from the same JSON.

`panelTopColor`, `panelBottomColor`, `panelTopAlpha`, and `panelBottomAlpha` control the shell color. `panelShadowAlpha` controls the baked outer shadow; the default is `0` because the Panorama reference reads cleaner without a dark halo in particle rendering. `panelLeftAccentWidth` controls the shell's left gold accent strip; the default is `0`. `rowBackgroundColor` and `rowBackgroundAlpha` define a flat idle-item fill; it deliberately avoids long translucent gradients because DXT5 turns them into visible vertical bands.

`backgroundTextureOpacity`, `backgroundTextureTileSize`, and `backgroundTextureTint` control the Panorama-like `bluedots_large` texture baked into `menu_shell.png`. The dot material is not layered at runtime like CSS; it is rasterized into the shell child's sprite texture before `.vtex` compilation.

## Runtime VPCF Topology

The generator writes `menu_hud_root.vpcf` as the HUD entry point. It renders the shell itself and owns eight ordered `m_Children` references: six independently authored item VPCFs, one reusable highlight, then one reusable cursor. Child collections use Source 2's native parent-control-point inheritance; the root does not rebroadcast CP16/17 or CP33/34 through a per-child operator.

CP34.y is the public selection parameter: `0` means no selection and `1..6` identifies the selected row. The single highlight uses `PF_MAP_TYPE_NOTCHED` for visibility and remaps the selected index to the row center derived from the shared 1024px texture grid. Its selection operator uses `PARTICLE_SET_SCALE_CURRENT_VALUE` so it multiplies, rather than overwrites, the CP17 lifecycle alpha; therefore CP17=0 always wins during teardown.

Item VPCFs do not read the selection parameter and their MKS sequences contain only duplicated idle frames. Each item layer owns its complete row card (background, border, key cell, accent, and text); `menu_shell.png` owns only the outer panel and chrome. `menu_highlight.png` is one centered, text-free overlay shared by all rows and is ordered after the six static item children.

The HUD cursor uses CP33.z for horizontal movement and CP34.z for vertical movement. Vertical input remains server-side as a logical row position and is converted once using the same canvas constants as the generator. No `ShowMenu`, `menuselect`, numeric bind, extra network particle entity, or child restart is required.

## Template Strategy

For more menus, copy `menu_config.json` to a named config such as `menu_config.inventory.json`, change the data, then run the generator with `-ConfigPath`.

Keep source control on:

- JSON configs
- generator script
- optional source SVG/icon assets

Treat generated PNG/MKS/VTEX/VPCF outputs as reproducible build outputs unless a resource compiler quirk requires keeping a checked-in template.
