<script setup lang="ts">
import { computed, ref } from "vue";
import {
  Check,
  Download,
  MagicStick,
  Upload
} from "@element-plus/icons-vue";
import { ElMessage } from "element-plus";
import { useDesignerStore } from "../../stores/designer";
import { usePreviewStore } from "../../stores/preview";
import { useStudioLocale } from "../../composables/use-studio-locale";

const designer = useDesignerStore();
const preview = usePreviewStore();
const { locale, t, toggle } = useStudioLocale();
const fileInput = ref<HTMLInputElement>();

const canGenerate = computed(
  () =>
    !designer.busy &&
    !preview.syncing &&
    !designer.hasErrors
);

async function save() {
  try {
    await designer.save();
    ElMessage.success(designer.buildState.title);
  } catch (error) {
    ElMessage.error(error instanceof Error ? error.message : t("ui.operation-failed"));
  }
}

async function generate() {
  try {
    const result = await designer.generate();
    if (result) {
      preview.adoptResources(result);
      ElMessage.success(designer.buildState.title);
    }
  } catch (error) {
    ElMessage.error(error instanceof Error ? error.message : t("ui.operation-failed"));
  }
}

async function importProject(event: Event) {
  const input = event.target as HTMLInputElement;
  const file = input.files?.[0];
  if (!file) return;
  try {
    const result = await designer.importProject(file);
    preview.initialize(result.previewReady);
    if (!result.previewReady) await preview.refresh();
    ElMessage.success(t("ui.import-success"));
  } catch (error) {
    ElMessage.error(error instanceof Error ? error.message : t("project.import-failed"));
  } finally {
    input.value = "";
  }
}
</script>

<template>
  <header class="studio-header">
    <div class="studio-brand">
      <div class="studio-brand__mark">S</div>
      <div class="studio-brand__copy">
        <span>SWIFTLYS2 PARTICLE UI</span>
        <strong>Menu Studio</strong>
      </div>
    </div>

    <div v-if="designer.project" class="studio-project-name">
      <span>{{ t("ui.project-name") }}</span>
      <el-input
        v-model="designer.project.projectName"
        size="small"
        maxlength="64"
      />
    </div>

    <div class="studio-header__actions">
      <el-button text @click="toggle">
        {{ locale === "zh" ? "EN" : "中文" }}
      </el-button>

      <input
        ref="fileInput"
        class="visually-hidden"
        type="file"
        accept="application/json"
        @change="importProject"
      >
      <el-button :icon="Upload" @click="fileInput?.click()">
        {{ t("action.import") }}
      </el-button>
      <el-button :icon="Download" @click="designer.exportProject">
        {{ t("action.export") }}
      </el-button>
      <el-button
        :icon="Check"
        :loading="designer.saving"
        :disabled="designer.generating"
        @click="save"
      >
        {{ t("action.save") }}
      </el-button>
      <el-button
        type="primary"
        :icon="MagicStick"
        :loading="designer.generating"
        :disabled="!canGenerate"
        @click="generate"
      >
        {{ t("action.generate") }}
      </el-button>
    </div>
  </header>
</template>
