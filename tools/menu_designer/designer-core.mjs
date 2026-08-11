import { t } from "./i18n.mjs";

const ACTION_ID_PATTERN = /^[A-Za-z][A-Za-z0-9._-]*$/;
const HEX_COLOR_PATTERN = /^#[0-9A-Fa-f]{6}$/;

export const themePresets = Object.freeze({
  "carbon-gold": Object.freeze({
    label: "Carbon Gold",
    accent: "#E4AE39",
    panelTopColor: "#343532",
    panelBottomColor: "#282927",
    rowBackgroundColor: "#F1EEE7",
    backgroundTextureTint: "#D6D0C4"
  }),
  "midnight-blue": Object.freeze({
    label: "Midnight Blue",
    accent: "#4EA4FF",
    panelTopColor: "#222B35",
    panelBottomColor: "#171E26",
    rowBackgroundColor: "#EAF4FF",
    backgroundTextureTint: "#B8CDE2"
  }),
  "signal-red": Object.freeze({
    label: "Signal Red",
    accent: "#EF625F",
    panelTopColor: "#382727",
    panelBottomColor: "#261B1B",
    rowBackgroundColor: "#FFF0EE",
    backgroundTextureTint: "#E0BAB6"
  }),
  "emerald": Object.freeze({
    label: "Emerald",
    accent: "#43C9A3",
    panelTopColor: "#20332F",
    panelBottomColor: "#172521",
    rowBackgroundColor: "#E9FFF8",
    backgroundTextureTint: "#ACD6C9"
  })
});

export const dataKindGlyphs = Object.freeze({
  integer: "0123456789-",
  decimal: "0123456789.-",
  steamid64: "0123456789",
  text: ""
});

export const informationSources = Object.freeze([
  "player_speed",
  "player_name",
  "steamid64",
  "literal",
  "custom"
]);

export const informationRefreshModes = Object.freeze([
  "Once",
  "Poll",
  "Push"
]);

export const informationPositionPresets = Object.freeze({
  "Center": Object.freeze({ label: "居中", x: 0, y: 0, scale: 0.45 }),
  "TopLeft": Object.freeze({ label: "左上", x: -1.9, y: 0.9, scale: 0.45 }),
  "TopRight": Object.freeze({ label: "右上", x: 1.9, y: 0.9, scale: 0.45 }),
  "BottomLeft": Object.freeze({ label: "左下", x: -1.9, y: -0.9, scale: 0.45 }),
  "BottomRight": Object.freeze({ label: "右下", x: 1.9, y: -0.9, scale: 0.45 }),
  "LeftCenter": Object.freeze({ label: "左中", x: -1.9, y: 0, scale: 0.45 }),
  "RightCenter": Object.freeze({ label: "右中", x: 1.9, y: 0, scale: 0.45 }),
  "Custom": Object.freeze({ label: "自定义", x: 0, y: 0, scale: 0.45 })
});

export const characterSetPresets = Object.freeze({
  "full-common": Object.freeze({
    label: "完整中英文常用字符包",
    description: "3500 常用汉字、大小写英文、数字、中英文标点和常用符号。",
    estimatedGlyphCount: 3630,
    maximumSequences: 4096,
    glyphCorpusFiles: Object.freeze([
      "tools/charset/symbols.txt",
      "tools/charset/3500.txt"
    ])
  }),
  "latin-symbols": Object.freeze({
    label: "英文、数字与符号",
    description: "大小写英文、数字、中英文标点和常用符号，不包含常用汉字。",
    estimatedGlyphCount: 128,
    maximumSequences: 512,
    glyphCorpusFiles: Object.freeze([
      "tools/charset/symbols.txt"
    ])
  }),
  "project-subset": Object.freeze({
    label: "仅项目实际字符",
    description: "只收录预览内容和补充字符，资源最小，但不适合任意玩家名称。",
    estimatedGlyphCount: 2,
    maximumSequences: 4096,
    glyphCorpusFiles: Object.freeze([])
  })
});

