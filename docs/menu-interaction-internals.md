# Menu Mouse Input, Hover, and Activation Internals

This document describes the in-game CS2 interaction path between the SwiftlyS2
server plugin and Source 2 particles. It does not describe the browser events
used by Menu Studio or the offline preview.

For current code-reuse boundaries and a step-by-step three-image extension,
continue with [Reusable Virtual-Cursor Particle Menus](reusable-particle-menu-guide.md).

## Core model

The game runtime does not use Panorama DOM events or read the Windows pointer
position. The default `!pmenu` treats per-tick player view-angle changes as
relative mouse input and integrates them into a server-side virtual cursor.
The plugin performs hit testing and writes the cursor, hover target, and page to
CP33, CP34, and CP17 of one private root particle. VPCF children read those
control points to move the cursor and change highlight visibility.

```text
mouse movement
  -> CS2 changes player yaw/pitch
  -> OnTick / TickSession
  -> UpdateHudCursor integrates the virtual cursor
  -> ComputeHudCursorHover resolves a logical target
  -> SetHoverIndex / ApplyCompositeHudState
  -> root CP33 / CP34
  -> cursor and highlight child particles change

Mouse1 / E
  -> key event or PressedButtons edge
  -> ActivateHoverTarget
  -> page / close / SelectItem
  -> NavigateToPage or HandleMenuAction
```

This is a view-driven particle UI. It feels like a mouse menu, but it does not
capture a hardware cursor.
Hit testing is entirely server-side; `menu_cursor.vpcf` only renders the result.

## ScreenLocked virtual cursor

`TickSession` in `src/SwiftParticleMenuDemoPlugin.cs` calls `UpdateHudCursor`
on each server tick. The session stores the previous view angles:

```text
yawDelta   = Normalize(currentYaw   - previousYaw)
pitchDelta = Normalize(currentPitch - previousPitch)

cursorX   = clamp(cursorX - yawDelta * CursorSensitivityX)
cursorRow = clamp(cursorRow + pitchDelta * CursorRowsPerPitchDegree)
```

The deltas are normalized to `-180..180` and then clamped to `-12..12` degrees
per tick to reduce jumps from teleports, reconnects, or external view setters.
This clamps rather than discards abnormal input and cannot guarantee that the
cursor never reaches a boundary. X is continuous. Y is logical row space: rows
`0..5` are items and row `6` is the footer. Controller input, scripts, or other
plugins that change view angles also move the virtual cursor.

The `ParticleMenu` runtime configuration is normalized by
`src/ParticleMenuPluginConfig.cs`:

| Setting | Default | Purpose |
| --- | ---: | --- |
| `Hud.CursorSensitivityX` | `0.042` | yaw-to-horizontal-cursor multiplier |
| `Hud.CursorRowsPerPitchDegree` | `0.20` | pitch-to-logical-row multiplier |
| `Hud.CursorXLimit` | `0.66` | horizontal travel range, not sensitivity |
| `Network.CursorXStep` | `0.004` | minimum X change before network sync |
| `Network.CursorRowStep` | `0.02` | minimum row change before network sync |
| `Network.CursorSyncIntervalMs` | `15` | minimum continuous-cursor sync interval |

Mouse DPI and CS2 sensitivity still affect how much view-angle change a physical
movement produces. These settings only map the resulting angle delta into menu
coordinates.

### Main-menu hit test

`ComputeHudCursorHover` rounds continuous Y to the nearest row:

```text
row = floor(cursorRow + 0.5)
```

- Rows `0..5` map to the six items. Disabled and generated padding items have no
  target.
- Row `6` maps X to footer actions:
  - `x <= -0.28`: Previous, when a previous page exists.
  - `-0.24 <= x <= 0.24`: Next, when a next page exists.
  - `x >= 0.28`: Close.
  - The two gaps have no target.
- Out-of-range coordinates return `-1`.

