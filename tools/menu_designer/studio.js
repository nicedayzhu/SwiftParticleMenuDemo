import { characterSetPresets, countMenuPages, informationPositionPresets } from "./designer-core.mjs";
import { t, getLocale, setLocale, toggleLocale, initDomI18n } from "./i18n.mjs";

const themes = {
  "carbon-gold": {
    label: "Carbon Gold",
    accent: "#E4AE39",
    panelTop: "#343532",
    panelBottom: "#282927"
  },
  "midnight-blue": {
    label: "Midnight Blue",
    accent: "#4EA4FF",
    panelTop: "#222B35",
    panelBottom: "#171E26"
  },
  "signal-red": {
    label: "Signal Red",
    accent: "#EF625F",
    panelTop: "#382727",
    panelBottom: "#261B1B"
  },
  emerald: {
    label: "Emerald",
    accent: "#43C9A3",
    panelTop: "#20332F",
    panelBottom: "#172521"
  }
};

const dataKindGlyphs = {
  integer: "0123456789-",
  decimal: "0123456789.-",
  steamid64: "0123456789",
  text: ""
};

function sourceLabel(key) {
  return t(`source.${key}`, {});
}

function refreshModeLabel(key) {
  return t(`refresh.${key}`, {});
}

function alignmentLabel(key) {
  return t(`align.${key}`, {});
}

function dataKindLabel(key) {
  return t(`kind.${key}`, {});
}

const elements = {
  shell: document.getElementById("studio-shell"),
  properties: document.getElementById("properties-panel"),
  content: document.getElementById("content-panel"),
  preview: document.getElementById("particle-preview"),
  caption: document.getElementById("preview-caption"),
  canvasStatus: document.getElementById("canvas-status"),
  projectSummary: document.getElementById("project-summary"),
  interactiveTab: document.getElementById("interactive-tab"),
  informationTab: document.getElementById("information-tab"),
  addContent: document.getElementById("add-content"),
  save: document.getElementById("save-project"),
  generate: document.getElementById("generate-project"),
  exportProject: document.getElementById("export-project"),
  importProject: document.getElementById("project-import"),
  buildTitle: document.getElementById("build-title"),
  buildMessage: document.getElementById("build-message"),
  stateDot: document.getElementById("state-dot"),
  generatedLinks: document.getElementById("generated-links"),
  buildOutput: document.getElementById("build-output"),
  buildLog: document.getElementById("build-log"),
  generationOverlay: document.getElementById("generation-overlay"),
  generationPhase: document.getElementById("generation-phase"),
  generationSteps: document.getElementById("generation-steps"),
  generationElapsed: document.getElementById("generation-elapsed"),
  toggleLocale: document.getElementById("toggle-locale")
};

let project;
let pageIndex = 0;
let lastActivatedAction = "";
let busy = false;
let generationStartedAt = 0;
let generationProgressTimer = null;
let exactPreviewReady = false;
let exactPreviewDirty = false;
let exactPreviewSyncing = false;
let exactPreviewError = "";
let exactPreviewTimer = null;
let exactPreviewRevision = 0;
let exactPreviewAssetVersion = Date.now();
let exactPreviewAssetBaseUrl = "/project/resources_src/materials/swift_particle_menu";
let exactInformationPreviewUrl = "/project/build/previews/particle_text_runtime.png";
let exactPreviewSyncRequested = false;
let previewMenuOpen = true;
let previewHoverTarget = 0;
let previewCursorX = 512;
let previewCursorY = 301;
let previewMenuPath = [];
let activeInformationRow = 0;

