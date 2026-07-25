import type {
  MenuOption,
  StudioProject,
  StudioValidation
} from "./src/types/project";

export interface ThemePreset {
  label: string;
  accent: string;
  panelTopColor: string;
  panelBottomColor: string;
  rowBackgroundColor: string;
  backgroundTextureTint: string;
}

export interface CharacterSetPreset {
  label: string;
  description: string;
  estimatedGlyphCount: number;
  maximumSequences: number;
  glyphCorpusFiles: readonly string[];
}

export interface PositionPreset {
  label: string;
  x: number;
  y: number;
  scale: number;
}

export const themePresets: Readonly<Record<string, ThemePreset>>;
export const characterSetPresets: Readonly<Record<string, CharacterSetPreset>>;
export const informationPositionPresets: Readonly<Record<string, PositionPreset>>;
export const informationSources: readonly string[];
export const informationRefreshModes: readonly string[];
export function flattenMenuOptions(options: StudioProject["interactive"]["options"]): MenuOption[];
export function countMenuPages(options: StudioProject["interactive"]["options"]): number;
export function collectInformationGlyphs(information: StudioProject["information"]): string;
export function countRunes(value: unknown): number;
export function normalizeProject(project: unknown): StudioProject;
export function validateProject(project: unknown): StudioValidation;
export function createDefaultProject(): StudioProject;