Internal hover IDs are items `0..5`, Previous `6`, Next `7`, and Close `8`.
The value is incremented before replication, so CP34.y uses `0` for no target
and `1..9` for an active target.

## How hover changes the particle rendering

The custom ScreenLocked menu creates one `info_particle_system` root,
`menu_hud_root.vpcf`, per player. Its direct children are the shell, every page
item and status layer, the row highlight, three footer highlights, and the
continuous cursor. The root is transmitted only to its owner.

| Control point | Runtime meaning |
| --- | --- |
| CP16.xyz | sprite tint |
| CP17.x/y | particle lifetime and alpha |
| CP17.z | one-based current page |
| CP33.x/y | HUD panel position |
| CP33.z | continuous cursor X |
| CP34.x | HUD panel scale |
| CP34.y | hover: `0` none, `1..6` items, `7..9` Previous/Next/Close |
| CP34.z | continuous cursor Y in renderer coordinates |

- `menu_cursor.vpcf` reads CP33.z and CP34.z as sprite offsets.
- `menu_highlight.vpcf` maps CP34.y values `1..6` to a row position and hides
  itself for other values.
- `menu_navigation_highlight_1..3.vpcf` are visible only for exact CP34.y values
  `7`, `8`, and `9`.
- Page item/status children compare CP17.z with their page and change alpha.
  Page changes do not switch frames or respawn entities.
- Entering a new hover target also plays the local rollover sound.

`ApplyCompositeHudState` rate-limits continuous movement with the configured
steps and interval. Hover and page changes synchronize immediately. It writes
the values through `ApplyHudLayout`, followed by
`ServerControlPointAssignmentsUpdated()` and `ServerControlPointsUpdated()`.

HUD roots are spawned inactive. The plugin assigns all CP slots and initial
values before sending `Start` and calling `ActiveUpdated()`. This prevents early
children from observing default CP33/CP34 values during `DispatchSpawn`.
Subsequent hover changes mutate the existing root instead of respawning it.

`OnPrecacheResource` explicitly registers the main roots, page resources, Box
root and children, plus validated Box sounds before entities are created.
Runtime periodically refreshes owner-only transmit state. Close, death, or an
invalid player stops and defers particle removal; plugin unload closes every
session and synchronously flushes pending handles.

> `resources_src` is generated output. Change behavior in
> `tools/templates/particles/`, `tools/generate_menu_resources.ps1`, or the
> corresponding generator rather than maintaining generated VPCF files by hand.

## Activation and duplicate-input protection

The main menu consumes input from two paths:

1. `OnClientKeyStateChanged` receives SwiftlyS2 `E`, `Mouse1`, `R`, and `Esc`
   events.
2. `TickSession` reads `player.PressedButtons` and computes the new edge as
   `pressed = current & ~last`.

The two paths cover key-event differences across SwiftlyS2 builds. Because one
physical press can reach both, `ActivateHoverTarget` applies a 180ms
`NextActivationAtMs` gate. Without it, entering a submenu could activate the
item under the same cursor position on the child page.

Dispatch behavior:

- Previous/Next calls `ChangePage`.
- Close calls `CloseSession`.
- An item with `targetPage` calls `NavigateToPage`.
- A leaf item calls `HandleMenuAction` through `SelectItem`, then closes.
- No-hover, disabled, and out-of-range targets do nothing.

Optional W/S navigation uses the same raw button-edge model and ultimately
feeds the same hover and activation state machine.

## Non-HUD aim-ray path

When `session.UseHudOverlay == false`, `ComputeHoverIndex` casts the current
view direction against the menu plane:

```text
denom = dot(rayDirection, panelNormal)
t     = dot(panelCenter - eye, panelNormal) / denom
hit   = eye + rayDirection * t
```

Nearly parallel, behind-player, and over-distance intersections are rejected.
The hit is projected onto the panel Right/Up axes and compared with each item's
half-width and half-height. Fixed, FollowPosition, and compatibility paths use
this model. It targets item rows only; the ScreenLocked footer coordinate
actions are not part of this path.

