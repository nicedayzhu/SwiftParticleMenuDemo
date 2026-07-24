import { characterSetPresets, countMenuPages, informationPositionPresets } from "./designer-core.mjs";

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

const informationSourceLabels = {
  player_speed: "玩家实时速度",
  player_name: "玩家名称",
  steamid64: "SteamID64",
  literal: "固定值",
  custom: "插件自定义"
};

const informationRefreshModeLabels = {
  Once: "打开时读取一次",
  Poll: "按间隔轮询",
  Push: "仅命令 / 插件推送"
};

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
  generationElapsed: document.getElementById("generation-elapsed")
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
      `<option value="${value}"${value === selected ? " selected" : ""}>${escapeHtml(preset.label)}</option>`)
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
        <label for="field-${path}">面板背景不透明度</label>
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
  // New-GlyphBitmap uses the global atlas font size while the preview applies
  // the packed glyph scale. This conversion makes its perceived height match
  // the active row's baked label as closely as the shared atlas permits.
  const matchingSize = Math.round(activeLabelSize / (0.36 / 0.58));
  return `
    <div class="field dynamic-font-field">
      <div class="field-label-row">
        <label for="field-information.valueFontSize">动态字形源字号</label>
        <output data-value-font-output>${Math.round(fontSize)} px 源图</output>
      </div>
      <input id="field-information.valueFontSize" type="range" min="14" max="64" step="1"
             value="${fontSize}" data-bind="information.valueFontSize">
      <div class="field-inline-action">
        <span class="field-hint">这是 64×64 字形源图字号，不是游戏屏幕像素；动态内容共用一套字形图集。</span>
        <button class="text-button" type="button" data-action="match-value-font-size" data-value="${matchingSize}">匹配当前标签（${matchingSize} px）</button>
      </div>
    </div>`;
}

