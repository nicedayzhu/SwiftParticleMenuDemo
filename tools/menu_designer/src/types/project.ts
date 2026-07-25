export type ActiveView = "interactive" | "information";
export type Alignment = "Left" | "Center" | "Right";
export type DataKind = "integer" | "decimal" | "steamid64" | "text";
export type InformationSource =
  | "player_speed"
  | "player_name"
  | "steamid64"
  | "literal"
  | "custom";
export type RefreshMode = "Once" | "Poll" | "Push";

export interface MenuOption {
  id: string;
  title: string;
  subtitle: string;
  accent: string;
  children: MenuOption[];
}

export interface InteractiveDesign {
  active: boolean;
  command: string;
  title: string;
  eyebrow: string;
  footer: string;
  hint: string;
  closeGlyph: string;
  theme: string;
  panelBackgroundOpacity: number;
  positionPreset: string;
  options: MenuOption[];
}

export interface InformationRow {
  id: string;
  label: string;
  source: InformationSource;
  dataKind: DataKind;
  sample: string;
  labelFontSize: number;
  labelAlignment: Alignment;
  maxCharacters: number;
  alignment: Alignment;
  extraGlyphs: string;
  refreshMode: RefreshMode;
  updateIntervalMs: number;
}

export interface InformationDesign {
  active: boolean;
  command: string;
  title: string;
  subtitle: string;
  footer: string;
  theme: string;
  panelBackgroundOpacity: number;
  backdropOpacity: number;
  titleFontSize: number;
  subtitleFontSize: number;
  footerFontSize: number;
  titleColor: string;
  subtitleColor: string;
  footerColor: string;
  positionPreset: string;
  layoutX: number;
  layoutY: number;
  layoutScale: number;
  glyphSpacingFactor: number;
  fontFamily: string;
  valueFontSize: number;
  characterSetPreset: string;
  rows: InformationRow[];
  coverageFile: string;
}

export interface StudioProject {
  $schema: string;
  version: number;
  projectName: string;
  activeView: ActiveView;
  interactive: InteractiveDesign;
  information: InformationDesign;
}

export interface StudioValidation {
  project: StudioProject;
  errors: string[];
  warnings: string[];
  menuPageCount: number;
  glyphCount: number;
  glyphLimit: number;
}

export interface GeneratedSources {
  png: number;
  mks: number;
  vtex: number;
  vmat?: number;
  vpcf: number;
  compiled: boolean;
}

export interface PreviewResourceResult {
  ok: true;
  assetBaseUrl: string;
  informationPreviewUrl: string;
  warnings?: string[];
}

export interface GenerationResult extends PreviewResourceResult {
  output?: string;
  glyphCount?: number;
  generatedSources?: GeneratedSources;
  buildElapsedMs?: number;
  buildPlan?: {
    mode: "Full" | "MenuOnly" | "InformationOnly" | "DefinitionsOnly";
    reason: string;
  };
}

export interface ProjectLoadResult {
  ok: true;
  project: StudioProject;
  previewReady: boolean;
  errors: string[];
  warnings: string[];
  menuPageCount: number;
  glyphCount: number;
  glyphLimit: number;
}