function buildDefaultInformationRows() {
  return [
    {
      id: "speed",
      label: t("default.row.speed"),
      source: "player_speed",
      dataKind: "integer",
      sample: "250",
      labelFontSize: 24,
      labelAlignment: "Left",
      maxCharacters: 4,
      alignment: "Right",
      extraGlyphs: "",
      refreshMode: "Poll",
      updateIntervalMs: 250
    },
    {
      id: "player_name",
      label: t("default.row.player_name"),
      source: "player_name",
      dataKind: "text",
      sample: "PlayerA",
      labelFontSize: 24,
      labelAlignment: "Left",
      maxCharacters: 14,
      alignment: "Right",
      extraGlyphs: "",
      refreshMode: "Once",
      updateIntervalMs: 996
    },
    {
      id: "level",
      label: t("default.row.level"),
      source: "custom",
      dataKind: "integer",
      sample: "45",
      labelFontSize: 24,
      labelAlignment: "Left",
      maxCharacters: 4,
      alignment: "Right",
      extraGlyphs: "",
      refreshMode: "Push",
      updateIntervalMs: 1000
    },
    {
      id: "custom_4",
      label: t("default.row.custom", { index: 4 }),
      source: "custom",
      dataKind: "text",
      sample: t("default.sample"),
      labelFontSize: 24,
      labelAlignment: "Left",
      maxCharacters: 7,
      alignment: "Right",
      extraGlyphs: "",
      refreshMode: "Push",
      updateIntervalMs: 1000
    }
  ];
}

function clone(value) {
  return JSON.parse(JSON.stringify(value));
}

function text(value, fallback = "") {
  return typeof value === "string" ? value : fallback;
}

function boundedNumber(value, fallback, minimum, maximum) {
  const parsed = Number(value);
  return Number.isFinite(parsed)
    ? Math.min(maximum, Math.max(minimum, parsed))
    : fallback;
}

function slugify(value, fallback) {
  const normalized = text(value)
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  const candidate = normalized || fallback;
  return /^[a-z]/.test(candidate) ? candidate : `item_${candidate}`;
}

function uniqueRunes(values) {
  const seen = new Set();
  const result = [];
  for (const value of values) {
    for (const rune of Array.from(text(value))) {
      if (rune === "\r" || rune === "\n" || seen.has(rune)) {
        continue;
      }
      seen.add(rune);
      result.push(rune);
    }
  }
  return result;
}

function normalizeTheme(value) {
  return Object.hasOwn(themePresets, value) ? value : "carbon-gold";
}

function normalizeCharacterSetPreset(value) {
  return Object.hasOwn(characterSetPresets, value)
    ? value
    : "full-common";
}

function normalizeOptions(rawOptions, usedIds = new Set(), path = "") {
  const options = Array.isArray(rawOptions) ? rawOptions : [];
  const result = [];

  options.forEach((rawOption, index) => {
    const title = text(rawOption?.title, t("default.option.title", { index: index + 1 })).trim();
    let id = text(rawOption?.id).trim() || slugify(title, `item_${index + 1}`);
    const baseId = id;
    let suffix = 2;
    while (usedIds.has(id.toLowerCase())) {
      id = `${baseId}_${suffix}`;
      suffix += 1;
    }
    usedIds.add(id.toLowerCase());
    result.push({
      id,
      title,
      subtitle: text(rawOption?.subtitle).trim(),
      accent: HEX_COLOR_PATTERN.test(text(rawOption?.accent))
        ? rawOption.accent.toUpperCase()
        : "",
      children: normalizeOptions(
        rawOption?.children,
        usedIds,
        `${path}${index + 1}.`
      )
    });
  });

  if (result.length === 0 && path.length === 0) {
    result.push({
      id: "first_action",
      title: t("default.option.title", { index: 1 }),
      subtitle: t("default.option.subtitle"),
      accent: "",
      children: []
    });
  }
  return result;
}

export function flattenMenuOptions(options) {
  return (Array.isArray(options) ? options : []).flatMap((option) => [
    option,
    ...flattenMenuOptions(option.children)
  ]);
}

