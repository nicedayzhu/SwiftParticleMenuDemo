// i18n module for Swift Particle Menu Studio.
// Supports zh (Chinese) and en (English). Detects browser locale on first load,
// persists selection to localStorage.

const STORAGE_KEY = "menu-studio-locale";
const SUPPORTED = ["zh", "en"];

function detectLocale() {
  try {
    const stored = localStorage.getItem(STORAGE_KEY);
    if (stored && SUPPORTED.includes(stored)) return stored;
  } catch { /* localStorage unavailable */ }
  try {
    const nav = (typeof navigator !== "undefined" && navigator.language) || "";
    if (nav.startsWith("zh")) return "zh";
    if (nav.startsWith("en")) return "en";
  } catch { /* navigator unavailable */ }
  return "zh";
}

let _locale = detectLocale();

export function getLocale() {
  return _locale;
}

export function setLocale(locale) {
  if (!SUPPORTED.includes(locale)) return;
  _locale = locale;
  try { localStorage.setItem(STORAGE_KEY, locale); } catch { /* ignore */ }
}

export function toggleLocale() {
  setLocale(_locale === "zh" ? "en" : "zh");
  return _locale;
}

// ---- Translation dictionary ----
const DICT = {
  // ==================== index.html ====================
  "locale.switch":             { zh: "切换到英文",                        en: "Switch to Chinese" },
  "app.subtitle":              { zh: "菜单与 HUD 设计器",                en: "Menu & HUD Designer" },
  "ui.project-name":           { zh: "项目名称",                          en: "Project Name" },
  "ui.project-overview":       { zh: "项目概览",                          en: "Project Overview" },
  "ui.workspace":              { zh: "设计工作区",                        en: "Design Workspace" },
  "ui.appearance":             { zh: "属性检查器",                        en: "Inspector" },
  "ui.menu-structure":         { zh: "菜单结构",                          en: "Menu Structure" },
  "ui.selected-item":          { zh: "选中项设置",                        en: "Selected Item" },
  "ui.info-rows":              { zh: "信息行",                            en: "Information Rows" },
  "ui.row-settings":           { zh: "信息行设置",                        en: "Row Settings" },
  "ui.command":                { zh: "聊天命令",                          en: "Chat Command" },
  "ui.enabled":                { zh: "启用",                              en: "Enabled" },
  "ui.close-glyph":            { zh: "关闭字符",                          en: "Close Glyph" },
  "ui.option-accent":          { zh: "独立强调色",                        en: "Item Accent" },
  "ui.glyph-spacing":          { zh: "粒子字符间距",                      en: "Particle Character Spacing" },
  "ui.label-alignment":        { zh: "标签对齐",                          en: "Label Alignment" },
  "ui.no-selection":          { zh: "请从结构树中选择一项进行编辑。",    en: "Select an item from the tree to edit it." },
  "ui.add-root":              { zh: "新增一级项",                        en: "Add Root Item" },
  "ui.add-child":             { zh: "新增子项",                          en: "Add Child" },
  "ui.move-up":               { zh: "上移",                              en: "Move Up" },
  "ui.move-down":             { zh: "下移",                              en: "Move Down" },
  "ui.remove":                { zh: "删除",                              en: "Delete" },
  "ui.real-output":           { zh: "真实生成资源",                      en: "Generated Assets" },
  "ui.preview-ready":         { zh: "资源已同步",                        en: "Assets Synced" },
  "ui.preview-dirty":         { zh: "等待刷新",                          en: "Refresh Queued" },
  "ui.preview-syncing":       { zh: "正在生成",                          en: "Generating" },
  "ui.preview-error":         { zh: "刷新失败",                          en: "Refresh Failed" },
  "ui.refresh-preview":       { zh: "刷新真实预览",                      en: "Refresh Preview" },
  "ui.retry":                 { zh: "重试",                              en: "Retry" },
  "ui.fullscreen":            { zh: "全屏查看",                          en: "Fullscreen" },
  "ui.reopen":                { zh: "重新打开菜单",                      en: "Reopen Menu" },
  "ui.build-log":             { zh: "构建日志",                          en: "Build Log" },
  "ui.output-files":          { zh: "生成产物",                          en: "Generated Files" },
  "ui.open-preview":          { zh: "独立预览",                          en: "Standalone Preview" },
  "ui.menu-stub":             { zh: "菜单 Action Stub",                  en: "Menu Action Stub" },
  "ui.text-stub":             { zh: "动态文字 Stub",                     en: "Text Binding Stub" },
  "ui.errors":                { zh: "错误",                              en: "Errors" },
  "ui.warnings":              { zh: "警告",                              en: "Warnings" },
  "ui.actions-unit":          { zh: "项",                                en: "actions" },
  "ui.pages-unit":            { zh: "页",                                en: "pages" },
  "ui.rows-unit":             { zh: "行",                                en: "rows" },
  "ui.segments-unit":         { zh: "段",                                en: "segments" },
  "ui.glyphs-unit":           { zh: "字形",                              en: "glyphs" },
  "ui.import-success":        { zh: "项目已导入",                        en: "Project imported" },
  "ui.operation-failed":      { zh: "操作失败",                          en: "Operation failed" },
  "ui.unsaved-hint":          { zh: "编辑会自动刷新预览；保存后写入项目源文件。", en: "Edits refresh the preview automatically; Save writes the project source file." },
  "action.import":             { zh: "导入项目",                          en: "Import Project" },
  "action.export":             { zh: "导出项目",                          en: "Export Project" },
  "action.save":               { zh: "保存设计",                          en: "Save Design" },
  "action.generate":           { zh: "生成工程",                          en: "Generate Project" },
  "nav.type":                  { zh: "界面类型",                          en: "View Type" },
  "tab.interactive":           { zh: "交互菜单",                          en: "Interactive Menu" },
  "tab.interactive.desc":      { zh: "层级、分页与选择行为",              en: "Hierarchy, pagination & selection" },
  "tab.information":           { zh: "信息面板",                          en: "Information Panel" },
  "tab.information.desc":      { zh: "实时字段与动态文字",                en: "Live fields & dynamic text" },

  "panel.design":              { zh: "设计",                              en: "Design" },
  "panel.appearance":          { zh: "外观与布局",                        en: "Appearance & Layout" },
  "panel.live-preview":        { zh: "实时预览",                          en: "Live Preview" },
  "panel.in-game":             { zh: "游戏内效果",                        en: "In-Game Preview" },
  "panel.asset-output":        { zh: "真实资源输出",                      en: "Real asset output" },
  "panel.content":             { zh: "内容",                              en: "Content" },
  "panel.content-data":        { zh: "内容与数据",                        en: "Content & Data" },
  "panel.add-content":         { zh: "增加内容",                          en: "Add Content" },

  "footer.ready":              { zh: "设计器已就绪",                      en: "Designer Ready" },
  "footer.ready-hint":         { zh: "修改内容后保存，确认效果后生成工程。", en: "Save changes, verify the preview, then generate the project." },
  "footer.preview-link":       { zh: "打开独立真实图层预览",              en: "Open independent layer preview" },
  "footer.stub-interactive":   { zh: "交互 handle stub",                  en: "Interactive handle stub" },
  "footer.stub-dynamic":       { zh: "动态文字 stub",                     en: "Dynamic text stub" },

  "pipeline.generate":         { zh: "生成工程",                          en: "Generate Project" },
  "pipeline.sources":          { zh: "PNG · MKS · VTEX · VPCF 源",       en: "PNG · MKS · VTEX · VPCF sources" },
  "pipeline.deploy":           { zh: "部署编译",                          en: "Deploy & Compile" },
  "pipeline.compiler":         { zh: "ResourceCompiler · *_c",            en: "ResourceCompiler · *_c" },

  "build.output":              { zh: "构建输出",                          en: "Build Output" },
  "build.not-run":             { zh: "尚未运行生成器。",                  en: "Generator has not run yet." },

  "gen.title":                 { zh: "正在生成工程",                      en: "Generating Project" },
  "gen.preparing":             { zh: "正在准备生成任务…",                 en: "Preparing generation tasks…" },
  "gen.step0":                 { zh: "校验设计",                          en: "Validate Design" },
  "gen.step1":                 { zh: "输出定义",                          en: "Export Definitions" },
  "gen.step2":                 { zh: "生成资源",                          en: "Generate Assets" },
  "gen.elapsed":               { zh: "已用时",                            en: "Elapsed" },
  "gen.elapsed.unit":          { zh: "秒",                                en: "s" },
  "gen.note":                  { zh: "生成期间已锁定编辑，完成前请勿关闭此页面。", en: "Editing is locked during generation. Do not close this page until complete." },

  // ==================== Studio UI - labels ====================
  "source.player_speed":       { zh: "玩家实时速度",                      en: "Player Speed" },
  "source.player_name":        { zh: "玩家名称",                          en: "Player Name" },
  "source.steamid64":          { zh: "SteamID64",                         en: "SteamID64" },
  "source.literal":            { zh: "固定值",                            en: "Literal" },
  "source.custom":             { zh: "插件自定义",                        en: "Plugin Custom" },

  "refresh.Once":              { zh: "打开时读取一次",                    en: "Read Once on Open" },
  "refresh.Poll":              { zh: "按间隔轮询",                        en: "Poll by Interval" },
  "refresh.Push":              { zh: "仅命令 / 插件推送",                en: "Command / Plugin Push Only" },

  "group.static-text":         { zh: "固定文案",                          en: "Static Text" },
  "field.menu-title":          { zh: "菜单标题",                          en: "Menu Title" },
  "field.eyebrow":             { zh: "顶部标签",                          en: "Eyebrow" },
  "field.footer":              { zh: "底部品牌",                          en: "Footer Brand" },
  "field.hint":                { zh: "操作提示",                          en: "Hint" },
  "group.auto-style":          { zh: "自动样式",                          en: "Auto Style" },
  "field.theme":               { zh: "视觉主题",                          en: "Theme" },
  "hint.theme":                { zh: "布局、行高、分页和粒子结构由工具自动处理。", en: "Layout, row height, pagination and particle structure are handled automatically." },
  "field.panel-bg-opacity":    { zh: "面板背景不透明度",                  en: "Panel Background Opacity" },
  "hint.panel-bg-opacity":     { zh: "0%=完全透明背景；文字、图标和交互高亮保持不变。", en: "0%=fully transparent background; text, icons and interaction highlights unchanged." },
  "field.position-preset":     { zh: "默认显示位置",                      en: "Default Position" },
  "hint.position-preset":      { zh: "生成工程会输出对应的服务端 HUD 配置片段。", en: "Generation outputs the corresponding server-side HUD config snippet." },

  "group.panel-content":       { zh: "面板内容",                          en: "Panel Content" },
  "field.panel-title":         { zh: "面板标题",                          en: "Panel Title" },
  "field.subtitle":            { zh: "说明文字",                          en: "Subtitle" },
  "field.panel-footer":        { zh: "底部说明",                          en: "Footer Text" },
  "group.style":               { zh: "样式",                              en: "Style" },
  "field.backdrop-opacity":    { zh: "光晕衬底",                          en: "Backdrop Opacity" },
  "field.font-size-unified":   { zh: "统一字号",                          en: "Unified Font Size" },
  "hint.font-size-unified":    { zh: "同时控制标签和动态字形",            en: "Controls both labels and dynamic glyphs" },
  "field.font-family":         { zh: "中文字体",                          en: "Chinese Font" },
  "group.position":            { zh: "位置",                              en: "Position" },
  "field.default-position":    { zh: "默认位置",                          en: "Default Position" },
  "field.scale":               { zh: "缩放",                              en: "Scale" },
  "group.glyph":               { zh: "字形",                              en: "Glyphs" },
  "field.character-set":       { zh: "字符包",                            en: "Character Set" },
  "hint.glyph-spacing":        { zh: "决定动态文字在游戏内的逐字符排布；数值越大，字符越疏。中英混排建议从 0.75 开始，真实预览与生成工程使用同一数值。", en: "Controls per-character layout for dynamic text in game. Higher values spread characters farther apart. Start at 0.75 for mixed CJK and Latin text; the real preview and generated project use the same value." },
  "spacing.compact":           { zh: "紧凑",                              en: "Compact" },
  "spacing.compact.desc":      { zh: "适合中英混排",                      en: "For mixed CJK and Latin" },
  "spacing.standard":          { zh: "标准",                              en: "Standard" },
  "spacing.standard.desc":     { zh: "全角字符基准",                      en: "Full-width character baseline" },
  "spacing.relaxed":           { zh: "宽松",                              en: "Relaxed" },
  "spacing.relaxed.desc":      { zh: "提升短文本辨识度",                  en: "Improves short-text clarity" },
  "field.glyph-spacing-exact": { zh: "精确数值",                          en: "Exact Value" },
  "hint.glyph-spacing-exact":  { zh: "预设之外可按 0.05 微调",            en: "Fine-tune beyond presets in 0.05 steps" },

  "field.font-size-abbr":      { zh: "字号",                              en: "Size" },
  "field.color-abbr":          { zh: "颜色",                              en: "Color" },

  "button.color-default":      { zh: "恢复主题色",                        en: "Use Theme Color" },

  "field.dynamic-font-size":   { zh: "动态字形源字号",                    en: "Dynamic Glyph Source Font Size" },
  "field.dynamic-font-unit":   { zh: "px 源图",                           en: "px source" },
  "hint.dynamic-font-size":    { zh: "这是 64×64 字形源图字号，不是游戏屏幕像素；动态内容共用一套字形图集。", en: "This is the 64×64 source glyph font size, not game screen pixels; all dynamic content shares one glyph atlas." },
  "button.match-label-size":   { zh: "匹配当前标签（{size} px）",         en: "Match current label ({size} px)" },

  "field.option-title":        { zh: "显示标题",                          en: "Display Title" },
  "field.option-subtitle":     { zh: "副标题",                            en: "Subtitle" },
  "field.option-id":           { zh: "Handle ID",                         en: "Handle ID" },
  "button.add-child":          { zh: "+ 添加子菜单项",                    en: "+ Add Submenu Item" },

  "metric.actions":            { zh: " 个操作（含子菜单）",               en: " actions (incl. submenus)" },
  "metric.pages":              { zh: " 页",                                en: " pages" },
  "metric.glyphs":             { zh: "字形",                              en: "glyphs" },
  "metric.rows":               { zh: "行",                                en: "rows" },
  "metric.segments":           { zh: "个稳定文字段（至少）",              en: "stable text segments (min)" },

  "info.row-meta":             { zh: "第 {index} 行 · {segments} 段",    en: "Row {index} · {segments} segments" },
  "info.segment-short":        { zh: "段",                                en: "segments" },

  "field.row-label":           { zh: "固定行标签",                        en: "Row Label" },
  "field.row-id":              { zh: "字段 ID",                           en: "Field ID" },
  "field.row-source":          { zh: "插件数据来源",                      en: "Data Source" },
  "field.row-sample":          { zh: "预览内容",                          en: "Preview Content" },
  "hint.row-sample":           { zh: "Live Preview 中显示的内容。“固定值”会直接使用它；“插件自定义”没有返回内容时，也会用它作为默认值。", en: "Content displayed in Live Preview. \"Literal\" uses it directly; \"Plugin Custom\" falls back to it when no value is returned." },
  "field.row-kind":            { zh: "数据类型",                          en: "Data Type" },
  "kind.integer":              { zh: "整数",                              en: "Integer" },
  "kind.decimal":              { zh: "小数",                              en: "Decimal" },
  "kind.steamid64":            { zh: "SteamID64",                         en: "SteamID64" },
  "kind.text":                 { zh: "文字（使用字符包）",               en: "Text (from char set)" },
  "field.row-alignment":       { zh: "内容对齐",                          en: "Content Alignment" },
  "align.Left":                { zh: "左",                                en: "Left" },
  "align.Center":              { zh: "居中",                              en: "Center" },
  "align.Right":               { zh: "右",                                en: "Right" },
  "field.row-max":             { zh: "最大字符数",                        en: "Max Characters" },
  "field.row-refresh":         { zh: "刷新方式",                          en: "Refresh Mode" },
  "field.row-interval":        { zh: "刷新毫秒",                          en: "Update Interval (ms)" },
  "hint.row-interval.poll":    { zh: "只在间隔到期且新值与当前文字不同时写入稳定批次的控制点；不会按字创建或替换实体。", en: "Control points are written only when the interval expires and the new value differs from the current text; no per-character entity creation or replacement." },
  "hint.row-interval.once":    { zh: "面板打开时读取一次，之后不再轮询。", en: "Read once when the panel opens; no further polling." },
  "hint.row-interval.push":    { zh: "面板打开时显示预览值，之后只接受 ptext_set 或插件主动更新。", en: "Shows the preview value on open; afterwards only ptext_set or explicit plugin updates are accepted." },
  "field.row-extra-glyphs":    { zh: "字符包外的补充字符（可选）",        en: "Supplemental Glyphs (optional)" },
  "hint.extra-glyphs.subset":  { zh: "精简包只自动收录预览内容；请在这里填写运行时还可能出现的所有字符。", en: "The subset only auto-includes preview content; enter all characters that may appear at runtime here." },
  "hint.extra-glyphs.full":    { zh: "完整常用包已包含常用汉字、大小写英文、数字、中英文标点和常用符号；这里只需填写生僻字或特殊符号。", en: "The full common pack already includes common Hanzi, Latin letters, digits, Chinese/English punctuation and common symbols; enter only rare or special characters here." },
  "hint.extra-glyphs.suffix":  { zh: "没有收录的字符会显示为 ?。",        en: " Characters not included will display as ?." },

  "button.move-up":            { zh: "上移",                              en: "Move Up" },
  "button.move-down":          { zh: "下移",                              en: "Move Down" },
  "button.delete":             { zh: "删除",                              en: "Delete" },

  // ==================== Studio UI - preview ====================
  "preview.closed":            { zh: "菜单已关闭。点击“重新打开 !pmenu”继续验证。", en: "Menu closed. Click \"Reopen !pmenu\" to continue verification." },
  "preview.open-submenu":      { zh: "真实图层命中：{title} · 打开子菜单", en: "Layer hit: {title} · Open submenu" },
  "preview.activate-action":   { zh: '真实图层命中：{title} · HandleMenuAction("{id}")', en: 'Layer hit: {title} · HandleMenuAction("{id}")' },
  "preview.no-option":         { zh: "当前位置没有可用选项。",            en: "No option available at this position." },
  "preview.prev-page":         { zh: "真实图层命中：上一页 · 当前 {current}/{total}", en: "Layer hit: Previous Page · Page {current}/{total}" },
  "preview.next-page":         { zh: "真实图层命中：下一页 · 当前 {current}/{total}", en: "Layer hit: Next Page · Page {current}/{total}" },
  "preview.close-menu":        { zh: "真实图层命中：关闭菜单",            en: "Layer hit: Close Menu" },
  "preview.move-mouse":        { zh: "移动鼠标验证与游戏一致的选项、分页和关闭命中区域。", en: "Move the mouse to verify options, pagination, and close hit areas matching the game." },

  "preview.model-not-loaded":  { zh: "真实预览模型未载入",                en: "Real preview model not loaded" },
  "preview.model-retry":       { zh: "请刷新 Menu Studio 后重试。",       en: "Please refresh Menu Studio and retry." },
  "preview.syncing":           { zh: "正在生成真实粒子图层",              en: "Generating real particle layers" },
  "preview.not-ready":         { zh: "尚未生成真实粒子图层",              en: "Real particle layers not yet generated" },
  "preview.no-css-sim":        { zh: "Live Preview 只显示最终生成器产物，不再使用 CSS 模拟。", en: "Live Preview shows final generator output only; no CSS simulation." },
  "preview.generate-load":     { zh: "生成并载入",                        en: "Generate & Load" },

  "preview.activated":         { zh: "已激活 {action}",                   en: "Activated {action}" },
  "preview.menu-closed":       { zh: "菜单已关闭",                        en: "Menu Closed" },
  "preview.closed-desc":       { zh: "该状态与游戏内选中或关闭后的行为一致。", en: "This state matches in-game behavior after selection or close." },
  "preview.reopen":            { zh: "重新打开 !pmenu",                    en: "Reopen !pmenu" },

  "preview.sync-refreshing":   { zh: "正在用最终生成器刷新 PNG / VTEX / VPCF…", en: "Refreshing PNG / VTEX / VPCF with final generator…" },
  "preview.sync-dirty":        { zh: "设计已变化，等待刷新真实图层…",    en: "Design changed; waiting for real layer refresh…" },

  "preview.info-syncing":      { zh: "正在生成信息面板",                  en: "Generating Information Panel" },
  "preview.info-not-ready":    { zh: "尚未生成信息面板",                  en: "Information Panel not yet generated" },
  "preview.info-no-css":       { zh: "Live Preview 只显示最终生成器输出，不使用单独的 CSS 模拟。", en: "Live Preview shows final generator output only; no separate CSS simulation." },
  "preview.fullscreen":        { zh: "全屏预览 (Esc 关闭)",               en: "Fullscreen (Esc to close)" },
  "preview.fullscreen-close":  { zh: "点击任意位置或按 Esc 关闭",         en: "Click anywhere or press Esc to close" },

  "preview.info-sync-rows":    { zh: "正在按 rows[] 重新生成面板、图集和 VPCF…", en: "Regenerating panel, atlas and VPCF from rows[]…" },
  "preview.info-dirty":        { zh: "行设计已变化，等待刷新最终资源…",  en: "Row design changed; waiting for final resource refresh…" },

  "canvas.interactive":        { zh: "!{cmd} · {pages} 页 · 最终 PNG 图层", en: "!{cmd} · {pages} pages · Final PNG layers" },
  "canvas.information":        { zh: "!{cmd} · {rows} 行 · {segments} 个内部文字段", en: "!{cmd} · {rows} rows · {segments} internal text segments" },
  "canvas.sync-hint-int":      { zh: '正在调用与"生成工程"相同的资源生成链路；完成后自动替换为最新图层。', en: "Running the same asset pipeline as \"Generate Project\"; latest layers will replace automatically on completion." },
  "canvas.dirty-int":          { zh: "内容已变化，真实图层正在排队刷新；当前显示的是上一批已生成资源。", en: "Content changed; real layers queued for refresh. Currently showing the last generated assets." },
  "canvas.info-desc":          { zh: "这是生成器实际输出的整张信息面板；每一行可独立选择数据来源、长度、对齐和刷新频率。", en: "This is the actual information panel output by the generator; each row can independently select data source, length, alignment and refresh rate." },
  "canvas.sync-hint-info":     { zh: '正在调用与"生成工程"相同的资源链路；面板高度与每行文字段会根据 rows[] 自动生成。', en: "Running the same asset pipeline as \"Generate Project\"; panel height and per-row text segments are auto-generated from rows[]." },
  "canvas.dirty-info":         { zh: "设计已变化，当前仍显示上一批生成资源。", en: "Design changed; still showing the previous batch of generated assets." },
  "canvas.refresh-failed":     { zh: "真实图层刷新失败：{error}",         en: "Real layer refresh failed: {error}" },
  "canvas.resource-failed":    { zh: "最终资源刷新失败：{error}",         en: "Final resource refresh failed: {error}" },

  // ==================== Studio UI - build state ====================
  "build.saving":              { zh: "正在保存",                          en: "Saving" },
  "build.saving-desc":         { zh: "校验并写入 config/authoring/menu_studio_project.json…", en: "Validating and writing config/authoring/menu_studio_project.json…" },
  "build.saved":               { zh: "设计已保存",                        en: "Design Saved" },
  "build.saved-desc":          { zh: "项目模型已保存，可以继续编辑或生成工程。", en: "Project model saved. You may continue editing or generate the project." },
  "build.save-failed":         { zh: "保存失败",                          en: "Save Failed" },
  "build.generating":          { zh: "正在生成工程",                      en: "Generating Project" },
  "build.generating-desc":     { zh: "正在输出 JSON、PNG、VTEX/VPCF 源和 handle stub…", en: "Exporting JSON, PNG, VTEX/VPCF sources and handle stub…" },
  "build.generator-running":   { zh: "生成器运行中…",                    en: "Generator running…" },
  "build.done":                { zh: "工程生成完成",                      en: "Generation Complete" },
  "build.failed":              { zh: "生成失败",                          en: "Generation Failed" },
  "build.failed-desc":         { zh: "请展开构建输出查看具体错误。",      en: "Please expand build output for details." },

  "build.gen-step-validate":   { zh: "正在校验设计并安排生成任务…",      en: "Validating design and scheduling generation tasks…" },
  "build.gen-step-definitions":{ zh: "正在输出菜单定义与运行时绑定…",    en: "Exporting menu definitions and runtime bindings…" },
  "build.gen-step-assets":     { zh: "正在生成 PNG、MKS、VTEX 与 VPCF 源资源…", en: "Generating PNG, MKS, VTEX and VPCF source assets…" },

  "build.plan.Full":           { zh: "菜单与信息面板资源均已重建",        en: "Menu and information panel resources fully rebuilt" },
  "build.plan.MenuOnly":       { zh: "仅重建了菜单资源；已复用动态字库",  en: "Menu resources rebuilt; dynamic glyph bank reused" },
  "build.plan.InformationOnly":{ zh: "仅重建了信息面板与动态字库资源",    en: "Information panel and dynamic glyph bank resources rebuilt" },
  "build.plan.DefinitionsOnly":{ zh: "定义未变化；已跳过资源重建",        en: "Definitions unchanged; resource rebuild skipped" },

  "build.sources-count":       { zh: "已生成 {png} PNG、{mks} MKS、{vtex} VTEX、{vpcf} VPCF 源；游戏用 *_c 仍需部署编译。", en: "Generated {png} PNG, {mks} MKS, {vtex} VTEX, {vpcf} VPCF sources; *_c compiled assets still need deployment." },
  "build.sources-glyph":       { zh: "已生成 {count} 个 Particle Text sequence；资源源文件已更新，游戏用 *_c 仍需部署编译。", en: "Generated {count} Particle Text sequence(s); source files updated; *_c compiled assets still need deployment." },
  "build.elapsed.seconds":     { zh: "（{seconds} 秒）",                  en: " ({seconds}s)" },

  "project.imported":          { zh: "项目已导入",                        en: "Project Imported" },
  "project.import-failed":     { zh: "导入失败",                          en: "Import Failed" },
  "project.loaded":            { zh: "项目已载入",                        en: "Project Loaded" },
  "project.init-failed":       { zh: "设计器初始化失败",                  en: "Designer Initialization Failed" },

  // ==================== Studio UI - card list ====================
  "card.submenu":              { zh: "{count} 个子项",                    en: "{count} children" },

  // ==================== designer-core.mjs - presets ====================
  "position.Center":           { zh: "居中",                              en: "Center" },
  "position.TopLeft":          { zh: "左上",                              en: "Top Left" },
  "position.TopRight":         { zh: "右上",                              en: "Top Right" },
  "position.BottomLeft":       { zh: "左下",                              en: "Bottom Left" },
  "position.BottomRight":      { zh: "右下",                              en: "Bottom Right" },
  "position.LeftCenter":       { zh: "左中",                              en: "Left Center" },
  "position.RightCenter":      { zh: "右中",                              en: "Right Center" },
  "position.Custom":           { zh: "自定义",                            en: "Custom" },

  "charset.full-common":       { zh: "完整中英文常用字符包",              en: "Full Common CJK+Latin Set" },
  "charset.full-common.desc":  { zh: "3500 常用汉字、大小写英文、数字、中英文标点和常用符号。", en: "3500 common Hanzi, Latin letters, digits, Chinese/English punctuation and common symbols." },
  "charset.latin-symbols":     { zh: "英文、数字与符号",                  en: "Latin, Digits & Symbols" },
  "charset.latin-symbols.desc":{ zh: "大小写英文、数字、中英文标点和常用符号，不包含常用汉字。", en: "Latin letters, digits, Chinese/English punctuation and common symbols; no common Hanzi." },
  "charset.project-subset":    { zh: "仅项目实际字符",                    en: "Project Characters Only" },
  "charset.project-subset.desc":{ zh: "只收录预览内容和补充字符，资源最小，但不适合任意玩家名称。", en: "Only includes preview content and supplemental characters. Smallest resource, but not suitable for arbitrary player names." },

  // ==================== designer-core.mjs - defaults ====================
  "default.row.speed":         { zh: "速度",                              en: "Speed" },
  "default.row.player_name":   { zh: "玩家名称",                          en: "Player Name" },
  "default.row.level":         { zh: "等级",                              en: "Level" },
  "default.row.custom":        { zh: "自定义信息 {index}",                en: "Custom Info {index}" },
  "default.sample":            { zh: "示例",                              en: "Sample" },
  "default.option.title":      { zh: "Option {index}",                    en: "Option {index}" },
  "default.option.subtitle":   { zh: "Describe what this action does",    en: "Describe what this action does" },
  "default.new-action":        { zh: "New action {index}",                en: "New action {index}" },
  "default.new-action-desc":   { zh: "Describe this action",              en: "Describe this action" },

  // ==================== designer-core.mjs - validation ====================
  "validate.option-too-many":  { zh: "交互菜单最多支持 384 个选项（64 页）。", en: "Interactive menu supports a maximum of 384 options (64 pages)." },
  "validate.pages-too-many":   { zh: "交互菜单树会展开为 {count} 页，超过粒子布局支持的 64 页。", en: "The interactive menu tree expands to {count} pages, exceeding the 64-page particle layout limit." },
  "validate.option-no-title":  { zh: "交互菜单第 {index} 项缺少标题。",   en: "Interactive menu item #{index} is missing a title." },
  "validate.option-id-invalid":{ zh: "操作 ID“{id}”格式无效。",          en: 'Action ID "{id}" has an invalid format.' },
  "validate.option-id-dupe":   { zh: "操作 ID“{id}”重复。",              en: 'Action ID "{id}" is duplicated.' },

  "validate.glyph-overflow":   { zh: "动态字形预计需要 {count} 个 sequence，超过字符包的 {limit} 个上限。", en: "Dynamic glyphs require an estimated {count} sequences, exceeding the character set limit of {limit}." },
  "validate.too-many-rows":    { zh: "信息面板最多支持 8 行，以保证面板仍处于 1024×1024 HUD 画布内。", en: "Information panel supports a maximum of 8 rows to stay within the 1024×1024 HUD canvas." },
  "validate.static-overflow":  { zh: "{label}“{value}”有 {count} 个字符，最多支持 {max} 个。", en: '{label} "{value}" has {count} characters; maximum is {max}.' },
  "validate.row-id-invalid":   { zh: "第 {index} 行字段 ID“{id}”格式无效。", en: 'Row #{index} field ID "{id}" has an invalid format.' },
  "validate.row-id-dupe":      { zh: "信息行字段 ID“{id}”重复。",        en: 'Information row field ID "{id}" is duplicated.' },
  "validate.sample-truncate":  { zh: "“{label}”示例有 {count} 个字符，运行时会截断为 {max} 个。", en: '"{label}" sample has {count} characters and will be truncated to {max} at runtime.' },
  "validate.subset-warn":      { zh: "“{label}”使用精简字符包，请填写运行时还可能出现的字符；未收录字符会显示为 ?。", en: '"{label}" uses the project-subset; please enter any characters that may appear at runtime. Unlisted characters will display as ?.' },
  "validate.local-id-invalid": { zh: "Handle ID“{id}”格式无效。",        en: 'Handle ID "{id}" has an invalid format.' },
  "validate.local-id-dupe":    { zh: "Handle ID“{id}”重复。",            en: 'Handle ID "{id}" is duplicated.' },
  "validate.local-row-id-invalid": { zh: "第 {index} 行字段 ID“{id}”格式无效。", en: 'Row #{index} field ID "{id}" has an invalid format.' },
  "validate.local-row-id-dupe":    { zh: "信息行字段 ID“{id}”重复。",    en: 'Information row field ID "{id}" is duplicated.' },
  "validate.local-sample-truncate":{ zh: "“{label}”示例有 {count} 个字符，运行时会截断为 {max} 个。", en: '"{label}" sample has {count} characters and will be truncated to {max} at runtime.' },
  "validate.local-subset-warn":    { zh: "“{label}”使用精简字符包，请填写运行时还可能出现的字符；未收录字符会显示为 ?。", en: '"{label}" uses project-subset; enter all possible runtime characters. Unlisted characters will display as ?.' },
  "validate.too-many-rows-8":      { zh: "信息面板最多支持 8 行。",      en: "Information panel supports a maximum of 8 rows." },
};

