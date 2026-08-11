# Swift Particle Menu Studio

Menu Studio is the unified visual authoring surface for the project's two validated Particle UI types:

- interactive menus with hover, selection, pagination, and close behavior;
- non-interactive information panels with live short text.

Developers edit content, stable action IDs, dynamic data type, samples, and a theme preset. The tool owns layout, paging, glyph collection, PNG layers, Source 2 resource sources, manifests, validation, and C# handler stubs.

![Menu Studio interactive-menu workspace with the generated-layer preview in the center](images/menu-studio-web-preview.png)

The workspace keeps the current task visible in one screen: project and generation actions are in the header, design controls are on the left, the generated-layer Live Preview is in the center, and menu structure plus selected-item settings are on the right. The footer reports preview synchronization and the Source 2 generation/deployment boundary.

## Start

Run or double-click from the project root:

```text
menu-studio.cmd
```

The local service listens only on `127.0.0.1:41737`. The checked-in `dist`
bundle runs directly. When the Vue sources are newer than that bundle, the
launcher rebuilds the client before restarting the local service. For Studio
frontend development, run:

```powershell
cd tools\menu_designer
corepack pnpm install
corepack pnpm dev
```

The client uses Vue 3, TypeScript, Pinia, Vite, and Element Plus. It continues
to use the existing Node API, shared designer core, and PowerShell asset
pipeline rather than duplicating paging or export rules in the browser.

**Requirements**: [Node.js](https://nodejs.org) ≥ 20.19 and [PowerShell 7+](https://github.com/PowerShell/PowerShell)
(`pwsh`). Standard Windows PowerShell 5.1 (`powershell.exe`) cannot run the
asset generators. Verify with `pwsh --version`.

## Interactive menu

Edit the fixed labels and action tree, reorder siblings, and use **Add submenu item** on any action to create nested menus. A node with children is navigation-only; only leaf actions generate and invoke C# callbacks. Test hover, click, paging, submenu entry, and Previous-to-parent behavior in the central preview. The interactive Live Preview composes the actual generated shell, item, highlight, pagination, navigation, and cursor PNG layers; it does not draw a CSS approximation. Selecting **Generate project** writes `config/authoring/menu_definition.json`, invokes the existing authoring pipeline, and produces:

```text
build/menu-authoring/MenuActions.generated.cs.txt
```

Six-item paging, transparent padding, submenu targets, and parent return paths remain automatic. Preview asset page ordering follows the same depth-first expansion as the generated `config/runtime/menu_config.json`.
Before generation, Studio applies that same expansion and blocks projects exceeding the particle layout's 64-page limit.

## Information panel

Add, remove, and reorder developer-defined rows. Each row owns a label baked
into the transparent static-text layer,
stable ID, source, sample/fallback, data type, maximum length, alignment, glyph
subset, label font size/alignment, and update interval. The default
speed/name/level/SteamID rows are only
examples. Panel height changes with row count, and a row requesting 8–21 glyphs
is automatically split into two or three internal seven-glyph segments.

The default **Full common Chinese/English pack** contains 3500 common Chinese
characters, uppercase/lowercase English, digits, Chinese/English punctuation,
and common symbols. Samples and data presets contribute their Unicode glyphs
automatically. Use **Supplemental characters outside the pack** only for rare
characters or project-specific symbols. Generating writes `config/authoring/particle_text_ui.json` and:

```text
build/menu-authoring/ParticleTextBinding.generated.cs.txt
```

The generated TODO covers only rows whose source is `custom`. Built-in speed,
player-name, SteamID64, and literal providers are already wired. The central
preview loads the generated transparent static-text layer rather than a CSS approximation.
Studio calls `Sample` **Preview content** and calls `ExtraGlyphs`
**Supplemental characters outside the pack**. Unlisted runtime characters
render as `?`.

## Outputs

**Save design** updates `config/authoring/menu_studio_project.json`. **Generate project** validates and exports both authoring formats, runs `tools/build_menu.ps1 -NoOpen`, and exposes links to:

- the exact generated-layer menu preview;
- the interactive action stub;
- the dynamic text binding stub.

Edits to either UI type trigger a debounced run of that same generator. While
new layers are building, the canvas explicitly reports that it is showing the
previous generated set. When the build completes, cache-busted PNG URLs replace it
automatically. The central and standalone previews therefore share both source
assets and the same 1024×1024 hit-test model.

### Studio Live Preview and the standalone preview

Menu Studio's central Live Preview is the primary authoring experience: it refreshes as the project changes and keeps editing, validation, and generation together. The separate `tools/preview_menu.ps1` workflow remains supported for cases where a developer wants a self-contained local HTML preview, custom screenshot backgrounds, or a preview that can stay open without the Studio service. It writes `build/menu-preview/index.html`; see [Standalone Offline Menu Preview](menu-preview.md).

The standalone page is implemented under `tools/menu_preview`. It is not dead code: Menu Studio also loads its shared `preview_model.js`, and the Studio test suite runs the matching hit-test tests. Keeping that model shared prevents the two browser surfaces from drifting on item, footer, pagination, and cursor targeting.

**Generate project** writes Source 2 source assets: PNG, MKS, VTEX, and VPCF.
Game-loadable `*_c` files remain a separate deployment step performed by
`tools/build_source2_assets.ps1` through ResourceCompiler. The Studio footer shows
this boundary explicitly.

Four safe presets—Carbon Gold, Midnight Blue, Signal Red, and Emerald—control the
actual generated resource colors, which are then loaded by Live Preview.

## Current boundary

v1 manages the current single `!pmenu` namespace and single `!ptext` namespace. Concurrently deployed, independently named menu families still require multiple generated resource namespaces and runtime routing; that is the logical next phase for a multi-screen project model.

An information panel currently supports up to eight developer rows and 21 Unicode
glyphs per row. It does not provide paragraph flow, automatic wrapping, or an
unbounded runtime font. Studio packs a glyph bank at 64 sequences; the
3630-glyph full preset therefore emits 57 banks. Runtime creates only the used
segment/bank roots; each renderer-less root owns seven direct glyph children, so
normal updates change control points rather than creating a server entity for every
glyph. Fixed title, labels, and footer use one transparent static-text sprite,
so they do not fan out over glyph banks; there is no opaque panel background or
per-segment backdrop.
