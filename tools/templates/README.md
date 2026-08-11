# Source 2 Menu Resource Templates

[Chinese](README_CN.md)

PowerShell owns configuration loading, PNG rendering, orchestration, and validation. Static Source 2 text-resource syntax lives here so MKS, VTEX, and VPCF structure can be reviewed without embedding hundreds of lines in the generator.

Normal title, option, style, and page changes do not require edits in this directory. Edit `config/authoring/menu_definition.json`, run `tools/build_menu.ps1`, and follow the [Menu Customization Guide](../../docs/menu-customization-guide.md). Modify templates only when adding particle behavior or changing the underlying renderer topology.

## Files

- `materials/texture.vtex.tmpl`: one VTEX definition per generated texture.
- `materials/sequence_single.mks.tmpl`: standard single-frame sequence.
- `materials/sequence_legacy_item.mks.tmpl`: duplicate terminal frame required by legacy item particles.
- `particles/sprite.vpcf.tmpl`: minimal sprite-particle skeleton shared by items, status, shell, highlights, and cursor resources.
- `particles/dynamic_text_demo_sprite.vpcf.tmpl`: overlay sprite skeleton for the standalone dynamic-text panel and digit selectors; unlike normal menu sprites, CP16 is reserved for digit values.
- `particles/*_visibility.vpcf.fragment`: page, hover, and highlight visibility operators.
- `particles/dynamic_text_demo_digit_visibility.vpcf.fragment`: exact digit/slot alpha selector used by the independent demo root.
- `particles/particle_ui_atlas_sprite.vpcf.tmpl`: shared glyph-slot sprite for the sequence-atlas PoC, with a smaller glyph scale and retained overlay placement CPs.
- `particles/particle_ui_atlas_sequence.vpcf.fragment`: continuously copies one CP component into particle attribute 9 (`PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`).
- `particles/child_ref.vpcf.fragment` and `children.vpcf.fragment`: dynamic root child-particle lists.

Placeholders use `{{UPPER_SNAKE_CASE}}`. `generate_menu_assets.ps1` fails immediately when a template is missing, a renderer override is unknown, or an unresolved placeholder remains in generated output.

## Why the VPCF Template Is Small

Particle Editor exports every nested schema default, which made the previous sprite source nearly 1,600 lines. Source 2's resource compiler accepts omitted optional fields, and the runtime supplies their reflected schema defaults. `sprite.vpcf.tmpl` therefore retains only the operators and values used by this menu.

Normal generated sprites are about 149–172 lines; the dynamic root is slightly longer because it contains child-resource references. This is not missing functionality—it removes serialized defaults that do not change behavior.

Do not paste a complete Particle Editor export back into the template. When adding new particle behavior:

1. Identify the smallest operator or child fragment that expresses the behavior.
2. Add only the differing renderer values to the corresponding `New-MenuParticleDefinition` branch.
3. Run the generator.
4. Compile all generated VPCFs with Valve's `resourcecompiler`.
5. Inspect the operator/feature list with `resourceinfo`.

`Expand-MenuSpriteParticle` supplies shared values, highlight/cursor variants override only their differences, and visibility logic remains in short fragments. Adding items or pages does not require a VPCF-template change.
