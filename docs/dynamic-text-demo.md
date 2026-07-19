# Standalone Dynamic Text Demo

[Chinese](dynamic-text-demo_CN.md)

The dynamic-text demo is a standalone information HUD for changing numeric content. It adds no state, entity, or visual layer to the normal `!pmenu` menu and has no mouse, hover, or selection behavior.

## Use

1. Install the compiled plugin and matching Source 2 resources on both the client and server.
2. Join alive and enter `!pspeed`.
3. Walk, run, jump, or stop. The panel displays horizontal velocity in units per second.
4. Enter `!pspeed` again, or press `R`/`Esc`, to close it.

The full command name is `swift_particle_dynamic_text_demo`; `pspeed` is the short alias.

## Position and Size

`dynamic_text_demo.json` is independent from the normal particle-menu configuration:

```json
{
  "X": 0.55,
  "Y": 0.55,
  "Scale": 0.45,
  "UpdateIntervalMs": 100,
  "MaximumDisplayValue": 9999
}
```

- `X` and `Y` are clamped to `-5..5` and are written to CP33.x/y.
- `Scale` is clamped to `0.05..2` and is written to CP34.x.
- Positive X moves the panel right; positive Y moves it upward in the current overlay renderer.
- Configuration values are captured when the panel opens.

Use `pspeed_layout` to print the current values. Use `pspeed_layout <x> <y> <scale>` to update the runtime default and the currently open panel without respawning it:

```text
pspeed_layout 0.55 0.55 0.45
```

This live adjustment is not written to disk. Edit `dynamic_text_demo.json` to persist it, then run `pspeed_layout reload` or reload the plugin.

## Separation from the Menu

The demo is implemented in `src/DynamicTextDemo.cs` and owns:

- its own command and chat aliases;
- its own per-player session dictionary;
- its own Tick sampling and button handling;
- its own `dynamic_text_demo.json` layout/data configuration;
- its own owner-only transmit refresh;
- its own root particle and `dynamic_text_demo_*` resources;
- its own CP17-first cleanup path.

`MenuSession`, `!pmenu`, `menu_hud_root.vpcf`, and `ParticleMenuPluginConfig` contain no speed-display state.

## Update Contract

The server calculates `sqrt(velocity.x² + velocity.y²)`, rounds away from zero, clamps to `0–9999`, and samples at most every 100 ms. It writes control points only when the displayed integer changes.

| Control point | Meaning |
| --- | --- |
| CP16.x/y/z | Thousands, hundreds, tens |
| CP33.x/y | Independent demo overlay origin |
| CP33.z | Ones |
| CP34.x | Independent demo scale |
| CP17.x/y | Particle lifetime and alpha cleanup |

A leading blank is encoded as `10`. Since the fixed child tree only has selectors for `0–9`, no child becomes visible for that position.

The runtime creates one network entity per open demo. Its VPCF tree contains the static panel plus forty child selectors (four positions × ten digits). Value changes update four control-point components; they do not spawn or remove entities.

## Boundary

This verifies bounded numeric runtime content using generated glyph sprites. It does not provide arbitrary strings, Unicode paragraphs, automatic line wrapping, or a Panorama DOM. IDA analysis confirms that ClientUI world-text panels have a networked message-text path, but that is a separate world-space backend and still needs an in-game overlay suitability test before integration.

The generated visual reference is `build/previews/dynamic_text_demo.png`.