## Box Sound reuse and differences

`src/BoxSoundFeature.cs` reuses the same view-delta and CP protocol:

- `UpdateBoxSoundCursor` integrates yaw/pitch deltas after clamping each one to
  `±12°` per tick.
- Continuous X is CP33.z; Y and hover are CP34.z and CP34.y.
- Images, highlights, and `menu_cursor.vpcf` are direct children of one private
  `box_sound_hud_root.vpcf`.
- Hover changes update the CPs and play the rollover sound.

Box does not use the main menu's `CursorXStep`, `CursorRowStep`, or
`CursorSyncIntervalMs` throttling. It updates only values that actually changed.
Assignments are fixed during creation, so later updates call only
`ServerControlPointsUpdated()`.

Its hit test is intentionally simple: `x < 0` selects the left column, otherwise
the right; `y >= 0` selects the top row, otherwise the bottom. It therefore
selects quadrants rather than testing exact image rectangles. Visual gaps still
belong to a tile. CP34.y is always `HoverIndex + 1`, or `1..4`; there is no
no-hover state.

The Box menu also handles both key events and `PressedButtons` edges. The event
path marks the corresponding bit in `LastButtons`, preventing a later tick from
replaying the event-first order. Selection is disabled for the first 250ms
after opening to prevent input pass-through. Box does not use the main menu's
180ms activation gate, so a runtime that delivers the raw tick edge before the
key callback could theoretically play twice; test both event orders after a
SwiftlyS2 upgrade. Selecting a tile plays its sound and leaves the menu open;
`R` or `Esc` closes it. The Box handler has modal priority in the shared key
callback while its menu is open.

## Browser previews are an emulation

Menu Studio and `tools/menu_preview` can read real browser pointer coordinates.
They map those coordinates into the same six item rows, footer, and X ranges.
They do not emulate CS2 view sampling, server tick timing, network throttling,
key-event ordering, or Source 2 particle-operator behavior.

A correct browser hover is therefore a necessary layout check, but final feel,
replication, and VPCF highlighting still require an in-game test. The `!ptext`
information panel is display-only and does not use this interaction state
machine.

## Code and resource map

| Location | Responsibility |
| --- | --- |
| `src/SwiftParticleMenuDemoPlugin.cs` | main sessions, tick, cursor, ray hit test, activation, CP sync |
| `src/BoxSoundFeature.cs` | four-tile cursor, quadrant hit test, selection, audio |
| `src/ParticleMenuPluginConfig.cs` | cursor and network settings |
| `src/MenuActions.cs` | leaf action registration and dispatch |
| `resources_src/particles/swift_particle_menu/menu_hud_root.vpcf` | main root and direct-child topology |
| `resources_src/particles/swift_particle_menu/menu_cursor.vpcf` | CP33.z/CP34.z to cursor position |
| `resources_src/particles/swift_particle_menu/menu_highlight.vpcf` | CP34.y to item highlight |
| `tools/templates/particles/*visibility.vpcf.fragment` | generated hover/page visibility operators |
| `tools/menu_preview/preview_model.js` | browser logical hit-test model |

## Regression checklist

- Slow and fast movement preserve cursor direction without `±180°` jumps.
- All items, disabled padding, Previous, Next, and Close have correct bounds.
- `E` and Mouse1 activate once; submenu entry does not pass through.
- Exercise callback-to-tick and tick-to-callback order for the main menu; its
  180ms gate must deduplicate both.
- CP34.y, highlight visibility, and rollover audio change together.
- Page changes update CP17.z without respawning the root.
- Two players only receive their own root and state.
- Fixed/FollowPosition ray distance, local bounds, and disabled items work.
- Box quadrants, 250ms guard, repeated playback, and R/Esc close work; test both
  callback-to-tick and tick-to-callback order for one activation per press.
- Death, disconnect, close, and plugin unload clean up sessions and particles.
- Precache and client logs contain no missing VPCF, VTEX, or VSND resources.
