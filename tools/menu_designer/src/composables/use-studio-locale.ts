import { computed, ref } from "vue";
import { getLocale, setLocale, t, type StudioLocale } from "../../i18n.mjs";

const locale = ref<StudioLocale>(getLocale());
if (typeof document !== "undefined") {
  document.documentElement.lang = locale.value === "zh" ? "zh-CN" : "en";
}

function translate(key: string, params?: Record<string, unknown>): string {
  locale.value;
  return t(key, params);
}

export function useStudioLocale() {
  const isChinese = computed(() => locale.value === "zh");

  function changeLocale(nextLocale: StudioLocale) {
    setLocale(nextLocale);
    locale.value = nextLocale;
    document.documentElement.lang = nextLocale === "zh" ? "zh-CN" : "en";
  }

  function toggle() {
    changeLocale(locale.value === "zh" ? "en" : "zh");
  }

  return {
    locale,
    isChinese,
    t: translate,
    changeLocale,
    toggle
  };
}