/**
 * Mirrors tools/build_menu.ps1: every non-empty sibling group expands to one
 * or more six-item pages, then each child group expands depth-first.
 */
export function countMenuPages(options) {
  const siblings = Array.isArray(options) ? options : [];
  const ownPages = Math.max(1, Math.ceil(siblings.length / 6));
  return ownPages + siblings.reduce(
    (total, option) => total + ((option.children?.length ?? 0) > 0
      ? countMenuPages(option.children)
      : 0),
    0
  );
}

function normalizeInformationRows(rawRows) {
  const rows = Array.isArray(rawRows) && rawRows.length > 0
    ? rawRows
    : buildDefaultInformationRows();
  const usedIds = new Set();
  return rows.map((rawRow, index) => {
    const label = text(rawRow?.label, t("default.row.custom", { index: index + 1 })).trim() ||
      t("default.row.custom", { index: index + 1 });
    let id = text(rawRow?.id).trim() || slugify(label, `row_${index + 1}`);
    const baseId = id;
    let suffix = 2;
    while (usedIds.has(id.toLowerCase())) {
      id = `${baseId}_${suffix}`;
      suffix += 1;
    }
    usedIds.add(id.toLowerCase());
    const dataKind = Object.hasOwn(dataKindGlyphs, rawRow?.dataKind)
      ? rawRow.dataKind
      : "text";
    const source = informationSources.includes(rawRow?.source)
      ? rawRow.source
      : "custom";
    const defaultRefreshMode = source === "player_speed"
      ? "Poll"
      : source === "custom"
        ? "Push"
        : "Once";
    const defaultMaximum = dataKind === "steamid64"
      ? 17
      : dataKind === "text"
        ? 14
        : 7;
    return {
      id,
      label,
      source,
      dataKind,
      sample: text(rawRow?.sample, dataKind === "text" ? t("default.sample") : "0"),
      labelFontSize: Math.round(boundedNumber(
        rawRow?.labelFontSize,
        24,
        14,
        36
      )),
      labelAlignment:
        ["Left", "Center", "Right"].includes(rawRow?.labelAlignment)
          ? rawRow.labelAlignment
          : "Left",
      maxCharacters: Math.round(boundedNumber(
        rawRow?.maxCharacters,
        defaultMaximum,
        1,
        21
      )),
      alignment: ["Left", "Center", "Right"].includes(rawRow?.alignment)
        ? rawRow.alignment
        : "Left",
      extraGlyphs: text(rawRow?.extraGlyphs),
      refreshMode: informationRefreshModes.includes(rawRow?.refreshMode)
        ? rawRow.refreshMode
        : defaultRefreshMode,
      updateIntervalMs: Math.round(boundedNumber(
        rawRow?.updateIntervalMs,
        source === "player_speed" ? 250 : 1000,
        50,
        60000
      ))
    };
  });
}

