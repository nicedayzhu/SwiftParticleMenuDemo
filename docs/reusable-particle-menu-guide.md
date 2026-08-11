# Reusable Virtual-Cursor Particle Menu Guide

This guide answers two questions:

1. Whether `!pmenu` and Box Sound use the same virtual-cursor principle.
2. What can be reused when building another image menu with three or more assets,
   and how the project should evolve into a data-driven implementation.

See [Menu Interaction Internals](menu-interaction-internals.md) for the complete
in-game input, hit-test, CP, and VPCF path. This guide focuses on reuse boundaries
and extension workflow.

> Current status: the project shares the particle protocol and some infrastructure,
> but it does not yet provide a generic “N images plus configuration equals an
> N-item menu” runtime or generator. A real three-image menu still requires code
> and resource work.

## Direct answer

The main menu and Box Sound share the same core pipeline:

```text
player yaw/pitch changes
  -> server integrates continuous virtual coordinates
  -> feature-specific hit test resolves a logical target
  -> CP33.z / CP34.z carry cursor position
  -> CP34.y carries the hover target
  -> VPCF children render the cursor and selected highlight
  -> E / Mouse1 activates the feature action
```

The input model and particle protocol are the same. Coordinate meaning, hit
rules, and business state machines are not. The current implementation is best
described as “shared low-level protocol, partially shared utilities, separate
feature controllers,” not a complete generic menu engine.

## Main-menu and Box Sound differences

| Area | `!pmenu` ScreenLocked menu | Box Sound |
| --- | --- | --- |
| Horizontal coordinate | continuous renderer X | continuous renderer X |
| Vertical coordinate | logical row, later converted to renderer Y | direct renderer Y |
| Hit test | six item rows plus Previous/Next/Close footer | four fixed X/Y quadrants |
| No-hover | disabled item, footer gap, or invalid bounds may return `-1` | always returns `0..3`; visual gaps belong to a tile |
| CP34.y | `0` none, `1..6` items, `7..9` footer | always `1..4` |
| Page | CP17.z drives pages | no paging; CP17.z remains at its initial page |
| Replication | target/page immediately; cursor movement uses step and interval throttling | writes changed values without the main cursor throttle |
| Activation guard | both input paths pass through a 180ms activation gate | 250ms prevents opening pass-through; no equivalent common activation gate |
| Action | page, submenu, close, or `MenuActions`; leaf closes | play a sound and remain open |
| Definition | pages, items, and actions in `config/runtime/menu_config.json` | sounds in `config/runtime/box_sounds.json`; four IDs, images, and layout remain fixed |

Fixed, FollowPosition, and other non-HUD `!pmenu` paths use an aim ray against a
world panel. They should remain outside a reusable ScreenLocked card-menu core.

## What is already reused

### Directly shared code

Because the plugin is a partial class, Box Sound directly uses common helpers:

- `TryGetViewPose`
- `NormalizeAngleDelta`
- `HasButton`
- `SpawnMenuParticle` and `HudParticleLayout`
- initial `ApplyHudLayout` CP16/17/33/34 assignments
- `StartParticleSystem` and `BeginParticleRemoval`
- `PlayMenuSound` and shared UI sounds
- the central `OnTick`, `OnClientKeyStateChanged`, and `OnPrecacheResource` entry points
- the same explicit precache, CP-before-Start, and handle-based cleanup rules

The owner-only transmit policy is the same, but `ApplyMenuTransmit` and
`ApplyBoxSoundTransmit` remain separate loops rather than a shared helper.

The resource side also has real reuse:

- one 1024×1024 full-canvas transparent layer contract
- the CP33/CP34 cursor and hover protocol
- the exact `menu_cursor.vpcf` child
- `hover_visibility.vpcf.fragment`
- the verified `menu_shell.vpcf` structure as the Box sprite base

### Same idea, duplicated controller code

The main menu and `src/BoxSoundFeature.cs` separately own:

- `LastViewAngles`, cursor, hover, button, and sent-snapshot session fields
- yaw/pitch delta clamping and integration
- raw button-edge handling
- later CP33/CP34 updates
- private-transmit refresh loops
- session dictionaries, tick snapshots, and close routing
- arbitration between key callbacks and tick input

Copying Box Sound for a third feature would copy this state machine again.

`config/runtime/box_sounds.json` is not a topology definition today. Loading is normalized
against `DefaultBoxSoundItems.Length` and four fixed IDs;
`BoxSoundItem.ParticlePath` is mainly used for precache while visible children
are statically compiled into `box_sound_hud_root.vpcf`. Of the four
`BoxSoundTileCenters`, only `[0]` initializes the cursor; later targeting comes
entirely from `ComputeBoxSoundHover` quadrant rules.

### Intentionally feature-specific

These concerns should not be forced into one large base class:

- item count, geometry, gaps, and disabled regions
- pages, footer, submenu, and close policy
- sound, command, page, or plugin-API actions
- keep-open versus close-after-selection behavior
- visual style and asset generation
- Box entity drop, aim, and broadcast behavior

Prefer small components composed by each feature.

## Does changing images require code?

| Requirement | Work needed today |
| --- | --- |
| Keep the four Box slots, IDs, and actions; replace four images | mostly replace source assets and rebuild; baked visible labels also require generator changes |
| Keep four slots; replace sounds | update `config/runtime/box_sounds.json`, redeploy/reload, and ensure precache |
| Change four slots to three real cards | change image generation, root topology, hover targets, C# items, and hit testing |
| Use three images for non-audio actions | also add action configuration and dispatch |
| Let future authors provide only images, rectangles, and actions | first implement the generic runtime and manifest generator below |

A three-image menu can absolutely use the same
`CParticleSystem + CP33/CP34 + full-canvas children` architecture. Today it is
not an automatic matter of deleting the fourth item.
Items do not require one CP each. CP34.y is a numeric selector: three items use
`1..3`, and N items can use `1..N`. Item/highlight children and hit definitions,
not network CP count, are what must grow with the item count.

## Three-image menu tutorial

This example uses three cards in one row. Its dimensions are illustrative rather
than a required design standard.

### 1. Define the canvas and hit rectangles

Keep the 1024×1024 transparent canvas:

| target | Pixel rectangle `(x, y, w, h)` | Pixel center | CP center `(x, y)` |
| ---: | --- | --- | --- |
| 1 | `(104, 300, 256, 320)` | `(232, 460)` | `(-0.546875, 0.1015625)` |
| 2 | `(384, 300, 256, 320)` | `(512, 460)` | `(0, 0.1015625)` |
| 3 | `(664, 300, 256, 320)` | `(792, 460)` | `(0.546875, 0.1015625)` |

Convert between pixels and particle renderer coordinates with:

```text
cpX = (pixelX - 512) / 512
cpY = (512 - pixelY) / 512

pixelX = 512 + cpX * 512
pixelY = 512 - cpY * 512
```

Convert the virtual cursor back to pixels and test the exact rectangles. Visual
gaps then naturally return no hover instead of being assigned to the nearest
quadrant as they are in the current Box menu.

### 2. Use one menu definition

The long-term solution should generate assets and runtime hit data from one
definition:

```jsonc
{
  "id": "three_image_demo",
  "canvas": { "width": 1024, "height": 1024 },
  "panelScale": 0.60,
  "cursor": {
    "sensitivityX": 0.035,
    "sensitivityY": 0.035,
    "minX": -0.85,
    "maxX": 0.85,
    "minY": -0.55,
    "maxY": 0.55
  },
  "items": [
    {
      "id": "first",
      "label": "First",
      "source": "tools/assets/three_image_demo/first.png",
      "rect": { "x": 104, "y": 300, "width": 256, "height": 320 },
      "actionId": "three_image.first"
    },
    {
      "id": "second",
      "label": "Second",
      "source": "tools/assets/three_image_demo/second.png",
      "rect": { "x": 384, "y": 300, "width": 256, "height": 320 },
      "actionId": "three_image.second"
    },
    {
      "id": "third",
      "label": "Third",
      "source": "tools/assets/three_image_demo/third.png",
      "rect": { "x": 664, "y": 300, "width": 256, "height": 320 },
      "actionId": "three_image.third"
    }
  ]
}
```