/**
 * Translate a key with optional parameters.
 * @param {string} key - Translation key
 * @param {Record<string,any>} [params] - Substitution params
 * @returns {string}
 */
export function t(key, params) {
  const entry = DICT[key];
  if (!entry) {
    // Fallback: return the key itself
    return applyParams(key, params);
  }
  let text = entry[_locale] ?? entry.zh ?? key;
  return applyParams(text, params);
}

function applyParams(text, params) {
  if (!params) return text;
  return text.replace(/\{(\w+)\}/g, (_, name) => {
    return name in params ? String(params[name] ?? "") : `{${name}}`;
  });
}

/**
 * Scan the DOM for [data-i18n] and [data-i18n-title] attributes
 * and replace their text content. Run once on page init.
 */
export function initDomI18n(root = document) {
  root.querySelectorAll("[data-i18n]").forEach((el) => {
    el.textContent = t(el.dataset.i18n);
  });
  root.querySelectorAll("[data-i18n-title]").forEach((el) => {
    el.title = t(el.dataset.i18nTitle);
  });
  root.querySelectorAll("[data-i18n-placeholder]").forEach((el) => {
    el.placeholder = t(el.dataset.i18nPlaceholder);
  });
  root.querySelectorAll("[data-i18n-aria-label]").forEach((el) => {
    el.setAttribute("aria-label", t(el.dataset.i18nAriaLabel));
  });
}

/**
 * Re-render all i18n-bound DOM text. Call after setLocale().
 */
export function refreshDomI18n() {
  initDomI18n(document);
}

// Auto-init DOM i18n in browser context.
if (typeof document !== "undefined") {
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", () => initDomI18n());
  } else {
    initDomI18n();
  }
}
