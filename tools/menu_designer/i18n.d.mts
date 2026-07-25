export type StudioLocale = "zh" | "en";
export function t(key: string, params?: Record<string, unknown>): string;
export function getLocale(): StudioLocale;
export function setLocale(locale: StudioLocale): void;
export function toggleLocale(): StudioLocale;