This is a proposed target schema. The current project does not consume it.

### 3. Generate full-canvas layers

Use an independent namespace such as `three_image_*`. Do not overwrite the
current `box_sound_*` resources; both features must remain independently
generatable, precacheable, and deployable.

The generator should produce:

- one 1024×1024 shell PNG
- three item PNGs, each drawing only its own card on a transparent full canvas
- three highlight PNGs, each drawing only its corresponding outline
- MKS and VTEX resources for every PNG
- three item and three highlight VPCFs
- one ScreenLocked root VPCF with those children and the shared cursor

Highlights use targets `1`, `2`, and `3` through
`hover_visibility.vpcf.fragment`. Keep the root topology flat:

```text
three_image_hud_root.vpcf
  ├─ item_1.vpcf
  ├─ item_2.vpcf
  ├─ item_3.vpcf
  ├─ highlight_1.vpcf   <- CP34.y == 1
  ├─ highlight_2.vpcf   <- CP34.y == 2
  ├─ highlight_3.vpcf   <- CP34.y == 3
  └─ menu_cursor.vpcf   <- CP33.z / CP34.z
```

`resources_src/` remains generated output. Put structural changes in a common
generator and `tools/templates/`.

### 4. Runtime state and tick

A feature session needs at least:

```text
owner slot
root particle handle
last view angles
cursor X/Y and current target
last sent cursor/target snapshot
last raw buttons and activation timestamp
transmit refresh timestamp
closing flag
```

Opening:

1. Read current view angles.
2. Place the cursor at the first enabled card center.
3. Build the initial `HudParticleLayout` with CP34.y set to `target + 1`, then
   call `SpawnMenuParticle`; the helper applies assignments and initial values
   before Start.
4. `SpawnMenuParticle` only writes transmit `true` for the owner. It does not
   write `false` for every other connected player, so immediately apply the
   owner-only transmit loop after it returns.

Each tick:

1. Normalize yaw/pitch deltas and clamp them to `±12°`.
2. Integrate X/Y with configurable signed sensitivity and bounds.
3. Hit-test manifest rectangles to obtain `-1` or `0..2`.
4. Update CP33.z and CP34.yz only when position or target changed.
5. Process new Mouse1/E edges.

### 5. Activation and actions

The cursor component must not know about sound playback. The feature maps targets
to actions:

```text
target 0 -> actionId three_image.first
target 1 -> actionId three_image.second
target 2 -> actionId three_image.third
```

Actions may call a registry, execute a command, play sound, or navigate elsewhere.
Key events and raw button edges must converge on one activation gate. Whether the
menu closes after activation remains feature configuration.

### 6. Precache, visibility, and cleanup

- Explicitly precache the root and every direct child VPCF.
- Precache any custom VSND used by actions.
- Immediately apply owner-only transmit to all connected players after creation,
  then reapply it whenever players connect.
- Stop and remove the root on close, death, disconnect, map change, or unload.
- Keep only `CHandle<CParticleSystem>` across delayed removal.
- Install the same compiled resources on server and clients.

### 7. Build integration

The current Box scripts and build collection use a `box_sound_*` prefix and four
fixed items. A new three-image feature needs:

- source assets and a definition file
- a common or feature-specific generator entry
- build collection, synchronization, and compilation for its namespace
- `.csproj` content/publish inclusion if it adds runtime JSON
- verification of generated PNG, MKS, VTEX, VPCF counts and references

## Recommended minimal abstraction

Extract stable components rather than creating an all-purpose menu base class:

