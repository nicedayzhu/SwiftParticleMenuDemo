# SwiftParticleMenuDemo

[简体中文](README_CN.md)

SwiftParticleMenuDemo is a data-driven CS2 particle UI framework for [SwiftlyS2](https://github.com/swiftly-solution/swiftlys2). It builds HUD-like menus from Source 2 particles and image materials without loading custom Panorama XML.

The primary player entry point is:

```text
!pmenu
```

Move the mouse to aim, press `E` or `Mouse1` to activate, and press `R` or `Esc` to close. Menu particles are transmitted only to the player who opened them.

## In-game preview

| Item hover | Footer action hover |
| :---: | :---: |
| ![Particle menu with Inventory highlighted](docs/images/menu-page-1.png) | ![Particle menu with Close highlighted](docs/images/menu-page-2.png) |

## Highlights

- Visual Menu Studio for editing menu trees, information rows, themes, and stable action IDs.
- Real generated PNG layers in Live Preview—no CSS approximation of the menu artwork.
- Automatic six-item pagination, nested submenus, parent return paths, disabled padding, and C# handler stubs.
- Owner-only ScreenLocked HUD with continuous cursor, hover state, footer actions, and optional W/S navigation.
- Reproducible PNG, MKS, VTEX, and VPCF generation plus Workshop-oriented deployment tooling.
- A reusable Particle Text runtime for short dynamic Chinese/English information panels.

## Quick start

Requirements: Node.js 20.19+, PowerShell 7+ (`pwsh`), .NET 10, SwiftlyS2, and CS2 Workshop Tools for resource compilation.

```powershell
.\menu-studio.cmd
```

1. Edit the interactive menu or information panel in the browser.
2. Verify the generated-layer Live Preview.
3. Select **Generate Project**.
4. Implement the generated action/data stubs.
5. Follow [Workshop Deployment](docs/workshop-deployment.md) to compile and publish resources.

For file-based authoring, edit `config/authoring/menu_definition.json` and run `tools/build_menu.ps1`. See the [Menu Customization Guide](docs/menu-customization-guide.md).

## Included particle UI

| Entry | Purpose |
| --- | --- |
| `!pmenu` | Primary interactive particle menu |
| `!ptext` | Configurable dynamic information panel |
| `!pspeed` | Standalone live speed HUD experiment |
| `!patlas` | Runtime sequence-atlas proof of concept |
| `!box` | Optional four-tile entertainment sound demo |

See the [Command Reference](docs/command-reference.md) for aliases, layout commands, and diagnostic entries.

## Repository map

| Path | Responsibility |
| --- | --- |
| `config/authoring` | Menu Studio project and developer-edited definitions |
| `config/runtime` | Generated or editable data published with the plugin |
| `config/schemas` | JSON Schema files for authoring formats |
| `assets` | Original artwork used by generators |
| `src` | SwiftlyS2 plugin implementation |
| `resources_src` | Generated Source 2 source resources |
| `tools` | Menu Studio, generators, templates, verification, and deployment tools |
| `docs` | Task-focused guides and documentation images |

Runtime source files are organized under `config/runtime` but are published flat in the plugin directory for compatibility. See [Repository Layout and Configuration Lifecycle](docs/project-layout.md).

## Documentation

| Topic | Guide |
| --- | --- |
| Visual authoring | [Menu Studio](docs/menu-studio.md) |
| Menu content, callbacks, and cursor tuning | [Menu Customization Guide](docs/menu-customization-guide.md) |
| Commands and aliases | [Command Reference](docs/command-reference.md) |
| Repository and configuration lifecycle | [Project Layout](docs/project-layout.md) |
| View input, hover CPs, and activation | [Menu Interaction Internals](docs/menu-interaction-internals.md) |
| Reusable virtual-cursor architecture | [Reusable Particle Menu Guide](docs/reusable-particle-menu-guide.md) |
| Dynamic Unicode information panels | [Particle Text Runtime](docs/particle-text-runtime.md) |
| PNG/MKS/VTEX/VPCF generation | [Menu Resource Generator](docs/menu-resource-generator.md) |
| Browser-only generated-layer review | [Standalone Offline Preview](docs/menu-preview.md) |
| Workshop and AddonsManager release | [Workshop Deployment](docs/workshop-deployment.md) |
| `!pspeed` and `!patlas` validation | [Particle Experiments](docs/particle-experiments.md) |
| Optional Box Sound demo | [Box Sound guide (Chinese)](docs/box-sound-feature_CN.md) |

## Verify and build

Run the repository smoke verification without deploying:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\verify_menu.ps1
```

Build only the SwiftlyS2 plugin:

```powershell
dotnet build .\SwiftParticleMenuDemo.csproj
```

Production resource delivery should use CS2 Workshop Tools with SwiftlyS2 AddonsManager. Local override VPKs are intended only for deliberate local testing; follow the [deployment guide](docs/workshop-deployment.md) before publishing.

## Current scope

- This is particle UI, not a Panorama DOM or client-side layout engine.
- The generated interactive topology uses six slots per page and supports up to 64 pages; authoring tools hide those constraints.
- Particle Text supports up to eight rows and 21 Unicode glyphs per row from a build-time character set.
- The current resource namespace represents one primary custom menu; simultaneous independent menus require separate namespaces and routing.

## License

Project-authored code and documentation are available under the [MIT License](LICENSE). Third-party material and notices are documented in [Third-Party Licenses and Notices](THIRD_PARTY_LICENSES.md).

The bundled character lists sourced from `wy-luke/All-Chinese-Character-Set` are not covered by this project's MIT License because the upstream repository does not currently declare a license. Review the third-party notice before redistribution.

## Support

If this project is useful to you, you can support continued development on Ko-fi:

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/K6C623WHCQ)
