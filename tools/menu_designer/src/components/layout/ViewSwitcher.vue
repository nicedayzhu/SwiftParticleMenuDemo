<script setup lang="ts">
import { computed } from "vue";
import { DataAnalysis, Menu as MenuIcon } from "@element-plus/icons-vue";
import { useDesignerStore } from "../../stores/designer";
import { useStudioLocale } from "../../composables/use-studio-locale";

const designer = useDesignerStore();
const { t } = useStudioLocale();

const glyphSummary = computed(() => {
  const validation = designer.validation;
  if (!validation) return "—";
  return `${validation.glyphCount}/${validation.glyphLimit}`;
});
</script>

<template>
  <nav v-if="designer.project" class="view-switcher" :aria-label="t('nav.type')">
    <button
      class="view-switcher__item"
      :class="{ 'is-active': designer.project.activeView === 'interactive' }"
      type="button"
      @click="designer.switchView('interactive')"
    >
      <el-icon><MenuIcon /></el-icon>
      <span>
        <strong>{{ t("tab.interactive") }}</strong>
        <small>{{ t("tab.interactive.desc") }}</small>
      </span>
      <el-tag size="small" effect="plain">
        {{ designer.menuOptions.length }} / {{ designer.menuPageCount }}
      </el-tag>
    </button>

    <button
      class="view-switcher__item"
      :class="{ 'is-active': designer.project.activeView === 'information' }"
      type="button"
      @click="designer.switchView('information')"
    >
      <el-icon><DataAnalysis /></el-icon>
      <span>
        <strong>{{ t("tab.information") }}</strong>
        <small>{{ t("tab.information.desc") }}</small>
      </span>
      <el-tag size="small" effect="plain">
        {{ designer.rowCount }} / {{ glyphSummary }}
      </el-tag>
    </button>

    <div class="view-switcher__summary">
      <span>{{ t("ui.project-overview") }}</span>
      <strong>
        {{ designer.menuOptions.length }} {{ t("ui.actions-unit") }}
        · {{ designer.menuPageCount }} {{ t("ui.pages-unit") }}
        · {{ designer.rowCount }} {{ t("ui.rows-unit") }}
      </strong>
    </div>
  </nav>
</template>