| Component | Owns | Does not own |
| --- | --- | --- |
| `ViewDrivenCursor` | angle normalization, clamp, signed gain, bounds | hit test, particle, action |
| `HudHitRegionSet` | data-driven rectangle hit testing and enabled state | input or business behavior |
| `ParticleHudReplica` | CP33.z/CP34.yz snapshots, optional throttle, Updated call | target semantics |
| `ActivationGate` | key/raw-edge arbitration and one activation per press | selected action |

Use composition:

```csharp
internal sealed class ViewCursorState
{
    public QAngle LastViewAngles { get; set; }
    public float X { get; set; }
    public float Y { get; set; }
}

internal readonly record struct ViewCursorSettings(
    float XSensitivity,
    float YSensitivity,
    float MinX,
    float MaxX,
    float MinY,
    float MaxY,
    float XDirection,
    float YDirection,
    float MaxAngleDelta = 12f);

internal readonly record struct HudHitRegion(
    int Target,
    float MinX,
    float MaxX,
    float MinY,
    float MaxY,
    bool Enabled = true);
```

Main-menu and Box sessions compose these types while retaining their Page, Sound,
Action, and Close behavior.

Suggested files:

```text
src/ParticleHud/
  ViewDrivenCursor.cs
  HudHitRegion.cs
  ParticleHudReplica.cs
  ActivationGate.cs
tools/
  generate_card_menu_resources.ps1
  schemas/card_menu_definition.schema.json
```

### One source of truth for visuals and hit testing

The current Box layout has three manually synchronized representations:

1. pixel rectangles in `prepare_box_sound_images.ps1`
2. CP centers in `BoxSoundTileCenters`
3. quadrant behavior in `ComputeBoxSoundHover`

A common generator should instead produce both assets and runtime data:

```text
card_menu_definition.json
  ├─ PNG / MKS / VTEX
  ├─ item / highlight / root VPCF
  └─ card_menu_runtime.json
       ├─ normalized hit regions
       ├─ item and action IDs
       └─ resource paths and initial cursor
```

C# then loads the runtime manifest instead of duplicating layout coordinates.

## Recommended migration order

1. Add pure tests for angle wrap, `±12°` clamp, direction, bounds, hit testing,
   and input order.
2. Extract only `ViewDrivenCursor`, preserving both current coordinate outputs.
3. Extract `ActivationGate`; treat a Box tick-first duplicate fix as an explicit
   behavior change.
4. Extract `ParticleHudReplica` and an owner-only transmit helper.
5. Replace Box quadrants with data-driven regions and verify gap behavior.
6. Add a common card-menu manifest and resource generator.
7. Build the three-image menu as the first new example.
8. Only then consider moving `!pmenu` ScreenLocked behavior to the same pieces;
   keep world-ray modes separate.

## Regression checklist

- Angle wrap follows the shortest path and large deltas are clamped, not dropped.
- Signed X/Y gains and bounds preserve existing visual direction.
- Card edges, gaps, disabled regions, and outside-canvas points resolve correctly.
- Callback-to-tick and tick-to-callback orders activate once.
- CP34.y matches the visible highlight; CP33.z/CP34.z match the cursor.
- Unchanged state sends no redundant CP update.
- Initial CP values exist before Start.
- Two players receive only their own roots.
- Hover and activation do not grow persistent entity count.
- VPCF, VTEX, and VSND are generated, compiled, precached, and installed.
- Close, death, disconnect, map change, reload, and unload leave no entity or callback.

## When to abstract first

- Replacing four existing Box images: keep the current path.
- Building a real three-image menu or a second card-menu feature: extract
  `ViewDrivenCursor + HudHitRegionSet + ParticleHudReplica + ActivationGate` first.
- Allowing non-programmers to provide images, regions, and actions: also build
  the common manifest and generator; C# extraction alone is not enough.

The goal is not to make every feature the same menu. The goal is to make view
input, hit regions, CP replication, and lifecycle stable building blocks so each
feature only describes its assets, geometry, and actions.