function escapeHtml(value) {
  return String(value ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll("\"", "&quot;")
    .replaceAll("'", "&#039;");
}

function slugify(value, fallback) {
  const normalized = String(value ?? "")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  const candidate = normalized || fallback;
  return /^[a-z]/.test(candidate) ? candidate : `item_${candidate}`;
}

function readPath(path) {
  return path.split(".").reduce((value, key) => value?.[key], project);
}

function writePath(path, value) {
  const parts = path.split(".");
  const finalKey = parts.pop();
  const target = parts.reduce((current, key) => current[key], project);
  target[finalKey] = value;
}

function themeOptions(selected) {
  return Object.entries(themes)
    .map(([value, theme]) =>
      `<option value="${value}"${value === selected ? " selected" : ""}>${theme.label}</option>`)
    .join("");
}

function characterSetOptions(selected) {
  return Object.entries(characterSetPresets)
    .map(([value, preset]) =>
      `<option value="${value}"${value === selected ? " selected" : ""}>${escapeHtml(t(`charset.${value}`))}</option>`)
    .join("");
}

function field(label, path, value, hint = "", type = "text") {
  return `
    <div class="field">
      <label for="field-${path}">${escapeHtml(label)}</label>
      <input id="field-${path}" type="${type}" value="${escapeHtml(value)}" data-bind="${path}">
      ${hint ? `<span class="field-hint">${escapeHtml(hint)}</span>` : ""}
    </div>`;
}

function opacitySlider(path, value, hint) {
  const opacity = Math.max(0, Math.min(1, Number(value) || 0));
  const percent = Math.round(opacity * 100);
  return `
    <div class="field opacity-field">
      <div class="field-label-row">
        <label for="field-${path}">${escapeHtml(t("field.panel-bg-opacity"))}</label>
        <output data-opacity-output="${path}">${percent}%</output>
      </div>
      <input id="field-${path}" type="range" min="0" max="1" step="0.01"
             value="${opacity}" data-bind="${path}">
      <span class="field-hint">${escapeHtml(hint)}</span>
    </div>`;
}

function dynamicValueFontSizeField(value) {
  const fontSize = Math.max(14, Math.min(64, Number(value) || 39));
  const activeLabelSize = project.information.rows[activeInformationRow]?.labelFontSize ?? 24;
  const matchingSize = Math.round(activeLabelSize / (0.36 / 0.58));
  return `
    <div class="field dynamic-font-field">
      <div class="field-label-row">
        <label for="field-information.valueFontSize">${escapeHtml(t("field.dynamic-font-size"))}</label>
        <output data-value-font-output>${Math.round(fontSize)} ${escapeHtml(t("field.dynamic-font-unit"))}</output>
      </div>
      <input id="field-information.valueFontSize" type="range" min="14" max="64" step="1"
             value="${fontSize}" data-bind="information.valueFontSize">
      <div class="field-inline-action">
        <span class="field-hint">${escapeHtml(t("hint.dynamic-font-size"))}</span>
        <button class="text-button" type="button" data-action="match-value-font-size" data-value="${matchingSize}">${escapeHtml(t("button.match-label-size", { size: matchingSize }))}</button>
      </div>
    </div>`;
}

function renderProperties() {
  if (project.activeView === "interactive") {
    const menu = project.interactive;
    elements.properties.innerHTML = `
      <section class="field-group">
        <p class="field-group-title">${escapeHtml(t("group.static-text"))}</p>
        ${field(t("field.menu-title"), "interactive.title", menu.title)}
        ${field(t("field.eyebrow"), "interactive.eyebrow", menu.eyebrow)}
        ${field(t("field.footer"), "interactive.footer", menu.footer)}
        ${field(t("field.hint"), "interactive.hint", menu.hint)}
      </section>
      <section class="field-group">
        <p class="field-group-title">${escapeHtml(t("group.auto-style"))}</p>
        <div class="field">
          <label for="interactive-theme">${escapeHtml(t("field.theme"))}</label>
          <select id="interactive-theme" data-bind="interactive.theme">
            ${themeOptions(menu.theme)}
          </select>
          <span class="field-hint">${escapeHtml(t("hint.theme"))}</span>
        </div>
        ${opacitySlider("interactive.panelBackgroundOpacity", menu.panelBackgroundOpacity, t("hint.panel-bg-opacity"))}
        <div class="field">
          <label for="interactive-position">${escapeHtml(t("field.position-preset"))}</label>
          <select id="interactive-position" data-bind="interactive.positionPreset">
            ${["TopLeft", "TopRight", "BottomLeft", "BottomRight", "Center", "LeftCenter", "RightCenter", "Custom"].map((value) => `<option value="${value}"${menu.positionPreset === value ? " selected" : ""}>${escapeHtml(t(`position.${value}`))}</option>`).join("")}
          </select>
          <span class="field-hint">${escapeHtml(t("hint.position-preset"))}</span>
        </div>
      </section>`;
    return;
  }

  const information = project.information;
  elements.properties.innerHTML = `
    <section class="field-group">
      <p class="field-group-title">${escapeHtml(t("group.panel-content"))}</p>
      <div class="field">
        <label for="field-information.title">${escapeHtml(t("field.panel-title"))}</label>
        <div style="display:flex;gap:4px;align-items:end">
          <input id="field-information.title" type="text" value="${escapeHtml(information.title)}" data-bind="information.title" style="flex:1 1 0">
          <input id="field-information.titleFontSize" type="number" min="8" max="72" style="width:46px;min-height:36px;padding:0 4px;font-size:11px;text-align:center"
                 value="${information.titleFontSize ?? 23}" data-bind="information.titleFontSize" title="${escapeHtml(t("field.font-size-abbr"))}">
          <input id="field-information.titleColor" type="color" style="width:34px;min-height:36px;padding:1px;cursor:pointer;flex-shrink:0"
                 value="${information.titleColor || "#808080"}" data-bind="information.titleColor" title="${escapeHtml(t("field.color-abbr"))}">
          <button class="list-action" type="button" data-action="reset-color" data-value="information.titleColor" style="font-size:9px;width:auto;padding:2px 5px;flex-shrink:0">${escapeHtml(t("button.color-default"))}</button>
        </div>
      </div>
      <div class="field">
        <label for="field-information.subtitle">${escapeHtml(t("field.subtitle"))}</label>
        <div style="display:flex;gap:4px;align-items:end">
          <input id="field-information.subtitle" type="text" value="${escapeHtml(information.subtitle)}" data-bind="information.subtitle" style="flex:1 1 0">
          <input id="field-information.subtitleFontSize" type="number" min="8" max="72" style="width:46px;min-height:36px;padding:0 4px;font-size:11px;text-align:center"
                 value="${information.subtitleFontSize ?? 15}" data-bind="information.subtitleFontSize" title="${escapeHtml(t("field.font-size-abbr"))}">
          <input id="field-information.subtitleColor" type="color" style="width:34px;min-height:36px;padding:1px;cursor:pointer;flex-shrink:0"
                 value="${information.subtitleColor || "#808080"}" data-bind="information.subtitleColor" title="${escapeHtml(t("field.color-abbr"))}">
          <button class="list-action" type="button" data-action="reset-color" data-value="information.subtitleColor" style="font-size:9px;width:auto;padding:2px 5px;flex-shrink:0">${escapeHtml(t("button.color-default"))}</button>
        </div>
      </div>
      <div class="field">
        <label for="field-information.footer">${escapeHtml(t("field.panel-footer"))}</label>
        <div style="display:flex;gap:4px;align-items:end">
          <input id="field-information.footer" type="text" value="${escapeHtml(information.footer)}" data-bind="information.footer" style="flex:1 1 0">
          <input id="field-information.footerFontSize" type="number" min="8" max="72" style="width:46px;min-height:36px;padding:0 4px;font-size:11px;text-align:center"
                 value="${information.footerFontSize ?? 13}" data-bind="information.footerFontSize" title="${escapeHtml(t("field.font-size-abbr"))}">
          <input id="field-information.footerColor" type="color" style="width:34px;min-height:36px;padding:1px;cursor:pointer;flex-shrink:0"
                 value="${information.footerColor || "#808080"}" data-bind="information.footerColor" title="${escapeHtml(t("field.color-abbr"))}">
          <button class="list-action" type="button" data-action="reset-color" data-value="information.footerColor" style="font-size:9px;width:auto;padding:2px 5px;flex-shrink:0">${escapeHtml(t("button.color-default"))}</button>
        </div>
      </div>
    </section>
    <section class="field-group">
      <p class="field-group-title">${escapeHtml(t("group.style"))}</p>
      <div class="field">
        <label for="information-theme">${escapeHtml(t("field.theme"))}</label>
        <select id="information-theme" data-bind="information.theme">
          ${themeOptions(information.theme)}
        </select>
      </div>
      <div class="field opacity-field">
        <div class="field-label-row">
          <label for="field-information.backdropOpacity">${escapeHtml(t("field.backdrop-opacity"))}</label>
          <output data-opacity-output="information.backdropOpacity">${Math.round((information.backdropOpacity ?? 0.55) * 100)}%</output>
        </div>
        <input id="field-information.backdropOpacity" type="range" min="0" max="1" step="0.01"
               value="${information.backdropOpacity ?? 0.55}" data-bind="information.backdropOpacity">
      </div>
      <div class="field opacity-field">
        <div class="field-label-row">
          <label for="field-information.valueFontSize">${escapeHtml(t("field.font-size-unified"))}</label>
          <output data-value-font-output>${Math.round(information.valueFontSize)} px</output>
        </div>
        <input id="field-information.valueFontSize" type="range" min="14" max="64" step="1"
               value="${information.valueFontSize}" data-bind="information.valueFontSize">
        <span class="field-hint">${escapeHtml(t("hint.font-size-unified"))}</span>
      </div>
      ${field(t("field.font-family"), "information.fontFamily", information.fontFamily)}
    </section>
    <section class="field-group">
      <p class="field-group-title">${escapeHtml(t("group.position"))}</p>
      <div class="field">
        <label for="information-position">${escapeHtml(t("field.default-position"))}</label>
        <select id="information-position" data-bind="information.positionPreset">
          ${Object.entries(informationPositionPresets).map(([value, preset]) =>
            `<option value="${value}"${information.positionPreset === value ? " selected" : ""}>${escapeHtml(t(`position.${value}`))}</option>`).join("")}
        </select>
      </div>
      <div class="field-row">
        <div class="field">
          <label for="field-information.layoutX">X</label>
          <input id="field-information.layoutX" type="range" min="-5" max="5" step="0.01"
                 value="${information.layoutX ?? 0}" data-bind="information.layoutX">
          <output style="font-size:11px;color:var(--muted)">${(information.layoutX ?? 0).toFixed(2)}</output>
        </div>
        <div class="field">
          <label for="field-information.layoutY">Y</label>
          <input id="field-information.layoutY" type="range" min="-5" max="5" step="0.01"
                 value="${information.layoutY ?? 0}" data-bind="information.layoutY">
          <output style="font-size:11px;color:var(--muted)">${(information.layoutY ?? 0).toFixed(2)}</output>
        </div>
      </div>
      <div class="field">
        <label for="field-information.layoutScale">${escapeHtml(t("field.scale"))}</label>
        <input id="field-information.layoutScale" type="range" min="0.05" max="2" step="0.01"
               value="${information.layoutScale ?? 0.45}" data-bind="information.layoutScale">
        <output style="font-size:11px;color:var(--muted)">${(information.layoutScale ?? 0.45).toFixed(2)}</output>
      </div>
    </section>
    <section class="field-group">
      <p class="field-group-title">${escapeHtml(t("group.glyph"))}</p>
      <div class="field">
        <label for="information-character-set">${escapeHtml(t("field.character-set"))}</label>
        <select id="information-character-set" data-bind="information.characterSetPreset">
          ${characterSetOptions(information.characterSetPreset)}
        </select>
      </div>
    </section>`;
}

function optionPathText(path) {
  return path.join(".");
}

function parseOptionPath(value) {
  return String(value ?? "").split(".").filter(Boolean).map(Number);
}

function optionsAtPath(path) {
  let options = project.interactive.options;
  for (const index of path) {
    options = options[index]?.children ?? [];
  }
  return options;
}

function optionAtPath(path) {
  if (path.length === 0) {
    return null;
  }
  return optionsAtPath(path.slice(0, -1))[path[path.length - 1]] ?? null;
}

function flattenInteractiveOptions(options = project.interactive.options) {
  return options.flatMap((option) => [option, ...flattenInteractiveOptions(option.children ?? [])]);
}

function totalInteractivePages(options = project.interactive.options) {
  return countMenuPages(options);
}

function newInteractiveOption(index) {
  return {
    id: `action_${index}`,
    title: t("default.new-action", { index }),
    subtitle: t("default.new-action-desc"),
    accent: "",
    children: []
  };
}

function renderInteractiveOption(option, path, index, count, depth = 0) {
  const pathText = optionPathText(path);
  const prefix = depth === 0 ? "ACTION" : `SUBMENU ${depth}`;
  const childrenInfo = option.children?.length
    ? ` · ${t("card.submenu", { count: option.children.length })}`
    : "";
  return `
    <article class="list-card" style="margin-left:${depth * 18}px">
      <div class="list-card-header">
        <span class="list-index">${prefix} ${index + 1}${childrenInfo}</span>
        <div class="list-actions">
          <button class="list-action" type="button" data-action="move-option-up" data-path="${pathText}" aria-label="${t("button.move-up")}" ${index === 0 ? "disabled" : ""}>↑</button>
          <button class="list-action" type="button" data-action="move-option-down" data-path="${pathText}" aria-label="${t("button.move-down")}" ${index === count - 1 ? "disabled" : ""}>↓</button>
          <button class="list-action" type="button" data-action="remove-option" data-path="${pathText}" aria-label="${t("button.delete")}">×</button>
        </div>
      </div>
      <div class="field">
        <label for="option-title-${pathText}">${escapeHtml(t("field.option-title"))}</label>
        <input id="option-title-${pathText}" value="${escapeHtml(option.title)}" data-option-path="${pathText}" data-option-key="title">
      </div>
      <div class="field">
        <label for="option-subtitle-${pathText}">${escapeHtml(t("field.option-subtitle"))}</label>
        <input id="option-subtitle-${pathText}" value="${escapeHtml(option.subtitle)}" data-option-path="${pathText}" data-option-key="subtitle">
      </div>
      <div class="field">
        <label for="option-id-${pathText}">${escapeHtml(t("field.option-id"))}</label>
        <input id="option-id-${pathText}" value="${escapeHtml(option.id)}" data-option-path="${pathText}" data-option-key="id">
      </div>
      <button class="button button-secondary" type="button" data-action="add-child-option" data-path="${pathText}">${escapeHtml(t("button.add-child"))}</button>
    </article>
    ${(option.children ?? []).map((child, childIndex) =>
      renderInteractiveOption(child, [...path, childIndex], childIndex, option.children.length, depth + 1)
    ).join("")}`;
}

function renderContent() {
  if (project.activeView === "interactive") {
    const options = flattenInteractiveOptions();
    elements.content.innerHTML = `
      <div class="metric-row">
        <span class="metric"><strong>${options.length}</strong>${escapeHtml(t("metric.actions"))}</span>
        <span class="metric"><strong>${totalInteractivePages()}</strong>${escapeHtml(t("metric.pages"))}</span>
      </div>
      <div class="content-list">
        ${project.interactive.options.map((option, index) =>
          renderInteractiveOption(option, [index], index, project.interactive.options.length)
        ).join("")}
      </div>`;
    return;
  }

  const validation = validateLocally();
  const segmentCount = project.information.rows.reduce(
    (total, row) => total + Math.ceil(row.maxCharacters / 7),
    0
  );
  const glyphPrefix = validation.glyphIsEstimate ? "~" : "";
  elements.content.innerHTML = `
    <div class="metric-row">
      <span class="metric ${validation.glyphCount > validation.glyphLimit ? "is-warning" : ""}"><strong>${glyphPrefix}${validation.glyphCount}</strong> / ${validation.glyphLimit} ${escapeHtml(t("metric.glyphs"))}</span>
      <span class="metric"><strong>${project.information.rows.length}</strong> ${escapeHtml(t("metric.rows"))}</span>
      <span class="metric"><strong>${segmentCount}</strong> ${escapeHtml(t("metric.segments"))}</span>
    </div>
    <div class="content-list">
      ${project.information.rows.map((row, index) => {
        const runeCount = Array.from(row.sample).length;
        const rowSegments = Math.ceil(row.maxCharacters / 7);
        return `
          <details class="list-card row-card${runeCount > row.maxCharacters ? " is-warning" : ""}"${index === activeInformationRow ? " open" : ""}>
            <summary class="row-card-summary" data-row-summary="${index}">
              <span><strong>${escapeHtml(row.label)}</strong><small>${sourceLabel(row.source)} · ${row.dataKind} · ${runeCount}/${row.maxCharacters}</small></span>
              <span class="row-card-meta">${escapeHtml(t("info.row-meta", { index: index + 1, segments: rowSegments }))}</span>
            </summary>
            <div class="row-card-body">
            <div class="field">
              <label for="row-label-${index}">${escapeHtml(t("field.row-label"))}</label>
              <input id="row-label-${index}" value="${escapeHtml(row.label)}" data-row-index="${index}" data-row-key="label">
            </div>
            <div class="field-row">
              <div class="field">
                <label for="row-id-${index}">${escapeHtml(t("field.row-id"))}</label>
                <input id="row-id-${index}" value="${escapeHtml(row.id)}" data-row-index="${index}" data-row-key="id">
              </div>
              <div class="field">
                <label for="row-source-${index}">${escapeHtml(t("field.row-source"))}</label>
                <select id="row-source-${index}" data-row-index="${index}" data-row-key="source">
                  ${["player_speed", "player_name", "steamid64", "literal", "custom"].map((value) =>
                    `<option value="${value}"${row.source === value ? " selected" : ""}>${sourceLabel(value)}</option>`).join("")}
                </select>
              </div>
            </div>
            <div class="field">
              <label for="row-sample-${index}">${escapeHtml(t("field.row-sample"))}</label>
              <input id="row-sample-${index}" value="${escapeHtml(row.sample)}" data-row-index="${index}" data-row-key="sample">
              <span class="field-hint">${escapeHtml(t("hint.row-sample"))}</span>
            </div>
            <div class="field-row">
              <div class="field">
                <label for="row-kind-${index}">${escapeHtml(t("field.row-kind"))}</label>
                <select id="row-kind-${index}" data-row-index="${index}" data-row-key="dataKind">
                  <option value="integer"${row.dataKind === "integer" ? " selected" : ""}>${dataKindLabel("integer")}</option>
                  <option value="decimal"${row.dataKind === "decimal" ? " selected" : ""}>${dataKindLabel("decimal")}</option>
                  <option value="steamid64"${row.dataKind === "steamid64" ? " selected" : ""}>${dataKindLabel("steamid64")}</option>
                  <option value="text"${row.dataKind === "text" ? " selected" : ""}>${dataKindLabel("text")}</option>
                </select>
              </div>
              <div class="field">
                <label for="row-alignment-${index}">${escapeHtml(t("field.row-alignment"))}</label>
                <select id="row-alignment-${index}" data-row-index="${index}" data-row-key="alignment">
                  <option value="Left"${row.alignment === "Left" ? " selected" : ""}>${alignmentLabel("Left")}</option>
                  <option value="Center"${row.alignment === "Center" ? " selected" : ""}>${alignmentLabel("Center")}</option>
                  <option value="Right"${row.alignment === "Right" ? " selected" : ""}>${alignmentLabel("Right")}</option>
                </select>
              </div>
            </div>
            <div class="field-row">
              <div class="field">
                <label for="row-max-${index}">${escapeHtml(t("field.row-max"))}</label>
                <input id="row-max-${index}" type="number" min="1" max="21" value="${row.maxCharacters}" data-row-index="${index}" data-row-key="maxCharacters">
              </div>
              <div class="field">
                <label for="row-refresh-${index}">${escapeHtml(t("field.row-refresh"))}</label>
                <select id="row-refresh-${index}" data-row-index="${index}" data-row-key="refreshMode">
                  ${["Once", "Poll", "Push"].map((value) =>
                    `<option value="${value}"${row.refreshMode === value ? " selected" : ""}>${refreshModeLabel(value)}</option>`).join("")}
                </select>
              </div>
            </div>
            <div class="field">
                <label for="row-interval-${index}">${escapeHtml(t("field.row-interval"))}</label>
                <input id="row-interval-${index}" type="number" min="50" max="60000" value="${row.updateIntervalMs}" data-row-index="${index}" data-row-key="updateIntervalMs"${row.refreshMode === "Poll" ? "" : " disabled"}>
                <span class="field-hint">${escapeHtml(
                  row.refreshMode === "Poll"
                    ? t("hint.row-interval.poll")
                    : row.refreshMode === "Once"
                      ? t("hint.row-interval.once")
                      : t("hint.row-interval.push")
                )}</span>
            </div>
            <div class="field">
              <label for="row-glyphs-${index}">${escapeHtml(t("field.row-extra-glyphs"))}</label>
              <input id="row-glyphs-${index}" value="${escapeHtml(row.extraGlyphs)}" data-row-index="${index}" data-row-key="extraGlyphs">
              <span class="field-hint">${escapeHtml(
                (project.information.characterSetPreset === "project-subset"
                  ? t("hint.extra-glyphs.subset")
                  : t("hint.extra-glyphs.full"))
                + t("hint.extra-glyphs.suffix")
              )}</span>
            </div>
            <div class="row-card-actions">
              <button class="list-action" type="button" data-action="move-row-up" data-index="${index}" aria-label="${t("button.move-up")}" ${index === 0 ? "disabled" : ""}>${escapeHtml(t("button.move-up"))}</button>
              <button class="list-action" type="button" data-action="move-row-down" data-index="${index}" aria-label="${t("button.move-down")}" ${index === project.information.rows.length - 1 ? "disabled" : ""}>${escapeHtml(t("button.move-down"))}</button>
              <button class="list-action list-action-danger" type="button" data-action="remove-row" data-index="${index}" aria-label="${t("button.delete")}">${escapeHtml(t("button.delete"))}</button>
            </div>
            </div>
          </details>`;
      }).join("")}
    </div>
    ${validation.messages.length > 0
      ? `<ul class="validation-list${validation.hasErrors ? " has-errors" : ""}">${validation.messages.map((message) => `<li>${escapeHtml(message)}</li>`).join("")}</ul>`
      : ""}`;
}

function interactivePageCount() {
  return Math.max(1, Math.ceil(optionsAtPath(previewMenuPath).length / 6));
}

function previewAssetUrl(fileName) {
  return `${exactPreviewAssetBaseUrl}/${fileName}?v=${exactPreviewAssetVersion}`;
}

function interactivePageItems() {
  const start = pageIndex * 6;
  return Array.from({ length: 6 }, (_, index) =>
    optionsAtPath(previewMenuPath)[start + index] ?? null);
}

function previewPageMap() {
  const pages = [];
  function addPages(options, path) {
    const firstPage = pages.length;
    const count = Math.max(1, Math.ceil(options.length / 6));
    for (let localPage = 0; localPage < count; localPage += 1) {
      pages.push({ path, localPage });
    }
    options.forEach((option, index) => {
      if ((option.children?.length ?? 0) > 0) {
        addPages(option.children, [...path, index]);
      }
    });
    return firstPage;
  }
  addPages(project.interactive.options, []);
  return pages;
}

function currentPreviewAssetPageIndex() {
  const pathText = optionPathText(previewMenuPath);
  return previewPageMap().findIndex((page) =>
    optionPathText(page.path) === pathText && page.localPage === pageIndex
  );
}

function previewTargetDescription() {
  if (!previewMenuOpen) {
    return t("preview.closed");
  }
  const pageItems = interactivePageItems();
  if (previewHoverTarget >= 0 && previewHoverTarget < 6) {
    const option = pageItems[previewHoverTarget];
    return option
      ? (option.children?.length
        ? t("preview.open-submenu", { title: option.title })
        : t("preview.activate-action", { title: option.title, id: option.id }))
      : t("preview.no-option");
  }
  if (previewHoverTarget === 6) {
    return t("preview.prev-page", { current: pageIndex + 1, total: interactivePageCount() });
  }
  if (previewHoverTarget === 7) {
    return t("preview.next-page", { current: pageIndex + 1, total: interactivePageCount() });
  }
  if (previewHoverTarget === 8) {
    return t("preview.close-menu");
  }
  return t("preview.move-mouse");
}

function renderExactInteractivePreview() {
  const model = globalThis.MenuPreviewModel;
  if (!model) {
    elements.preview.innerHTML = `
      <div class="studio-exact-preview">
        <div class="preview-unavailable-state">
          <strong>${escapeHtml(t("preview.model-not-loaded"))}</strong>
          <p>${escapeHtml(t("preview.model-retry"))}</p>
        </div>
      </div>`;
    return;
  }

  if (!exactPreviewReady) {
    elements.preview.innerHTML = `
      <div class="studio-exact-preview">
        <div class="preview-unavailable-state">
          <strong>${escapeHtml(exactPreviewSyncing ? t("preview.syncing") : t("preview.not-ready"))}</strong>
          <p>${escapeHtml(exactPreviewError
            ? exactPreviewError
            : t("preview.no-css-sim"))}</p>
          ${exactPreviewSyncing
            ? ""
            : `<button class="button button-primary" type="button" data-action="refresh-exact-preview">${escapeHtml(t("preview.generate-load"))}</button>`}
        </div>
      </div>`;
    return;
  }

  const { constants } = model;
  const pageCount = interactivePageCount();
  pageIndex = Math.min(pageIndex, pageCount - 1);
  const pageItems = interactivePageItems();
  const assetPageIndex = Math.max(0, currentPreviewAssetPageIndex());
  const itemHighlightVisible =
    previewMenuOpen && previewHoverTarget >= 0 && previewHoverTarget < 6;
  const itemHighlightOffset = constants.firstRowHighlightTop -
    constants.sourceHighlightTop +
    (Math.max(0, previewHoverTarget) * constants.rowSpacing);
  const navigationHighlightVisible =
    previewMenuOpen && previewHoverTarget >= 6 && previewHoverTarget <= 8;
  const cursorXPercent =
    ((previewCursorX - constants.canvasHalf) / constants.canvasSize) * 100;
  const cursorYPercent =
    ((previewCursorY - constants.canvasHalf) / constants.canvasSize) * 100;
  const statusFile = `menu_page_status_${assetPageIndex + 1}.png`;
  const itemLayers = pageItems.map((_, itemIndex) => {
    const fileName = model.itemFileName(assetPageIndex, itemIndex);
    return `<img alt="" src="${previewAssetUrl(fileName)}">`;
  }).join("");

  elements.preview.innerHTML = `
    <div class="studio-exact-preview">
      <div class="studio-menu-frame${previewMenuOpen ? "" : " is-closed"}"
           data-exact-menu-frame
           aria-label="">
        <img class="studio-menu-layer" alt="" src="${previewAssetUrl("menu_shell.png")}">
        <img class="studio-menu-layer studio-effect-layer${itemHighlightVisible ? " is-visible" : ""}"
             alt=""
             src="${previewAssetUrl("menu_highlight.png")}"
             style="transform:translateY(${(itemHighlightOffset / constants.canvasSize) * 100}%)">
        ${navigationHighlightVisible
          ? `<img class="studio-menu-layer studio-effect-layer is-visible"
                  alt=""
                  src="${previewAssetUrl(`menu_navigation_highlight_${previewHoverTarget - 5}.png`)}">`
          : ""}
        <img class="studio-menu-layer" alt="" src="${previewAssetUrl(statusFile)}">
        <img class="studio-menu-layer" alt="" src="${previewAssetUrl("menu_page_total.png")}">
        <div class="studio-item-layers" aria-hidden="true">${itemLayers}</div>
        <img class="studio-menu-layer studio-cursor-layer"
             alt=""
             src="${previewAssetUrl("menu_cursor.png")}"
             style="transform:translate(${cursorXPercent}%, ${cursorYPercent}%)">
        ${previewMenuOpen
          ? ""
          : `<div class="preview-closed-state">
               <strong>${escapeHtml(lastActivatedAction
                 ? t("preview.activated", { action: lastActivatedAction })
                 : t("preview.menu-closed"))}</strong>
               <p>${escapeHtml(t("preview.closed-desc"))}</p>
               <button class="button button-primary" type="button" data-action="reopen-exact-preview">${escapeHtml(t("preview.reopen"))}</button>
             </div>`}
      </div>
      ${exactPreviewSyncing || exactPreviewDirty
        ? `<div class="preview-sync-state">${escapeHtml(exactPreviewSyncing
          ? t("preview.sync-refreshing")
          : t("preview.sync-dirty"))}</div>`
        : ""}
    </div>`;
}

function renderExactInformationPreview() {
  if (!exactPreviewReady) {
    elements.preview.innerHTML = `
      <div class="studio-exact-preview">
        <div class="preview-unavailable-state">
          <strong>${escapeHtml(exactPreviewSyncing ? t("preview.info-syncing") : t("preview.info-not-ready"))}</strong>
          <p>${escapeHtml(exactPreviewError
            ? exactPreviewError
            : t("preview.info-no-css"))}</p>
          ${exactPreviewSyncing
            ? ""
            : `<button class="button button-primary" type="button" data-action="refresh-exact-preview">${escapeHtml(t("preview.generate-load"))}</button>`}
        </div>
      </div>`;
    return;
  }

  const layoutX = project.information.layoutX ?? 0;
  const layoutY = project.information.layoutY ?? 0;
  const layoutScale = project.information.layoutScale ?? 0.45;
  const imgPct = Math.min(90, 65 * layoutScale / 0.45);
  const half = imgPct / 2;
  const leftPct = 50 + layoutX * 9.25 - half;
  const topPct = 50 - layoutY * 18.5 - half;
  const srcUrl = `${exactInformationPreviewUrl}?v=${exactPreviewAssetVersion}`;
  elements.preview.innerHTML = `
    <div class="studio-exact-preview" style="overflow:visible">
      <img class="studio-information-output"
           alt=""
           src="${srcUrl}"
            style="width:${imgPct}%;height:${imgPct}%;
                   left:${leftPct}%;top:${topPct}%">
      <button class="info-fullscreen-btn" type="button"
              data-action="toggle-info-fullscreen"
              title="${escapeHtml(t("preview.fullscreen"))}"
              style="position:absolute;right:8px;top:8px;z-index:10;
                     background:rgba(0,0,0,0.6);color:#fff;border:1px solid #555;
                     border-radius:4px;padding:4px 10px;font-size:12px;cursor:pointer;">⛶ ${escapeHtml(t("preview.fullscreen").split("(")[0])}</button>
      ${exactPreviewSyncing || exactPreviewDirty
        ? `<div class="preview-sync-state">${escapeHtml(exactPreviewSyncing
          ? t("preview.info-sync-rows")
          : t("preview.info-dirty"))}</div>`
        : ""}
    </div>`;
  updateInfoFullscreenOverlay(layoutX, layoutY, layoutScale, srcUrl);
}

function renderPreview() {
  const activeTab = project.activeView === "interactive"
    ? elements.interactiveTab
    : elements.informationTab;
  elements.interactiveTab.classList.toggle("is-active", activeTab === elements.interactiveTab);
  elements.informationTab.classList.toggle("is-active", activeTab === elements.informationTab);

  if (project.activeView === "interactive") {
    const fs = document.getElementById("info-fullscreen-overlay");
    if (fs) fs.hidden = true;
    const menu = project.interactive;
    const pageCount = interactivePageCount();
    renderExactInteractivePreview();
    elements.canvasStatus.textContent =
      t("canvas.interactive", { cmd: menu.command, pages: pageCount });
    elements.caption.textContent = exactPreviewError
      ? t("canvas.refresh-failed", { error: exactPreviewError })
      : exactPreviewSyncing
        ? t("canvas.sync-hint-int")
        : exactPreviewDirty
          ? t("canvas.dirty-int")
          : previewTargetDescription();
  } else {
    elements.preview.parentElement.style.overflow = "visible";
    const information = project.information;
    const segmentCount = information.rows.reduce(
      (total, row) => total + Math.ceil(row.maxCharacters / 7),
      0
    );
    renderExactInformationPreview();
    elements.canvasStatus.textContent =
      t("canvas.information", { cmd: information.command, rows: information.rows.length, segments: segmentCount });
    elements.caption.textContent = exactPreviewError
      ? t("canvas.resource-failed", { error: exactPreviewError })
      : exactPreviewSyncing
        ? t("canvas.sync-hint-info")
        : exactPreviewDirty
          ? t("canvas.dirty-info")
          : t("canvas.info-desc");
  }
}

function collectGlyphs() {
  const information = project.information;
  const values = information.rows.flatMap((row) => [
    dataKindGlyphs[row.dataKind] ?? "",
    row.extraGlyphs,
    row.sample
  ]);
  const glyphs = new Set();
  values.forEach((value) => {
    Array.from(String(value ?? "")).forEach((rune) => {
      if (rune !== "\r" && rune !== "\n") {
        glyphs.add(rune);
      }
    });
  });
  return glyphs;
}

function validateLocally() {
  const messages = [];
  let hasErrors = false;
  const ids = new Set();
  const actionIdPattern = /^[A-Za-z][A-Za-z0-9._-]*$/;
  flattenInteractiveOptions().forEach((option) => {
    if (!actionIdPattern.test(option.id)) {
      messages.push(t("validate.local-id-invalid", { id: option.id }));
      hasErrors = true;
    }
    const key = option.id.toLowerCase();
    if (ids.has(key)) {
      messages.push(t("validate.local-id-dupe", { id: option.id }));
      hasErrors = true;
    }
    ids.add(key);
  });
  const characterPreset =
    characterSetPresets[project.information.characterSetPreset] ??
    characterSetPresets["full-common"];
  const projectGlyphCount = collectGlyphs().size + 2;
  const glyphIsEstimate =
    project.information.characterSetPreset !== "project-subset";
  const supplementalGlyphs = new Set();
  project.information.rows.forEach((row) => {
    Array.from(String(row.extraGlyphs ?? "")).forEach((rune) => {
      if (rune !== "\r" && rune !== "\n") {
        supplementalGlyphs.add(rune);
      }
    });
  });
  const glyphCount = glyphIsEstimate
    ? characterPreset.estimatedGlyphCount + supplementalGlyphs.size
    : projectGlyphCount;
  const glyphLimit = characterPreset.maximumSequences;
  if (glyphCount > glyphLimit) {
    messages.push(
      t("validate.glyph-overflow", { count: glyphCount, limit: glyphLimit })
    );
    hasErrors = true;
  }
  if (project.information.rows.length > 8) {
    messages.push(t("validate.too-many-rows-8"));
    hasErrors = true;
  }
  const rowIds = new Set();
  project.information.rows.forEach((row, index) => {
    if (!actionIdPattern.test(row.id)) {
      messages.push(t("validate.local-row-id-invalid", { index: index + 1, id: row.id }));
      hasErrors = true;
    }
    const key = row.id.toLowerCase();
    if (rowIds.has(key)) {
      messages.push(t("validate.local-row-id-dupe", { id: row.id }));
      hasErrors = true;
    }
    rowIds.add(key);
    const runeCount = Array.from(row.sample).length;
    if (runeCount > row.maxCharacters) {
      messages.push(
        t("validate.local-sample-truncate", { label: row.label, count: runeCount, max: row.maxCharacters })
      );
    }
    if (
      project.information.characterSetPreset === "project-subset" &&
      row.dataKind === "text" &&
      row.extraGlyphs.length === 0
    ) {
      messages.push(
        t("validate.local-subset-warn", { label: row.label })
      );
    }
  });
  return { glyphCount, glyphLimit, glyphIsEstimate, messages, hasErrors };
}

function renderMeta() {
  const validation = validateLocally();
  const optionCount = flattenInteractiveOptions().length;
  const pages = totalInteractivePages();
  const rowCount = project.information.rows.length;
  elements.projectSummary.textContent =
    `${project.projectName} · ${optionCount} actions / ${pages} pages · ${rowCount} info rows · ${validation.glyphIsEstimate ? "~" : ""}${validation.glyphCount}/${validation.glyphLimit} glyphs`;
  elements.generate.disabled = busy || exactPreviewSyncing || validation.hasErrors;
}

function renderAll() {
  renderProperties();
  renderContent();
  renderPreview();
  renderMeta();
}

function setBusy(isBusy, title, message, isError = false) {
  busy = isBusy;
  elements.save.disabled = isBusy;
  elements.generate.disabled =
    isBusy || exactPreviewSyncing || validateLocally().hasErrors;
  elements.buildTitle.textContent = title;
  elements.buildMessage.textContent = message;
  elements.stateDot.classList.toggle("is-busy", isBusy);
  elements.stateDot.classList.toggle("is-error", isError);
}

function updateGenerationProgress() {
  const elapsedMs = Date.now() - generationStartedAt;
  const elapsedSeconds = (elapsedMs / 1000).toFixed(1);
  const stage = elapsedMs < 700
    ? 0
    : elapsedMs < 1800
      ? 1
      : 2;
  const labels = [
    t("build.gen-step-validate"),
    t("build.gen-step-definitions"),
    t("build.gen-step-assets")
  ];
  elements.generationPhase.textContent = labels[stage];
  elements.generationElapsed.textContent = `${t("gen.elapsed")} ${elapsedSeconds} ${t("gen.elapsed.unit")}`;
  for (const step of elements.generationSteps.children) {
    const index = Number(step.dataset.step);
    step.classList.toggle("is-active", index === stage);
    step.classList.toggle("is-complete", index < stage);
  }
}

function setGenerationLock(isLocked) {
  if (isLocked) {
    document.activeElement?.blur();
    generationStartedAt = Date.now();
    elements.generationOverlay.hidden = false;
    document.body.classList.add("is-generating");
    elements.shell.inert = true;
    updateGenerationProgress();
    generationProgressTimer = window.setInterval(updateGenerationProgress, 100);
    return;
  }
  if (generationProgressTimer !== null) {
    window.clearInterval(generationProgressTimer);
    generationProgressTimer = null;
  }
  elements.shell.inert = false;
  document.body.classList.remove("is-generating");
  elements.generationOverlay.hidden = true;
}

async function request(path, options = {}) {
  const separator = path.includes("?") ? "&" : "?";
  const localePath = `${path}${separator}locale=${getLocale()}`;
  const response = await fetch(localePath, {
    ...options,
    headers: {
      "Content-Type": "application/json",
      ...(options.headers ?? {})
    }
  });
  const result = await response.json();
  if (!response.ok || result.ok === false) {
    throw new Error(result.error ?? `HTTP ${response.status}`);
  }
  return result;
}

function scheduleExactPreviewSync(delay = 700) {
  exactPreviewDirty = true;
  exactPreviewRevision += 1;
  if (exactPreviewTimer !== null) {
    window.clearTimeout(exactPreviewTimer);
  }
  exactPreviewTimer = window.setTimeout(() => {
    exactPreviewTimer = null;
    syncExactPreview();
  }, delay);
}

async function syncExactPreview() {
  if (busy) {
    exactPreviewSyncRequested = true;
    return;
  }
  if (exactPreviewSyncing) {
    exactPreviewSyncRequested = true;
    return;
  }

  const revision = exactPreviewRevision;
  exactPreviewSyncing = true;
  exactPreviewError = "";
  renderPreview();
  renderMeta();
  try {
    const result = await request("/api/preview", {
      method: "POST",
      body: JSON.stringify(project)
    });
    exactPreviewAssetBaseUrl = result.assetBaseUrl;
    exactInformationPreviewUrl = result.informationPreviewUrl;
    exactPreviewAssetVersion = Date.now();
    exactPreviewReady = true;
    if (revision === exactPreviewRevision) {
      exactPreviewDirty = false;
    }
  } catch (error) {
    exactPreviewError = error.message;
  } finally {
    exactPreviewSyncing = false;
    renderPreview();
    renderMeta();
  }

  if (exactPreviewSyncRequested || revision !== exactPreviewRevision) {
    exactPreviewSyncRequested = false;
    scheduleExactPreviewSync(0);
  }
}

async function saveProject() {
  setBusy(true, t("build.saving"), t("build.saving-desc"));
  try {
    const result = await request("/api/save", {
      method: "POST",
      body: JSON.stringify(project)
    });
    setBusy(
      false,
      t("build.saved"),
      result.warnings.length > 0
        ? result.warnings.join(" ")
        : t("build.saved-desc")
    );
  } catch (error) {
    setBusy(false, t("build.save-failed"), error.message, true);
  }
}

async function generateProject() {
  setGenerationLock(true);
  setBusy(true, t("build.generating"), t("build.generating-desc"));
  elements.buildLog.textContent = t("build.generator-running");
  try {
    const result = await request("/api/generate", {
      method: "POST",
      body: JSON.stringify(project)
    });
    if (exactPreviewTimer !== null) {
      window.clearTimeout(exactPreviewTimer);
      exactPreviewTimer = null;
    }
    exactPreviewSyncRequested = false;
    exactPreviewDirty = false;
    exactPreviewReady = true;
    exactPreviewError = "";
    exactPreviewAssetBaseUrl = result.assetBaseUrl;
    exactInformationPreviewUrl = result.informationPreviewUrl;
    exactPreviewAssetVersion = Date.now();
    elements.buildLog.textContent = result.output || t("build.done");
    elements.generatedLinks.hidden = false;
    const sources = result.generatedSources;
    const buildPlanMessage = result.buildPlan
      ? t(`build.plan.${result.buildPlan.mode}`)
      : null;
    const buildDuration = Number.isFinite(result.buildElapsedMs)
      ? t("build.elapsed.seconds", { seconds: (result.buildElapsedMs / 1000).toFixed(1) })
      : "";
    setBusy(
      false,
      t("build.done"),
      (buildPlanMessage ?? (sources
        ? t("build.sources-count", { png: sources.png, mks: sources.mks, vtex: sources.vtex, vpcf: sources.vpcf })
        : t("build.sources-glyph", { count: result.glyphCount }))) + buildDuration
    );
    renderPreview();
  } catch (error) {
    elements.buildLog.textContent = error.message;
    elements.buildOutput.open = true;
    setBusy(false, t("build.failed"), t("build.failed-desc"), true);
  } finally {
    setGenerationLock(false);
  }
}

function downloadProject() {
  const content = `${JSON.stringify(project, null, 2)}\n`;
  const url = URL.createObjectURL(new Blob([content], { type: "application/json" }));
  const anchor = document.createElement("a");
  anchor.href = url;
  anchor.download = "menu_studio_project.json";
  anchor.click();
  URL.revokeObjectURL(url);
}

function move(array, index, direction) {
  const target = index + direction;
  if (target < 0 || target >= array.length) {
    return;
  }
  [array[index], array[target]] = [array[target], array[index]];
}

function handleAction(action, pathText, rowIndexText, valueText) {
  const path = parseOptionPath(pathText);
  const index = action.includes("row")
    ? Number(rowIndexText)
    : path[path.length - 1];
  const siblingOptions = path.length > 0 ? optionsAtPath(path.slice(0, -1)) : [];
  let generatedResourcesChanged = false;
  switch (action) {
    case "move-option-up":
      move(siblingOptions, index, -1);
      generatedResourcesChanged = true;
      break;
    case "move-option-down":
      move(siblingOptions, index, 1);
      generatedResourcesChanged = true;
      break;
    case "remove-option":
      if (siblingOptions.length > 1 || path.length > 1) {
        siblingOptions.splice(index, 1);
        generatedResourcesChanged = true;
      }
      break;
    case "add-child-option": {
      const parent = optionAtPath(path);
      if (parent) {
        parent.children ??= [];
        parent.children.push(newInteractiveOption(flattenInteractiveOptions().length + 1));
        generatedResourcesChanged = true;
      }
      break;
    }
    case "move-row-up":
      move(project.information.rows, index, -1);
      activeInformationRow = Math.max(0, index - 1);
      generatedResourcesChanged = true;
      break;
    case "move-row-down":
      move(project.information.rows, index, 1);
      activeInformationRow = Math.min(project.information.rows.length - 1, index + 1);
      generatedResourcesChanged = true;
      break;
    case "remove-row":
      if (project.information.rows.length > 1) {
        project.information.rows.splice(index, 1);
        activeInformationRow = Math.min(index, project.information.rows.length - 1);
        generatedResourcesChanged = true;
      }
      break;
    case "match-value-font-size":
      project.information.valueFontSize = Number(valueText);
      generatedResourcesChanged = true;
      break;
    case "refresh-exact-preview":
      scheduleExactPreviewSync(0);
      renderPreview();
      renderMeta();
      return;
    case "toggle-info-fullscreen":
      toggleInfoFullscreen();
      return;
    case "reset-color":
      if (valueText) {
        writePath(valueText, "");
        // Reset the color input visual to placeholder gray
        const colorInput = document.getElementById(`field-${valueText}`);
        if (colorInput) colorInput.value = "#808080";
        generatedResourcesChanged = true;
      }
      break;
    case "reopen-exact-preview":
      previewMenuOpen = true;
      lastActivatedAction = "";
      previewMenuPath = [];
      pageIndex = 0;
      previewHoverTarget = 0;
      previewCursorX = globalThis.MenuPreviewModel?.constants.canvasHalf ?? 512;
      previewCursorY =
        globalThis.MenuPreviewModel?.constants.firstRowCenterY ?? 301;
      break;
    default:
      return;
  }
  if (generatedResourcesChanged) {
    scheduleExactPreviewSync();
  }
  renderAll();
}

function clamp(value, minimum, maximum) {
  return Math.min(maximum, Math.max(minimum, value));
}

function updateExactPreviewPointer(event, frame) {
  const model = globalThis.MenuPreviewModel;
  if (!model || !previewMenuOpen || !exactPreviewReady) {
    return;
  }
  const { constants } = model;
  const bounds = frame.getBoundingClientRect();
  const rawX =
    ((event.clientX - bounds.left) / bounds.width) * constants.canvasSize;
  const rawY =
    ((event.clientY - bounds.top) / bounds.height) * constants.canvasSize;
  const horizontalLimit = constants.cursorXLimit * constants.canvasHalf;
  previewCursorX = clamp(
    rawX,
    constants.canvasHalf - horizontalLimit,
    constants.canvasHalf + horizontalLimit
  );
  previewCursorY = clamp(
    rawY,
    constants.firstRowCenterY + (constants.cursorRowMin * constants.rowSpacing),
    constants.firstRowCenterY + (constants.cursorRowMax * constants.rowSpacing)
  );
  previewHoverTarget = model.hitTest(
    previewCursorX,
    previewCursorY,
    pageIndex,
    interactivePageCount(),
    interactivePageItems().map((item) => item !== null)
  );
  renderPreview();
}

function activateExactPreviewTarget() {
  if (!previewMenuOpen || previewHoverTarget < 0) {
    return;
  }
  if (previewHoverTarget === 6) {
    if (pageIndex > 0) {
      pageIndex -= 1;
    } else if (previewMenuPath.length > 0) {
      const childIndex = previewMenuPath[previewMenuPath.length - 1];
      previewMenuPath = previewMenuPath.slice(0, -1);
      pageIndex = Math.floor(childIndex / 6);
    }
    renderPreview();
    return;
  }
  if (previewHoverTarget === 7) {
    pageIndex = Math.min(interactivePageCount() - 1, pageIndex + 1);
    renderPreview();
    return;
  }
  if (previewHoverTarget === 8) {
    previewMenuOpen = false;
    lastActivatedAction = "";
    renderPreview();
    return;
  }

  const option = interactivePageItems()[previewHoverTarget];
  if (!option) {
    return;
  }
  if ((option.children?.length ?? 0) > 0) {
    previewMenuPath = [...previewMenuPath, (pageIndex * 6) + previewHoverTarget];
    pageIndex = 0;
    previewHoverTarget = 0;
    renderPreview();
    return;
  }
  lastActivatedAction = option.id;
  previewMenuOpen = false;
  renderPreview();
}

document.addEventListener("pointermove", (event) => {
  const target = event.target;
  if (!(target instanceof Element)) {
    return;
  }
  const frame = target.closest("[data-exact-menu-frame]");
  if (frame) {
    updateExactPreviewPointer(event, frame);
  }
});

function updateInfoFullscreenOverlay(x, y, scale, srcUrl) {
  const fs = document.getElementById("info-fullscreen-overlay");
  if (!fs) return;
  const img = fs.querySelector("img");
  if (!img) return;
  const imgPct = Math.min(45, 32.5 * scale / 0.45);
  img.src = srcUrl;
  img.style.width = imgPct + "vw";
  img.style.height = imgPct + "vh";
  img.style.left = (50 + x * 25) + "vw";
  img.style.top = (50 - y * 50) + "vh";
}

function createInfoFullscreenOverlay() {
  if (document.getElementById("info-fullscreen-overlay")) return;
  const fs = document.createElement("div");
  fs.id = "info-fullscreen-overlay";
  fs.hidden = true;
  fs.innerHTML = `<div style="position:fixed;inset:0;background:rgba(0,0,0,0.85);z-index:9999;
    cursor:pointer;display:flex;align-items:center;justify-content:center">
    <img style="position:fixed;object-fit:contain;pointer-events:none;
      transform:translate(-50%,-50%);z-index:10000" src="">
    <span style="position:fixed;top:16px;right:24px;color:#888;font-size:14px;z-index:10001;
      pointer-events:none">${escapeHtml(t("preview.fullscreen-close"))}</span>
  </div>`;
  fs.addEventListener("click", () => { fs.hidden = true; });
  document.body.appendChild(fs);
}

function toggleInfoFullscreen() {
  const fs = document.getElementById("info-fullscreen-overlay");
  if (fs) { fs.hidden = !fs.hidden; }
}

document.addEventListener("keydown", (event) => {
  if (event.key === "Escape") {
    const fs = document.getElementById("info-fullscreen-overlay");
    if (fs && !fs.hidden) { fs.hidden = true; }
  }
});

document.addEventListener("pointerdown", (event) => {
  if (event.button !== 0) {
    return;
  }
  const target = event.target;
  if (!(target instanceof Element) || target.closest("button")) {
    return;
  }
  const frame = target.closest("[data-exact-menu-frame]");
  if (!frame) {
    return;
  }
  event.preventDefault();
  updateExactPreviewPointer(event, frame);
  activateExactPreviewTarget();
});

document.addEventListener("input", (event) => {
  const target = event.target;
  if (!(target instanceof HTMLInputElement ||
        target instanceof HTMLTextAreaElement ||
        target instanceof HTMLSelectElement)) {
    return;
  }
  let generatedResourcesChanged = false;
  if (target.dataset.bind) {
    const value = target.type === "number" || target.type === "range"
      ? Number(target.value)
      : target.value;
    writePath(target.dataset.bind, value);
    const opacityOutput = document.querySelector(
      `[data-opacity-output="${target.dataset.bind}"]`
    );
    if (opacityOutput) {
      opacityOutput.textContent = `${Math.round(value * 100)}%`;
    }
    if (target.dataset.bind === "information.valueFontSize") {
      const valueFontOutput = document.querySelector("[data-value-font-output]");
      if (valueFontOutput) {
        valueFontOutput.textContent = `${Math.round(value)} px`;
      }
      const labelSize = Math.round(value / 1.625);
      project.information.rows.forEach((row) => { row.labelFontSize = labelSize; });
    }
    if (target.type === "range") {
      const output = target.parentElement?.querySelector("output");
      if (output) { output.textContent = Number(value).toFixed(2); }
    }
    generatedResourcesChanged =
      target.dataset.bind.startsWith("interactive.") ||
      target.dataset.bind.startsWith("information.");
  } else if (target.dataset.optionPath !== undefined) {
    const option = optionAtPath(parseOptionPath(target.dataset.optionPath));
    if (option) {
      option[target.dataset.optionKey] = target.value;
      generatedResourcesChanged = true;
    }
  } else if (target.dataset.rowIndex !== undefined) {
    const row = project.information.rows[Number(target.dataset.rowIndex)];
    row[target.dataset.rowKey] =
      target.type === "number" ? Number(target.value) : target.value;
    generatedResourcesChanged = true;
  } else {
    return;
  }
  if (generatedResourcesChanged) {
    scheduleExactPreviewSync();
  }
  renderPreview();
  renderMeta();
});

document.addEventListener("change", (event) => {
  const target = event.target;
  if (!(target instanceof HTMLSelectElement)) {
    return;
  }
  if (target.dataset.bind) {
    writePath(target.dataset.bind, target.value);
    if (target.dataset.bind === "information.positionPreset" && target.value !== "Custom") {
      const preset = informationPositionPresets[target.value];
      if (preset) {
        project.information.layoutX = preset.x;
        project.information.layoutY = preset.y;
        project.information.layoutScale = preset.scale;
      }
    }
    scheduleExactPreviewSync();
  } else if (target.dataset.rowIndex !== undefined) {
    const row = project.information.rows[Number(target.dataset.rowIndex)];
    row[target.dataset.rowKey] = target.value;
    scheduleExactPreviewSync();
  } else {
    return;
  }
  renderAll();
});

document.addEventListener("click", (event) => {
  const summary = event.target.closest("[data-row-summary]");
  if (summary) {
    activeInformationRow = Number(summary.dataset.rowSummary);
  }
  const button = event.target.closest("button");
  if (!button) {
    return;
  }
  if (button.dataset.view) {
    project.activeView = button.dataset.view;
    pageIndex = 0;
    previewMenuPath = [];
    renderAll();
    return;
  }
  if (button.dataset.action) {
    handleAction(
      button.dataset.action,
      button.dataset.path,
      button.dataset.index,
      button.dataset.value
    );
  }
});

elements.addContent.addEventListener("click", () => {
  if (project.activeView === "interactive") {
    project.interactive.options.push(newInteractiveOption(flattenInteractiveOptions().length + 1));
    scheduleExactPreviewSync();
  } else {
    const index = project.information.rows.length + 1;
    project.information.rows.push({
      id: `custom_${index}`,
      label: t("default.row.custom", { index }),
      source: "custom",
      dataKind: "text",
      sample: t("default.sample"),
      labelFontSize: 24,
      labelAlignment: "Left",
      maxCharacters: 7,
      alignment: "Left",
      extraGlyphs: "",
      refreshMode: "Push",
      updateIntervalMs: 1000
    });
    scheduleExactPreviewSync();
  }
  renderAll();
});

elements.save.addEventListener("click", saveProject);
elements.generate.addEventListener("click", generateProject);
elements.exportProject.addEventListener("click", downloadProject);
elements.importProject.addEventListener("change", async () => {
  const [file] = elements.importProject.files;
  if (!file) {
    return;
  }
  try {
    const imported = JSON.parse(await file.text());
    await request("/api/save", {
      method: "POST",
      body: JSON.stringify(imported)
    });
    const loaded = await request("/api/project");
    project = loaded.project;
    previewMenuPath = [];
    pageIndex = 0;
    exactPreviewReady = loaded.previewReady === true;
    exactPreviewDirty = !exactPreviewReady;
    exactPreviewError = "";
    exactPreviewAssetVersion = Date.now();
    renderAll();
    if (!exactPreviewReady) {
      scheduleExactPreviewSync(0);
    }
    setBusy(false, t("project.imported"), file.name);
  } catch (error) {
    setBusy(false, t("project.import-failed"), error.message, true);
  } finally {
    elements.importProject.value = "";
  }
});

// ---- Locale toggle ----
function updateLocaleButton() {
  if (!elements.toggleLocale) return;
  const current = getLocale();
  elements.toggleLocale.textContent = current === "zh" ? "🌐 EN" : "🌐 中文";
  elements.toggleLocale.title = current === "zh" ? "Switch to English" : "切换到中文";
}

if (elements.toggleLocale) {
  elements.toggleLocale.addEventListener("click", () => {
    toggleLocale();
    updateLocaleButton();
    initDomI18n(document);
    renderAll();
    updateInfoFullscreenOverlay(
      project.information.layoutX ?? 0,
      project.information.layoutY ?? 0,
      project.information.layoutScale ?? 0.45,
      `${exactInformationPreviewUrl}?v=${exactPreviewAssetVersion}`
    );
  });
}

try {
  updateLocaleButton();
  const result = await request("/api/project");
  project = result.project;
  exactPreviewReady = result.previewReady === true;
  exactPreviewDirty = !exactPreviewReady;
  renderAll();
  createInfoFullscreenOverlay();
  if (!exactPreviewReady) {
    scheduleExactPreviewSync(0);
  }
  if (result.warnings.length > 0) {
    setBusy(false, t("project.loaded"), result.warnings.join(" "));
  }
} catch (error) {
  setBusy(false, t("project.init-failed"), error.message, true);
  elements.properties.innerHTML = `<p>${escapeHtml(error.message)}</p>`;
}