export function normalizeProject(rawProject) {
  const project = rawProject && typeof rawProject === "object" ? rawProject : {};
  const interactive = project.interactive ?? {};
  const information = project.information ?? {};

  const result = {
    $schema: "../schemas/menu_studio_project.schema.json",
    version: 1,
    projectName: text(project.projectName, "Swift Particle UI").trim() || "Swift Particle UI",
    activeView: information.active === true && interactive.active !== true
      ? "information"
      : text(project.activeView) === "information"
        ? "information"
        : "interactive",
    interactive: {
      active: interactive.active !== false,
      command: "pmenu",
      title: text(interactive.title, "Swift Particle Menu").trim() || "Swift Particle Menu",
      eyebrow: text(interactive.eyebrow, "SERVER MENU"),
      footer: text(interactive.footer, "SWIFT MENU"),
      hint: text(interactive.hint, "MOUSE AIM   E SELECT   R / ESC CLOSE"),
      closeGlyph: text(interactive.closeGlyph, "X") || "X",
      theme: normalizeTheme(interactive.theme),
      panelBackgroundOpacity: boundedNumber(interactive.panelBackgroundOpacity, 1, 0, 1),
      positionPreset: ["TopLeft", "TopRight", "BottomLeft", "BottomRight", "Center", "LeftCenter", "RightCenter", "Custom"].includes(interactive.positionPreset) ? interactive.positionPreset : "Center",
      options: normalizeOptions(interactive.options)
    },
    information: {
      active: information.active !== false,
      command: "ptext",
      title: text(information.title, "PLAYER INFORMATION").trim() || "PLAYER INFORMATION",
      subtitle: text(information.subtitle, "LIVE PLAYER DATA"),
      footer: text(information.footer, "PARTICLE HUD · LIVE"),
      theme: normalizeTheme(information.theme ?? "midnight-blue"),
      // Information panels use transparent static chrome. Keep the legacy
      // field in the project model for backward-compatible imports, but never
      // expose a background surface in generated Particle Text assets.
      panelBackgroundOpacity: 0,
      backdropOpacity: boundedNumber(information.backdropOpacity, 0.55, 0, 1),
      titleFontSize: boundedNumber(information.titleFontSize, 23, 8, 72),
      subtitleFontSize: boundedNumber(information.subtitleFontSize, 15, 8, 72),
      footerFontSize: boundedNumber(information.footerFontSize, 13, 8, 72),
      titleColor: HEX_COLOR_PATTERN.test(text(information.titleColor))
        ? information.titleColor.toUpperCase()
        : "",
      subtitleColor: HEX_COLOR_PATTERN.test(text(information.subtitleColor))
        ? information.subtitleColor.toUpperCase()
        : "",
      footerColor: HEX_COLOR_PATTERN.test(text(information.footerColor))
        ? information.footerColor.toUpperCase()
        : "",
      positionPreset: Object.hasOwn(informationPositionPresets, information.positionPreset)
        ? information.positionPreset : "Center",
      layoutX: boundedNumber(information.layoutX, 0, -5, 5),
      layoutY: boundedNumber(information.layoutY, 0, -5, 5),
      layoutScale: boundedNumber(information.layoutScale, 0.45, 0.05, 2),
      glyphSpacingFactor: boundedNumber(information.glyphSpacingFactor, 0.75, 0.3, 2.5),
      fontFamily: text(information.fontFamily, "Microsoft YaHei UI").trim() || "Microsoft YaHei UI",
      valueFontSize: boundedNumber(information.valueFontSize, 39, 14, 64),
      characterSetPreset: normalizeCharacterSetPreset(
        information.characterSetPreset
      ),
      rows: normalizeInformationRows(information.rows),
      coverageFile: text(
        information.coverageFile,
        "tools/charset/3500.txt"
      )
    }
  };

  // Auto-derive label font size from unified value font size.
  // Glyphs render at FontSize in a 64x64 frame and are scaled by
  // TextScale (~0.045), so a 1.625x multiplier keeps visual parity.
  const labelSize = Math.round(result.information.valueFontSize / 1.625);
  result.information.rows.forEach((row) => { row.labelFontSize = labelSize; });
  return result;
}

export function collectInformationGlyphs(information) {
  const normalized = normalizeProject({ information }).information;
  return uniqueRunes(normalized.rows.flatMap((row) => [
    dataKindGlyphs[row.dataKind],
    row.extraGlyphs,
    row.sample
  ])).join("");
}

export function countRunes(value) {
  return Array.from(text(value)).length;
}