function renderProperties() {
  if (project.activeView === "interactive") {
    const menu = project.interactive;
    elements.properties.innerHTML = `
      <section class="field-group">
        <p class="field-group-title">固定文案</p>
        ${field("菜单标题", "interactive.title", menu.title)}
        ${field("顶部标签", "interactive.eyebrow", menu.eyebrow)}
        ${field("底部品牌", "interactive.footer", menu.footer)}
        ${field("操作提示", "interactive.hint", menu.hint)}
      </section>
      <section class="field-group">
        <p class="field-group-title">自动样式</p>
        <div class="field">
          <label for="interactive-theme">视觉主题</label>
          <select id="interactive-theme" data-bind="interactive.theme">
            ${themeOptions(menu.theme)}
          </select>
          <span class="field-hint">布局、行高、分页和粒子结构由工具自动处理。</span>
        </div>
        ${opacitySlider("interactive.panelBackgroundOpacity", menu.panelBackgroundOpacity, "0%=完全透明背景；文字、图标和交互高亮保持不变。")}
        <div class="field">
          <label for="interactive-position">默认显示位置</label>
          <select id="interactive-position" data-bind="interactive.positionPreset">
            ${["TopLeft", "TopRight", "BottomLeft", "BottomRight", "Center", "LeftCenter", "RightCenter", "Custom"].map((value) => `<option value="${value}"${menu.positionPreset === value ? " selected" : ""}>${value}</option>`).join("")}
          </select>
          <span class="field-hint">生成工程会输出对应的服务端 HUD 配置片段。</span>
        </div>
      </section>`;
    return;
  }

  const information = project.information;
  elements.properties.innerHTML = `
    <section class="field-group">
      <p class="field-group-title">面板内容</p>
      ${field("面板标题", "information.title", information.title)}
      ${field("说明文字", "information.subtitle", information.subtitle)}
      ${field("底部说明", "information.footer", information.footer)}
    </section>
    <section class="field-group">
      <p class="field-group-title">样式</p>
      <div class="field">
        <label for="information-theme">视觉主题</label>
        <select id="information-theme" data-bind="information.theme">
          ${themeOptions(information.theme)}
        </select>
      </div>
      <div class="field opacity-field">
        <div class="field-label-row">
          <label for="field-information.backdropOpacity">光晕衬底</label>
          <output data-opacity-output="information.backdropOpacity">${Math.round((information.backdropOpacity ?? 0.55) * 100)}%</output>
        </div>
        <input id="field-information.backdropOpacity" type="range" min="0" max="1" step="0.01"
               value="${information.backdropOpacity ?? 0.55}" data-bind="information.backdropOpacity">
      </div>
      <div class="field opacity-field">
        <div class="field-label-row">
          <label for="field-information.valueFontSize">统一字号</label>
          <output data-value-font-output>${Math.round(information.valueFontSize)} px</output>
        </div>
        <input id="field-information.valueFontSize" type="range" min="14" max="64" step="1"
               value="${information.valueFontSize}" data-bind="information.valueFontSize">
        <span class="field-hint">同时控制标签和动态字形</span>
      </div>
      ${field("中文字体", "information.fontFamily", information.fontFamily)}
    </section>
    <section class="field-group">
      <p class="field-group-title">位置</p>
      <div class="field">
        <label for="information-position">默认位置</label>
        <select id="information-position" data-bind="information.positionPreset">
          ${Object.entries(informationPositionPresets).map(([value, preset]) =>
            `<option value="${value}"${information.positionPreset === value ? " selected" : ""}>${preset.label}</option>`).join("")}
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
        <label for="field-information.layoutScale">缩放</label>
        <input id="field-information.layoutScale" type="range" min="0.05" max="2" step="0.01"
               value="${information.layoutScale ?? 0.45}" data-bind="information.layoutScale">
        <output style="font-size:11px;color:var(--muted)">${(information.layoutScale ?? 0.45).toFixed(2)}</output>
      </div>
    </section>
    <section class="field-group">
      <p class="field-group-title">字形</p>
      <div class="field">
        <label for="information-character-set">字符包</label>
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
    title: `New action ${index}`,
    subtitle: "Describe this action",
    accent: "",
    children: []
  };
}

function renderInteractiveOption(option, path, index, count, depth = 0) {
  const pathText = optionPathText(path);
  const prefix = depth === 0 ? "ACTION" : `SUBMENU ${depth}`;
  return `
    <article class="list-card" style="margin-left:${depth * 18}px">
      <div class="list-card-header">
        <span class="list-index">${prefix} ${index + 1}${option.children?.length ? ` · ${option.children.length} 个子项` : ""}</span>
        <div class="list-actions">
          <button class="list-action" type="button" data-action="move-option-up" data-path="${pathText}" aria-label="上移" ${index === 0 ? "disabled" : ""}>↑</button>
          <button class="list-action" type="button" data-action="move-option-down" data-path="${pathText}" aria-label="下移" ${index === count - 1 ? "disabled" : ""}>↓</button>
          <button class="list-action" type="button" data-action="remove-option" data-path="${pathText}" aria-label="删除">×</button>
        </div>
      </div>
      <div class="field">
        <label for="option-title-${pathText}">显示标题</label>
        <input id="option-title-${pathText}" value="${escapeHtml(option.title)}" data-option-path="${pathText}" data-option-key="title">
      </div>
      <div class="field">
        <label for="option-subtitle-${pathText}">副标题</label>
        <input id="option-subtitle-${pathText}" value="${escapeHtml(option.subtitle)}" data-option-path="${pathText}" data-option-key="subtitle">
      </div>
      <div class="field">
        <label for="option-id-${pathText}">Handle ID</label>
        <input id="option-id-${pathText}" value="${escapeHtml(option.id)}" data-option-path="${pathText}" data-option-key="id">
      </div>
      <button class="button button-secondary" type="button" data-action="add-child-option" data-path="${pathText}">+ 添加子菜单项</button>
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
        <span class="metric"><strong>${options.length}</strong> 个操作（含子菜单）</span>
        <span class="metric"><strong>${totalInteractivePages()}</strong> 页</span>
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
  elements.content.innerHTML = `
    <div class="metric-row">
      <span class="metric ${validation.glyphCount > validation.glyphLimit ? "is-warning" : ""}"><strong>${validation.glyphIsEstimate ? "约 " : ""}${validation.glyphCount}</strong> / ${validation.glyphLimit} 字形</span>
      <span class="metric"><strong>${project.information.rows.length}</strong> 行</span>
      <span class="metric"><strong>${segmentCount}</strong> 个稳定文字段（至少）</span>
    </div>
    <div class="content-list">
      ${project.information.rows.map((row, index) => {
        const runeCount = Array.from(row.sample).length;
        const rowSegments = Math.ceil(row.maxCharacters / 7);
        return `
          <details class="list-card row-card${runeCount > row.maxCharacters ? " is-warning" : ""}"${index === activeInformationRow ? " open" : ""}>
            <summary class="row-card-summary" data-row-summary="${index}">
              <span><strong>${escapeHtml(row.label)}</strong><small>${informationSourceLabels[row.source]} · ${row.dataKind} · ${runeCount}/${row.maxCharacters} 字</small></span>
              <span class="row-card-meta">第 ${index + 1} 行 · ${rowSegments} 段</span>
            </summary>
            <div class="row-card-body">
            <div class="field">
              <label for="row-label-${index}">固定行标签</label>
              <input id="row-label-${index}" value="${escapeHtml(row.label)}" data-row-index="${index}" data-row-key="label">
            </div>
            <div class="field-row">
              <div class="field">
                <label for="row-id-${index}">字段 ID</label>
                <input id="row-id-${index}" value="${escapeHtml(row.id)}" data-row-index="${index}" data-row-key="id">
              </div>
              <div class="field">
                <label for="row-source-${index}">插件数据来源</label>
                <select id="row-source-${index}" data-row-index="${index}" data-row-key="source">
                  ${Object.entries(informationSourceLabels).map(([value, label]) =>
                    `<option value="${value}"${row.source === value ? " selected" : ""}>${label}</option>`).join("")}
                </select>
              </div>
            </div>
            <div class="field">
              <label for="row-sample-${index}">预览内容</label>
              <input id="row-sample-${index}" value="${escapeHtml(row.sample)}" data-row-index="${index}" data-row-key="sample">
              <span class="field-hint">Live Preview 中显示的内容。“固定值”会直接使用它；“插件自定义”没有返回内容时，也会用它作为默认值。</span>
            </div>
            <div class="field-row">
              <div class="field">
                <label for="row-kind-${index}">数据类型</label>
                <select id="row-kind-${index}" data-row-index="${index}" data-row-key="dataKind">
                  <option value="integer"${row.dataKind === "integer" ? " selected" : ""}>整数</option>
                  <option value="decimal"${row.dataKind === "decimal" ? " selected" : ""}>小数</option>
                  <option value="steamid64"${row.dataKind === "steamid64" ? " selected" : ""}>SteamID64</option>
                  <option value="text"${row.dataKind === "text" ? " selected" : ""}>文字（使用字符包）</option>
                </select>
              </div>
              <div class="field">
                <label for="row-alignment-${index}">内容对齐</label>
                <select id="row-alignment-${index}" data-row-index="${index}" data-row-key="alignment">
                  <option value="Left"${row.alignment === "Left" ? " selected" : ""}>左</option>
                  <option value="Center"${row.alignment === "Center" ? " selected" : ""}>居中</option>
                  <option value="Right"${row.alignment === "Right" ? " selected" : ""}>右</option>
                </select>
              </div>
            </div>
            <div class="field-row">
              <div class="field">
                <label for="row-max-${index}">最大字符数</label>
                <input id="row-max-${index}" type="number" min="1" max="21" value="${row.maxCharacters}" data-row-index="${index}" data-row-key="maxCharacters">
              </div>
              <div class="field">
                <label for="row-refresh-${index}">刷新方式</label>
                <select id="row-refresh-${index}" data-row-index="${index}" data-row-key="refreshMode">
                  ${Object.entries(informationRefreshModeLabels).map(([value, label]) =>
                    `<option value="${value}"${row.refreshMode === value ? " selected" : ""}>${label}</option>`).join("")}
                </select>
              </div>
            </div>
            <div class="field">
                <label for="row-interval-${index}">刷新毫秒</label>
                <input id="row-interval-${index}" type="number" min="50" max="60000" value="${row.updateIntervalMs}" data-row-index="${index}" data-row-key="updateIntervalMs"${row.refreshMode === "Poll" ? "" : " disabled"}>
                <span class="field-hint">${row.refreshMode === "Poll"
                  ? "只在间隔到期且新值与当前文字不同时写入稳定批次的控制点；不会按字创建或替换实体。"
                  : row.refreshMode === "Once"
                    ? "面板打开时读取一次，之后不再轮询。"
                    : "面板打开时显示预览值，之后只接受 ptext_set 或插件主动更新。"}</span>
            </div>
            <div class="field">
              <label for="row-glyphs-${index}">字符包外的补充字符（可选）</label>
              <input id="row-glyphs-${index}" value="${escapeHtml(row.extraGlyphs)}" data-row-index="${index}" data-row-key="extraGlyphs">
              <span class="field-hint">${
                project.information.characterSetPreset === "project-subset"
                  ? "精简包只自动收录预览内容；请在这里填写运行时还可能出现的所有字符。"
                  : "完整常用包已包含常用汉字、大小写英文、数字、中英文标点和常用符号；这里只需填写生僻字或特殊符号。"
              } 没有收录的字符会显示为 ?。</span>
            </div>
            <div class="row-card-actions">
              <button class="list-action" type="button" data-action="move-row-up" data-index="${index}" aria-label="上移" ${index === 0 ? "disabled" : ""}>上移</button>
              <button class="list-action" type="button" data-action="move-row-down" data-index="${index}" aria-label="下移" ${index === project.information.rows.length - 1 ? "disabled" : ""}>下移</button>
              <button class="list-action list-action-danger" type="button" data-action="remove-row" data-index="${index}" aria-label="删除">删除</button>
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
    return "菜单已关闭。点击“重新打开 !pmenu”继续验证。";
  }
  const pageItems = interactivePageItems();
  if (previewHoverTarget >= 0 && previewHoverTarget < 6) {
    const option = pageItems[previewHoverTarget];
    return option
      ? (option.children?.length
        ? `真实图层命中：${option.title} · 打开子菜单`
        : `真实图层命中：${option.title} · HandleMenuAction("${option.id}")`)
      : "当前位置没有可用选项。";
  }
  if (previewHoverTarget === 6) {
    return `真实图层命中：上一页 · 当前 ${pageIndex + 1}/${interactivePageCount()}`;
  }
  if (previewHoverTarget === 7) {
    return `真实图层命中：下一页 · 当前 ${pageIndex + 1}/${interactivePageCount()}`;
  }
  if (previewHoverTarget === 8) {
    return "真实图层命中：关闭菜单";
  }
  return "移动鼠标验证与游戏一致的选项、分页和关闭命中区域。";
}

