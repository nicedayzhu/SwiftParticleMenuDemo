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

## Minimal VPCF source

Particle Editor exports every nested schema default, which inflated the old sprite source to roughly 1,600 lines. Source 2's resource compiler accepts omitted optional fields and the runtime supplies their class defaults, so `sprite.vpcf.tmpl` now keeps only the operators and values used by this menu. Generated sprites are normally 149–169 lines; the dynamic root is slightly longer because it contains child resource references.

Do not paste a full Particle Editor export back into this template. Copy only behavior-changing fields from it, compile with Valve's `resourcecompiler`, and inspect the resulting operator/feature list with `resourceinfo`. `Expand-MenuSpriteParticle` supplies the shared values, highlight/cursor variants override only their differences, and visibility behavior lives in short fragments. Adding pages or items does not require VPCF template changes; edit `menu_config.json` instead.

When adding a genuinely new particle behavior:

1. Add the smallest operator/child fragment that expresses the behavior.
2. Add only the differing renderer values to the call in `New-MenuParticleDefinition`.
3. Re-run the generator and compile all generated VPCFs with Valve's `resourcecompiler`.