export function validateProject(rawProject) {
  const project = normalizeProject(rawProject);
  const errors = [];
  const warnings = [];

  const allOptions = flattenMenuOptions(project.interactive.options);
  if (allOptions.length > 384) {
    errors.push(t("validate.option-too-many"));
  }
  const menuPageCount = countMenuPages(project.interactive.options);
  if (menuPageCount > 64) {
    errors.push(t("validate.pages-too-many", { count: menuPageCount }));
  }

  const usedIds = new Set();
  allOptions.forEach((option, index) => {
    if (!option.title) {
      errors.push(t("validate.option-no-title", { index: index + 1 }));
    }
    if (!ACTION_ID_PATTERN.test(option.id)) {
      errors.push(t("validate.option-id-invalid", { id: option.id }));
    }
    const key = option.id.toLowerCase();
    if (usedIds.has(key)) {
      errors.push(t("validate.option-id-dupe", { id: option.id }));
    }
    usedIds.add(key);
  });

  const characterPreset =
    characterSetPresets[project.information.characterSetPreset];
  const projectGlyphCount =
    countRunes(collectInformationGlyphs(project.information)) + 2;
  const supplementalGlyphCount = countRunes(uniqueRunes(
    project.information.rows.map((row) => row.extraGlyphs)
  ).join(""));
  const glyphCount = project.information.characterSetPreset === "project-subset"
    ? projectGlyphCount
    : characterPreset.estimatedGlyphCount + supplementalGlyphCount;
  if (glyphCount > characterPreset.maximumSequences) {
    errors.push(
      t("validate.glyph-overflow", { count: glyphCount, limit: characterPreset.maximumSequences })
    );
  }

  if (project.information.rows.length > 8) {
    errors.push(t("validate.too-many-rows"));
  }
  const maxStaticGlyphs = 21;
  const staticLimits = [
    { value: project.information.title, label: t("field.panel-title"), max: maxStaticGlyphs },
    { value: project.information.subtitle, label: t("field.subtitle"), max: maxStaticGlyphs },
    { value: project.information.footer, label: t("field.panel-footer"), max: maxStaticGlyphs }
  ];
  staticLimits.forEach(({ value, label, max }) => {
    if (countRunes(value) > max) {
      errors.push(
        t("validate.static-overflow", { label, value, count: countRunes(value), max })
      );
    }
  });
  const rowIds = new Set();
  project.information.rows.forEach((row, index) => {
    if (!ACTION_ID_PATTERN.test(row.id)) {
      errors.push(t("validate.row-id-invalid", { index: index + 1, id: row.id }));
    }
    const rowKey = row.id.toLowerCase();
    if (rowIds.has(rowKey)) {
      errors.push(t("validate.row-id-dupe", { id: row.id }));
    }
    rowIds.add(rowKey);
    const runeCount = countRunes(row.sample);
    if (runeCount > row.maxCharacters) {
      warnings.push(
        t("validate.sample-truncate", { label: row.label, count: runeCount, max: row.maxCharacters })
      );
    }
    if (
      project.information.characterSetPreset === "project-subset" &&
      row.dataKind === "text" &&
      row.extraGlyphs.length === 0
    ) {
      warnings.push(
        t("validate.subset-warn", { label: row.label })
      );
    }
  });

  return {
    project,
    errors,
    warnings,
    menuPageCount,
    glyphCount,
    glyphLimit: characterPreset.maximumSequences
  };
}

export function toMenuDefinition(rawProject) {
  const { project, errors } = validateProject(rawProject);
  if (errors.length > 0) {
    throw new Error(errors.join("\n"));
  }

  const preset = themePresets[project.interactive.theme];
  return {
    $schema: "../schemas/menu_definition.schema.json",
    title: project.interactive.title,
    eyebrow: project.interactive.eyebrow,
    closeGlyph: project.interactive.closeGlyph,
    hint: project.interactive.hint,
    footer: project.interactive.footer,
    accent: preset.accent,
    options: project.interactive.options.map(function exportOption(option) {
      return {
        id: option.id,
        title: option.title,
        subtitle: option.subtitle,
        ...(option.accent ? { accent: option.accent } : {}),
        ...(option.children.length > 0
          ? { children: option.children.map(exportOption) }
          : {})
      };
    }),
    style: {
      panelTopAlpha: 248,
      panelBackgroundOpacity: project.interactive.panelBackgroundOpacity,
      panelBottomAlpha: 245,
      panelTopColor: preset.panelTopColor,
      panelBottomColor: preset.panelBottomColor,
      panelShadowAlpha: 0,
      panelLeftAccentWidth: 5,
      rowBackgroundAlpha: 30,
      rowBackgroundColor: preset.rowBackgroundColor,
      backgroundTextureOpacity: 0,
      backgroundTextureTileSize: 576,
      backgroundTextureTint: preset.backgroundTextureTint
    }
  };
}

