import assert from "node:assert/strict";
import test from "node:test";
import {
  collectInformationGlyphs,
  characterSetPresets,
  countMenuPages,
  countRunes,
  createDefaultProject,
  flattenMenuOptions,
  themePresets,
  toMenuDefinition,
  toParticleTextDefinition,
  validateProject
} from "./designer-core.mjs";

test("default project exports both existing authoring formats", () => {
  const project = createDefaultProject();
  const menu = toMenuDefinition(project);
  const information = toParticleTextDefinition(project);

  assert.equal(menu.options.length, 1);
  assert.equal(menu.itemsPerPage, undefined);
  assert.equal(information.SlotCount, 7);
  assert.equal(information.Version, 2);
  assert.equal(information.FrameSize, 64);
  assert.equal(information.Rows.length, 4);
  assert.equal(information.ResourceName, "particle_text_runtime");
  assert.equal(information.Rows[0].RefreshMode, "Poll");
  assert.equal(information.Rows[0].UpdateIntervalMs, 250);
  assert.equal(information.Rows[1].RefreshMode, "Once");
  assert.equal(information.Rows[2].RefreshMode, "Push");
  assert.equal(information.CharacterSetPreset, "full-common");
  assert.deepEqual(
    information.GlyphCorpusFiles,
    characterSetPresets["full-common"].glyphCorpusFiles
  );
  assert.equal(information.MaximumSequences, 4096);
  assert.equal(information.Panel.BackgroundOpacity, 0);
  assert.equal(information.FontSize, 39);
  assert.equal(project.information.glyphSpacingFactor, 0.75);
  assert.equal(information.GlyphSpacingFactor, 0.75);
  assert.equal(validateProject(project).glyphCount, 3630);
});

test("explicit glyph spacing values survive normalization and export", () => {
  const project = createDefaultProject();
  project.information.glyphSpacingFactor = 1.25;

  const validation = validateProject(project);
  assert.equal(validation.project.information.glyphSpacingFactor, 1.25);
  assert.equal(
    toParticleTextDefinition(validation.project).GlyphSpacingFactor,
    1.25
  );
});

test("theme preset becomes generator-safe menu style", () => {
  const project = createDefaultProject();
  project.interactive.theme = "emerald";
  const menu = toMenuDefinition(project);
  assert.equal(menu.accent, themePresets.emerald.accent);
  assert.equal(menu.style.panelTopColor, themePresets.emerald.panelTopColor);
});

test("information panel background stays transparent for particle glyph output", () => {
  const project = createDefaultProject();
  project.information.panelBackgroundOpacity = 0.35;
  assert.equal(toParticleTextDefinition(project).Panel.BackgroundOpacity, 0);

  project.information.panelBackgroundOpacity = -1;
  assert.equal(validateProject(project).project.information.panelBackgroundOpacity, 0);
});

test("dynamic text font size is global, bounded, and exported", () => {
  const project = createDefaultProject();
  project.information.valueFontSize = 30;
  assert.equal(toParticleTextDefinition(project).FontSize, 30);

  project.information.valueFontSize = 120;
  assert.equal(validateProject(project).project.information.valueFontSize, 64);
});

test("nested options retain their tree and export only leaf callbacks", () => {
  const project = createDefaultProject();
  project.interactive.options = [{
    id: "loadout",
    title: "Loadout",
    subtitle: "Choose a preset",
    children: [{ id: "loadout.rifle", title: "Rifle", subtitle: "" }]
  }];
  const menu = toMenuDefinition(project);
  assert.equal(menu.options[0].children[0].id, "loadout.rifle");
  assert.equal(flattenMenuOptions(menu.options).length, 2);
  assert.equal(countMenuPages(menu.options), 2);
  assert.equal(validateProject(project).errors.length, 0);
});

test("nested page expansion is validated before generation", () => {
  const project = createDefaultProject();
  project.interactive.options = Array.from({ length: 64 }, (_, index) => ({
    id: `menu_${index + 1}`,
    title: `Menu ${index + 1}`,
    subtitle: "",
    children: [{
      id: `menu_${index + 1}.action`,
      title: "Action",
      subtitle: ""
    }]
  }));
  const result = validateProject(project);
  assert.equal(countMenuPages(result.project.interactive.options), 75);
  assert.match(result.errors.join("\n"), /75 页.*64 页/);
});

test("information glyphs combine data preset, custom subset, and samples", () => {
  const project = createDefaultProject();
  project.information.rows = [{
    id: "speed",
    label: "速度",
    source: "player_speed",
    dataKind: "integer",
    sample: "速度123",
    labelFontSize: 28,
    labelAlignment: "Center",
    maxCharacters: 7,
    alignment: "Right",
    extraGlyphs: "速度",
    refreshMode: "Poll",
    updateIntervalMs: 100
  }];
  const glyphs = collectInformationGlyphs(project.information);
  assert.match(glyphs, /0/);
  assert.match(glyphs, /速/);
  assert.match(glyphs, /度/);
  assert.equal(new Set(Array.from(glyphs)).size, Array.from(glyphs).length);
});

test("Unicode scalar counting does not split supplementary characters", () => {
  assert.equal(countRunes("A𠀀B"), 3);
});

test("row maximum length overflow is reported as a warning", () => {
  const project = createDefaultProject();
  project.information.rows[0].sample = "12345";
  project.information.rows[0].maxCharacters = 4;
  const result = validateProject(project);
  assert.equal(result.errors.length, 0);
  assert.equal(result.warnings.length, 1);
});

test("developer-controlled row count and long row segmentation are exported", () => {
  const project = createDefaultProject();
  project.information.rows = [
    project.information.rows[0],
    {
      id: "steamid",
      label: "SteamID64",
      source: "steamid64",
      dataKind: "steamid64",
      sample: "76561198000000000",
      labelFontSize: 20,
      labelAlignment: "Right",
      maxCharacters: 17,
      alignment: "Left",
      extraGlyphs: "",
      refreshMode: "Once",
      updateIntervalMs: 5000
    }
  ];
  const information = toParticleTextDefinition(project);
  assert.equal(information.Rows.length, 2);
  assert.equal(information.Rows[1].SegmentCount, 3);
  assert.equal(information.Rows[1].LabelFontSize, 24);
  assert.equal(information.Rows[1].LabelAlignment, "Right");
  assert.equal(information.Rows[1].RefreshMode, "Once");
});