function renderExactInteractivePreview() {
  const model = globalThis.MenuPreviewModel;
  if (!model) {
    elements.preview.innerHTML = `
      <div class="studio-exact-preview">
        <div class="preview-unavailable-state">
          <strong>真实预览模型未载入</strong>
          <p>请刷新 Menu Studio 后重试。</p>
        </div>
      </div>`;
    return;
  }

  if (!exactPreviewReady) {
    elements.preview.innerHTML = `
      <div class="studio-exact-preview">
        <div class="preview-unavailable-state">
          <strong>${exactPreviewSyncing ? "正在生成真实粒子图层" : "尚未生成真实粒子图层"}</strong>
          <p>${exactPreviewError
            ? escapeHtml(exactPreviewError)
            : "Live Preview 只显示最终生成器产物，不再使用 CSS 模拟。"}</p>
          ${exactPreviewSyncing
            ? ""
            : '<button class="button button-primary" type="button" data-action="refresh-exact-preview">生成并载入</button>'}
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
           aria-label="真实 Source 2 粒子菜单图层预览">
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
               <strong>${lastActivatedAction
                 ? `已激活 ${escapeHtml(lastActivatedAction)}`
                 : "菜单已关闭"}</strong>
               <p>该状态与游戏内选中或关闭后的行为一致。</p>
               <button class="button button-primary" type="button" data-action="reopen-exact-preview">重新打开 !pmenu</button>
             </div>`}
      </div>
      ${exactPreviewSyncing || exactPreviewDirty
        ? `<div class="preview-sync-state">${exactPreviewSyncing
          ? "正在用最终生成器刷新 PNG / VTEX / VPCF…"
          : "设计已变化，等待刷新真实图层…"}</div>`
        : ""}
    </div>`;
}

function renderExactInformationPreview() {
  if (!exactPreviewReady) {
    elements.preview.innerHTML = `
      <div class="studio-exact-preview">
        <div class="preview-unavailable-state">
          <strong>${exactPreviewSyncing ? "正在生成信息面板" : "尚未生成信息面板"}</strong>
          <p>${exactPreviewError
            ? escapeHtml(exactPreviewError)
            : "Live Preview 只显示最终生成器输出，不使用单独的 CSS 模拟。"}</p>
          ${exactPreviewSyncing
            ? ""
            : '<button class="button button-primary" type="button" data-action="refresh-exact-preview">生成并载入</button>'}
        </div>
      </div>`;
    return;
  }

  const layoutX = project.information.layoutX ?? 0;
  const layoutY = project.information.layoutY ?? 0;
  const layoutScale = project.information.layoutScale ?? 0.45;
  // Treat the preview container as the full screen.
  // m_flMinSize=0.45 → 45% of container. CenterOffset 1.0 → 100% of container.
  const imgPct = 45 * layoutScale / 0.45;
  const leftPct = 50 + layoutX * 100;
  const topPct = 50 - layoutY * 100;
  const srcUrl = `${exactInformationPreviewUrl}?v=${exactPreviewAssetVersion}`;
  elements.preview.innerHTML = `
    <div class="studio-exact-preview" style="overflow:visible">
      <img class="studio-information-output"
           alt="最终生成器输出的信息面板"
           src="${srcUrl}"
           style="width:${imgPct}%;height:${imgPct}%;
                  left:${leftPct}%;top:${topPct}%;
                  transform:translate(-50%,-50%)">
      <button class="info-fullscreen-btn" type="button"
              data-action="toggle-info-fullscreen"
              title="全屏预览 (Esc 关闭)"
              style="position:absolute;right:8px;top:8px;z-index:10;
                     background:rgba(0,0,0,0.6);color:#fff;border:1px solid #555;
                     border-radius:4px;padding:4px 10px;font-size:12px;cursor:pointer;">⛶ 全屏</button>
      ${exactPreviewSyncing || exactPreviewDirty
        ? `<div class="preview-sync-state">${exactPreviewSyncing
          ? "正在按 rows[] 重新生成面板、图集和 VPCF…"
          : "行设计已变化，等待刷新最终资源…"}</div>`
        : ""}
    </div>`;
  // Ensure fullscreen overlay uses current layout.
  updateInfoFullscreenOverlay(layoutX, layoutY, layoutScale, srcUrl);
  // Hide fullscreen if switching away from information tab.
  const fsOverlay = document.getElementById("info-fullscreen-overlay");
  if (fsOverlay) fsOverlay.hidden = false;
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
      `!${menu.command} · ${pageCount} 页 · 最终 PNG 图层`;
    elements.caption.textContent = exactPreviewError
      ? `真实图层刷新失败：${exactPreviewError}`
      : exactPreviewSyncing
        ? "正在调用与“生成工程”相同的资源生成链路；完成后自动替换为最新图层。"
        : exactPreviewDirty
          ? "内容已变化，真实图层正在排队刷新；当前显示的是上一批已生成资源。"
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
      `!${information.command} · ${information.rows.length} 行 · ${segmentCount} 个内部文字段`;
    elements.caption.textContent = exactPreviewError
      ? `最终资源刷新失败：${exactPreviewError}`
      : exactPreviewSyncing
        ? "正在调用与“生成工程”相同的资源链路；面板高度与每行文字段会根据 rows[] 自动生成。"
        : exactPreviewDirty
          ? "设计已变化，当前仍显示上一批生成资源。"
          : "这是生成器实际输出的整张信息面板；每一行可独立选择数据来源、长度、对齐和刷新频率。";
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
      messages.push(`Handle ID“${option.id}”格式无效。`);
      hasErrors = true;
    }
    const key = option.id.toLowerCase();
    if (ids.has(key)) {
      messages.push(`Handle ID“${option.id}”重复。`);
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
      `动态图集预计需要 ${glyphCount} 个 sequence，超过当前字符包的 ${glyphLimit} 个上限。`
    );
    hasErrors = true;
  }
  if (project.information.rows.length > 8) {
    messages.push("信息面板最多支持 8 行。");
    hasErrors = true;
  }
  const rowIds = new Set();
  project.information.rows.forEach((row, index) => {
    if (!actionIdPattern.test(row.id)) {
      messages.push(`第 ${index + 1} 行字段 ID“${row.id}”格式无效。`);
      hasErrors = true;
    }
    const key = row.id.toLowerCase();
    if (rowIds.has(key)) {
      messages.push(`信息行字段 ID“${row.id}”重复。`);
      hasErrors = true;
    }
    rowIds.add(key);
    const runeCount = Array.from(row.sample).length;
    if (runeCount > row.maxCharacters) {
      messages.push(
        `“${row.label}”示例有 ${runeCount} 个字符，运行时会截断为 ${row.maxCharacters} 个。`
      );
    }
    if (
      project.information.characterSetPreset === "project-subset" &&
      row.dataKind === "text" &&
      row.extraGlyphs.length === 0
    ) {
      messages.push(
        `“${row.label}”使用精简字符包，请填写运行时还可能出现的字符；未收录字符会显示为 ?。`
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
    "正在校验设计并安排生成任务…",
    "正在输出菜单定义与运行时绑定…",
    "正在生成 PNG、MKS、VTEX 与 VPCF 源资源…"
  ];
  elements.generationPhase.textContent = labels[stage];
  elements.generationElapsed.textContent = `已用时 ${elapsedSeconds} 秒`;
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
  const response = await fetch(path, {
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
  setBusy(true, "正在保存", "校验并写入 menu_studio_project.json…");
  try {
    const result = await request("/api/save", {
      method: "POST",
      body: JSON.stringify(project)
    });
    setBusy(
      false,
      "设计已保存",
      result.warnings.length > 0
        ? result.warnings.join(" ")
        : "项目模型已保存，可以继续编辑或生成工程。"
    );
  } catch (error) {
    setBusy(false, "保存失败", error.message, true);
  }
}

async function generateProject() {
  setGenerationLock(true);
  setBusy(true, "正在生成工程", "正在输出 JSON、PNG、VTEX/VPCF 源和 handle stub…");
  elements.buildLog.textContent = "生成器运行中…";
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
    elements.buildLog.textContent = result.output || "生成完成。";
    elements.generatedLinks.hidden = false;
    const sources = result.generatedSources;
    const buildPlanMessage = {
      Full: "菜单与信息面板资源均已重建",
      MenuOnly: "仅重建了菜单资源；已复用动态字库",
      InformationOnly: "仅重建了信息面板与动态字库资源",
      DefinitionsOnly: "定义未变化；已跳过资源重建"
    }[result.buildPlan?.mode];
    const buildDuration = Number.isFinite(result.buildElapsedMs)
      ? `（${(result.buildElapsedMs / 1000).toFixed(1)} 秒）`
      : "";
    setBusy(
      false,
      "工程生成完成",
      (buildPlanMessage ?? (sources
        ? `已生成 ${sources.png} PNG、${sources.mks} MKS、${sources.vtex} VTEX、${sources.vpcf} VPCF 源；游戏用 *_c 仍需部署编译。`
        : `已生成 ${result.glyphCount} 个 Particle Text sequence；资源源文件已更新，游戏用 *_c 仍需部署编译。`)) + buildDuration
    );
    renderPreview();
  } catch (error) {
    elements.buildLog.textContent = error.message;
    elements.buildOutput.open = true;
    setBusy(false, "生成失败", "请展开构建输出查看具体错误。", true);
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
  const imgPct = 45 * scale / 0.45;
  img.src = srcUrl;
  img.style.width = imgPct + "vw";
  img.style.height = imgPct + "vh";
  img.style.left = (50 + x * 100) + "vw";
  img.style.top = (50 - y * 100) + "vh";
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
      pointer-events:none">点击任意位置或按 Esc 关闭</span>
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
      // Auto-derive label font size to maintain visual parity with glyphs.
      const labelSize = Math.round(value / 1.625);
      project.information.rows.forEach((row) => { row.labelFontSize = labelSize; });
    }
    // Update sibling <output> for layout sliders.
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
      label: `自定义信息 ${index}`,
      source: "custom",
      dataKind: "text",
      sample: "示例",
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
    setBusy(false, "项目已导入", file.name);
  } catch (error) {
    setBusy(false, "导入失败", error.message, true);
  } finally {
    elements.importProject.value = "";
  }
});

try {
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
    setBusy(false, "项目已载入", result.warnings.join(" "));
  }
} catch (error) {
  setBusy(false, "设计器初始化失败", error.message, true);
  elements.properties.innerHTML = `<p>${escapeHtml(error.message)}</p>`;
}
