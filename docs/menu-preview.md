# Standalone Offline Menu Preview

[Chinese](menu-preview_CN.md)

The primary visual-authoring experience is [Menu Studio](menu-studio.md), whose central Live Preview refreshes while a project is edited. This standalone companion renders the current particle menu in a normal desktop browser without requiring CS2, a game client connection, a dedicated server, or a running Studio service.

Use it when you need a self-contained local HTML preview, want to test the menu over a custom game screenshot, or prefer to keep a generated preview open independently from the authoring session.

It composes the same generated PNG layers used by the Source 2 resources, including the shell, page status, total page count, six item rows, row highlight, navigation highlights, and cursor. This makes it useful for reviewing text, contrast, pagination, and interaction before deploying a VPK.

## Start the Preview

For the normal title-and-options workflow, run the authoring tool. It generates `config/runtime/menu_config.json`, resources, and the preview in one step:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1
```

To preview an already-generated or manually maintained full configuration, run:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1
```

The script performs three steps:

1. Validates the low-level menu configuration and requires exactly six slots per page.
2. Runs `generate_menu_assets.ps1` so the PNG layers match the selected config.
3. Writes and opens `build/menu-preview/index.html` in the default browser.

The output is a standalone local page. No web server, Node package installation, or network connection is required.

## Preview Another Configuration

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1 -ConfigPath .\menu_config.inventory.json
```

This regenerates the shared `swift_particle_menu` source assets from the named configuration before opening the preview. It has the same namespace behavior as the normal generator: previewing a named config replaces the current generated asset set.

If the correct PNG resources already exist, skip generation:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1 -SkipAssetGeneration
```

Generate the HTML without opening a browser, which is useful for checks or automation:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1 -NoOpen
```

## Interactions

- Move the mouse over the menu to drive the generated cursor and hover target.
- Click, press `E`, or press Enter to activate the target.
- Previous and Next change pages in place.
- Selecting an item briefly reports the selection and then closes the menu, matching the current plugin demo behavior.
- Press `R` or Esc to close; use Reopen menu to start again.
- Change the simulated map brightness or load a local screenshot to check contrast against a real scene.
- Change the preview scale and toggle the generated cursor.

The hit test uses the same logical values as the plugin: six physical item slots, disabled-slot filtering, one footer row, `CursorXLimit = 0.66`, and the current Previous/Next/Close horizontal ranges. Automatic final-page padding is invisible and has no hover or activation target.

## What Is Exact and What Is Simulated

The preview uses the actual generated PNG layers, filenames, page count, item content, and highlight/cursor artwork. It is therefore a close representation of the menu's source appearance.

The following remain browser simulations:

- The background scene is not the CS2 renderer. A supplied screenshot is the best contrast reference.
- Source 2 texture compilation/compression, particle blend ordering, and overlay scaling can still introduce small differences.
- Browser pointer movement is direct. It does not reproduce CS2 mouse sensitivity, FOV, view-angle conversion, network thresholds, or latency.
- Particle open/hover/select effects and local game sounds are not rendered.

The final resource and input-chain check should still be performed in game, but most visual iteration can happen offline.

## Files

| File | Purpose |
| --- | --- |
| `tools/preview_menu.ps1` | Validates/generates assets, writes the preview page, and opens it |
| `tools/menu_preview/index.template.html` | Preview application markup |
| `tools/menu_preview/preview.css` | Desktop/responsive layout and simulated scenes |
| `tools/menu_preview/preview_model.js` | Shared asset naming and plugin-equivalent hit-test rules; also loaded by Menu Studio |
| `tools/menu_preview/preview.js` | Layer composition, hit testing, pagination, and controls |
| `tools/menu_preview/preview_model.test.js` | Dependency-free Node tests for item/footer targeting |
| `build/menu-preview/index.html` | Generated local page; not a source file |

`tools/menu_preview` remains an active shared component rather than an abandoned predecessor to Menu Studio. The standalone page owns its HTML/CSS/controller, while `preview_model.js` and its tests are shared with Studio so both previews use the same 1024×1024 targeting model.

## Troubleshooting

### The Preview Reports Missing Layers

Run the script without `-SkipAssetGeneration`. If a named low-level config is used, verify that every page has exactly six slots. With `config/authoring/menu_definition.json`, run `build_menu.ps1` and let it create the slots automatically.

### The Page Opens but Shows an Old Menu

Close the old browser tab and rerun `preview_menu.ps1` without `-SkipAssetGeneration`. The script rewrites `build/menu-preview/index.html` and regenerates the source PNG layers.

### A Custom Screenshot Does Not Persist

Uploaded screenshots stay only in the current browser page and are never copied into the repository. Reloading the page intentionally returns to the built-in map-like background.
