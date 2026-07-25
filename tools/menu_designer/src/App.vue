<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted } from "vue";
import { ElMessage } from "element-plus";
import zhCn from "element-plus/es/locale/lang/zh-cn";
import en from "element-plus/es/locale/lang/en";
import StudioHeader from "./components/layout/StudioHeader.vue";
import ViewSwitcher from "./components/layout/ViewSwitcher.vue";
import AppearancePanel from "./components/appearance/AppearancePanel.vue";
import ContentPanel from "./components/content/ContentPanel.vue";
import PreviewCanvas from "./components/preview/PreviewCanvas.vue";
import BuildBar from "./components/build/BuildBar.vue";
import GenerationDialog from "./components/build/GenerationDialog.vue";
import { useStudioLocale } from "./composables/use-studio-locale";
import { useDesignerStore } from "./stores/designer";
import { usePreviewStore } from "./stores/preview";

const designer = useDesignerStore();
const preview = usePreviewStore();
const { locale, t } = useStudioLocale();
const elementLocale = computed(() => locale.value === "zh" ? zhCn : en);

async function initializeStudio() {
  try {
    const result = await designer.initialize();
    preview.initialize(result.previewReady);
    preview.startAutoSync();
    if (!result.previewReady) {
      await preview.refresh();
    }
  } catch (error) {
    ElMessage.error(
      error instanceof Error ? error.message : t("ui.operation-failed")
    );
  }
}

onMounted(initializeStudio);

onBeforeUnmount(() => preview.stopAutoSync());
</script>

<template>
  <el-config-provider :locale="elementLocale">
    <div class="studio-app">
      <StudioHeader />

      <template v-if="designer.project">
        <ViewSwitcher />

        <main class="studio-workspace">
          <aside class="studio-panel studio-panel--left">
            <AppearancePanel />
          </aside>

          <section class="studio-canvas-column">
            <PreviewCanvas />
          </section>

          <aside class="studio-panel studio-panel--right">
            <ContentPanel />
          </aside>
        </main>

        <BuildBar />
        <GenerationDialog />
      </template>

      <div v-else class="studio-loading">
        <div class="studio-loading__mark">S</div>
        <el-skeleton v-if="designer.initializing" :rows="4" animated />
        <el-result
          v-else
          icon="error"
          :title="designer.buildState.title"
          :sub-title="designer.buildState.message"
        >
          <template #extra>
            <el-button type="primary" @click="initializeStudio">
              {{ t("ui.retry") }}
            </el-button>
          </template>
        </el-result>
      </div>
    </div>
  </el-config-provider>
</template>