export function toParticleTextDefinition(rawProject) {
  const { project, errors } = validateProject(rawProject);
  if (errors.length > 0) {
    throw new Error(errors.join("\n"));
  }

  const characterPreset =
    characterSetPresets[project.information.characterSetPreset];
  return {
    Version: 2,
    ResourceName: "particle_text_runtime",
    FontFamily: project.information.fontFamily,
    FrameSize: 64,
    FontSize: project.information.valueFontSize,
    // Bump this when the raster contract changes.  Studio compares generated
    // definitions, so this deliberately triggers the one-time migration
    // rebuild required to replace an older themed glyph atlas.
    GlyphRenderProfile: "neutral-text-v1",
    Glyphs: collectInformationGlyphs(project.information),
    GlyphCorpusFiles: [...characterPreset.glyphCorpusFiles],
    CharacterSetPreset: project.information.characterSetPreset,
    BlankGlyph: " ",
    FallbackGlyph: "?",
    MaximumSequences: characterPreset.maximumSequences,
    SlotCount: 7,
    GlyphSpacingFactor: project.information.glyphSpacingFactor,
    CoverageFile: project.information.coverageFile,
    Layout: {
      X: project.information.layoutX,
      Y: project.information.layoutY,
      Scale: project.information.layoutScale
    },
    Panel: {
      Title: project.information.title,
      Subtitle: project.information.subtitle,
      Footer: project.information.footer,
      StylePreset: project.information.theme,
      BackgroundOpacity: 0,
      BackdropOpacity: project.information.backdropOpacity,
      TitleFontSize: project.information.titleFontSize ?? 23,
      SubtitleFontSize: project.information.subtitleFontSize ?? 15,
      FooterFontSize: project.information.footerFontSize ?? 13,
      ...(project.information.titleColor ? { TitleColor: project.information.titleColor } : {}),
      ...(project.information.subtitleColor ? { SubtitleColor: project.information.subtitleColor } : {}),
      ...(project.information.footerColor ? { FooterColor: project.information.footerColor } : {})
    },
    Rows: project.information.rows.map((row) => ({
      Id: row.id,
      Label: row.label,
      Source: row.source,
      DataKind: row.dataKind,
      Sample: row.sample,
      LabelFontSize: row.labelFontSize,
      LabelAlignment: row.labelAlignment,
      MaxCharacters: row.maxCharacters,
      SegmentCount: Math.ceil(row.maxCharacters / 7),
      Alignment: row.alignment,
      ExtraGlyphs: row.extraGlyphs,
      RefreshMode: row.refreshMode,
      UpdateIntervalMs: row.updateIntervalMs
    }))
  };
}

export function buildInformationBindingStub(rawProject) {
  const { project, errors } = validateProject(rawProject);
  if (errors.length > 0) {
    throw new Error(errors.join("\n"));
  }

  const customRows = project.information.rows.filter((row) =>
    row.source === "custom");
  const cases = customRows.length > 0
    ? customRows.map((row) => {
      const sample = row.sample
        .replaceAll("\\", "\\\\")
        .replaceAll("\"", "\\\"");
      return `        "${row.id}" => "${sample}", // TODO: ${row.label}`;
    }).join("\n")
    : "";
  return `// Generated by Swift Particle Menu Studio.
// Built-in sources (speed, player name, SteamID64, literal) are handled by the demo.
// Implement only rows whose Source is "custom", keyed by stable row ID.
private static string? BuildCustomParticleTextRowValue(IPlayer player, string rowId)
{
    return rowId switch
    {
${cases}
        _ => null
    };
}
`;
}

export function createDefaultProject() {
  return normalizeProject({});
}

export function cloneProject(project) {
  return clone(normalizeProject(project));
}
