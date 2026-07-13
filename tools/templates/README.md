# Menu resource templates

PowerShell owns configuration, PNG drawing, orchestration and validation. Static Source 2 resource syntax lives here so VPCF, VTEX and MKS structure can be reviewed without editing large here-strings in the generator.

## Files

- `materials/texture.vtex.tmpl`: one VTEX definition per generated texture.
- `materials/sequence_single.mks.tmpl`: standard one-frame sequence.
- `materials/sequence_legacy_item.mks.tmpl`: duplicated terminal frame required by legacy item particles.
- `particles/sprite.vpcf.tmpl`: the single verified sprite-particle skeleton used by items, status, shell, highlight and cursor resources.
- `particles/*_visibility.vpcf.fragment`: small operators for page, hover and highlight visibility.
- `particles/child_ref.vpcf.fragment` and `children.vpcf.fragment`: dynamic root children.

Placeholders use `{{UPPER_SNAKE_CASE}}`. `generate_menu_assets.ps1` fails when a template is missing, an unknown renderer override is supplied, or a placeholder remains unresolved.

## Why the VPCF skeleton is long

`sprite.vpcf.tmpl` is intentionally the one large file in this directory. Source 2's particle editor serializes the renderer and its nested dynamic parameters with many default fields, so the verified source is roughly 1,600 lines. Splitting that serialization into arbitrary line-count fragments would make it harder to compare with Particle Editor output and would not create a useful extension point.

Specialized particles must not copy this file. `Expand-MenuSpriteParticle` supplies normal renderer defaults, highlight/cursor variants override only their differing values, and visibility behavior lives in short fragments. Adding pages or items does not require any VPCF template changes; edit `menu_config.json` instead.

When adding a genuinely new particle behavior:

1. Add the smallest operator/child fragment that expresses the behavior.
2. Add only the differing renderer values to the call in `New-MenuParticleDefinition`.
3. Re-run the generator and confirm existing generated resources remain byte-identical unless the behavior change is intentional.
