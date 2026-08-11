# Command Reference

[Chinese](command-reference_CN.md)

Players must be alive before opening particle UI. Interactive surfaces use mouse/view movement, `E` or `Mouse1` to activate, and `R` or `Esc` to close.

## Player features

| Command | Purpose |
| --- | --- |
| `!pmenu` | Open the primary ScreenLocked particle menu |
| `!ptext` / `ptext` | Open the configurable information panel |
| `!box` / `.box` / `box` | Open the private four-tile entertainment sound menu |
| `!pspeed` / `pspeed` | Toggle the standalone horizontal-speed HUD |
| `!patlas` / `patlas` | Toggle the sequence-atlas proof of concept |

The menu chat hook also accepts `.pmenu`, `pmenu`, `!swift_particle_menu`, and `.swift_particle_menu`, but documentation and server hints should use `!pmenu` consistently.

## Menu and diagnostic commands

| Command | Purpose |
| --- | --- |
| `pmenu` / `swift_particle_menu` / `swift_particle_menu_hud` | Raw-command entry points for the primary custom HUD menu |
| `swift_particle_menu_fixed` | Open the legacy fixed world panel |
| `swift_particle_menu_follow` | Follow player position while preserving the opening view angle |
| `swift_particle_menu_builtin` / `swift_particle_menu_builtin_hud` | Test the ScreenLocked input chain with built-in particles |
| `swift_particle_menu_builtin_fixed` / `swift_particle_menu_builtin_follow` | Test built-in particles in the other follow modes |
| `swift_particle_menu_prev` / `swift_particle_menu_next` | Move the current debug selection |
| `swift_particle_menu_confirm` | Activate the current debug target |
| `swift_particle_menu_close` | Close the active menu |
| `swift_particle_menu_test` / `swift_particle_menu_overlay_test` | Test particle and overlay placement |

## Text and layout commands

| Command | Purpose |
| --- | --- |
| `ptext_set <rowId> <text>` | Override one configured information-panel row |
| `ptext_auto [rowId]` | Resume one or all configured data providers |
| `ptext_layout [x y scale\|reload]` | Inspect, live-tune, or reload Particle Text placement |
| `pspeed_layout [x y scale\|reload]` | Inspect, live-tune, or reload the speed HUD |
| `patlas_layout [x y scale\|reload]` | Inspect, live-tune, or reload the atlas PoC |

For runtime behavior and configuration, see [Menu Interaction Internals](menu-interaction-internals.md), [Particle Text Runtime](particle-text-runtime.md), and [Particle Experiments](particle-experiments.md).
