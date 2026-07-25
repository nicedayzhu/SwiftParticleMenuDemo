<script setup lang="ts">
import { computed, ref, watch } from "vue";
import {
  ArrowDown,
  ArrowUp,
  Delete,
  Plus
} from "@element-plus/icons-vue";
import { ElMessageBox } from "element-plus";
import { countRunes } from "../../../designer-core.mjs";
import type {
  Alignment,
  DataKind,
  InformationSource,
  RefreshMode
} from "../../types/project";
import { useDesignerStore } from "../../stores/designer";
import { useStudioLocale } from "../../composables/use-studio-locale";

const designer = useDesignerStore();
const { t } = useStudioLocale();
const selectedIndex = ref(0);

const information = computed(() => designer.project?.information);
const selected = computed(
  () => information.value?.rows[selectedIndex.value] ?? null
);
const glyphRatio = computed(() => {
  const validation = designer.validation;
  return validation
    ? `${validation.glyphCount}/${validation.glyphLimit}`
    : "—";
});
const rowRuneCount = computed(() =>
  selected.value ? countRunes(selected.value.sample) : 0
);

const sources: InformationSource[] = [
  "player_speed",
  "player_name",
  "steamid64",
  "literal",
  "custom"
];
const dataKinds: DataKind[] = ["integer", "decimal", "steamid64", "text"];
const alignments: Alignment[] = ["Left", "Center", "Right"];
const refreshModes: RefreshMode[] = ["Once", "Poll", "Push"];

watch(
  () => information.value?.rows.length ?? 0,
  (length) => {
    selectedIndex.value = Math.max(
      0,
      Math.min(selectedIndex.value, length - 1)
    );
  }
);

function addRow() {
  designer.addInformationRow();
  selectedIndex.value = (information.value?.rows.length ?? 1) - 1;
}

function shift(direction: -1 | 1) {
  selectedIndex.value = designer.shiftInformationRow(
    selectedIndex.value,
    direction
  );
}

async function removeRow() {
  if (!selected.value || (information.value?.rows.length ?? 0) <= 1) return;
  try {
    await ElMessageBox.confirm(
      `${t("ui.remove")} “${selected.value.label}”?`,
      t("ui.remove"),
      { type: "warning" }
    );
  } catch {
    return;
  }
  selectedIndex.value = designer.deleteInformationRow(selectedIndex.value);
}
</script>

<template>
  <div v-if="information" class="panel-shell">
    <div class="panel-heading panel-heading--with-action">
      <div>
        <span class="panel-heading__eyebrow">{{ t("panel.content") }}</span>
        <h2>{{ t("ui.info-rows") }}</h2>
      </div>
      <el-button
        type="primary"
        size="small"
        :icon="Plus"
        :disabled="information.rows.length >= 8"
        @click="addRow"
      >
        {{ t("panel.add-content") }}
      </el-button>
    </div>

    <div class="metric-strip">
      <span>
        <strong>{{ information.rows.length }}</strong>
        {{ t("ui.rows-unit") }}
      </span>
      <span>
        <strong>{{ designer.segmentCount }}</strong>
        {{ t("ui.segments-unit") }}
      </span>
      <span
        :class="{ 'is-danger': (designer.validation?.glyphCount ?? 0) > (designer.validation?.glyphLimit ?? 0) }"
      >
        <strong>{{ glyphRatio }}</strong>
        {{ t("ui.glyphs-unit") }}
      </span>
    </div>

    <div class="content-editor content-editor--rows">
      <section class="row-list-section">
        <el-scrollbar>
          <button
            v-for="(row, index) in information.rows"
            :key="`${row.id}-${index}`"
            class="information-row-card"
            :class="{ 'is-active': selectedIndex === index }"
            type="button"
            @click="selectedIndex = index"
          >
            <span class="information-row-card__index">
              {{ String(index + 1).padStart(2, "0") }}
            </span>
            <span class="information-row-card__copy">
              <strong>{{ row.label }}</strong>
              <small>
                {{ t(`source.${row.source}`) }}
                · {{ row.dataKind }}
                · {{ countRunes(row.sample) }}/{{ row.maxCharacters }}
              </small>
            </span>
            <el-tag size="small" effect="plain">
              {{ Math.ceil(row.maxCharacters / 7) }}
            </el-tag>
          </button>
        </el-scrollbar>
      </section>

      <section class="item-editor">
        <div class="subsection-heading">
          <h3>{{ t("ui.row-settings") }}</h3>
          <div v-if="selected" class="compact-actions">
            <el-button
              circle
              size="small"
              :icon="ArrowUp"
              :disabled="selectedIndex === 0"
              @click="shift(-1)"
            />
            <el-button
              circle
              size="small"
              :icon="ArrowDown"
              :disabled="selectedIndex === information.rows.length - 1"
              @click="shift(1)"
            />
            <el-button
              circle
              size="small"
              type="danger"
              plain
              :icon="Delete"
              :disabled="information.rows.length <= 1"
              @click="removeRow"
            />
          </div>
        </div>

        <el-scrollbar v-if="selected" class="item-editor__scroll">
          <el-form label-position="top" class="inspector-form">
            <div class="form-grid form-grid--two">
              <el-form-item :label="t('field.row-label')">
                <el-input v-model="selected.label" />
              </el-form-item>
              <el-form-item :label="t('field.row-id')">
                <el-input v-model="selected.id" />
              </el-form-item>
            </div>

            <div class="form-grid form-grid--two">
              <el-form-item :label="t('field.row-source')">
                <el-select v-model="selected.source">
                  <el-option
                    v-for="source in sources"
                    :key="source"
                    :value="source"
                    :label="t(`source.${source}`)"
                  />
                </el-select>
              </el-form-item>
              <el-form-item :label="t('field.row-kind')">
                <el-select v-model="selected.dataKind">
                  <el-option
                    v-for="kind in dataKinds"
                    :key="kind"
                    :value="kind"
                    :label="t(`kind.${kind}`)"
                  />
                </el-select>
              </el-form-item>
            </div>

            <el-form-item :label="t('field.row-sample')">
              <el-input v-model="selected.sample">
                <template #suffix>
                  {{ rowRuneCount }}/{{ selected.maxCharacters }}
                </template>
              </el-input>
            </el-form-item>

            <div class="form-grid form-grid--two">
              <el-form-item :label="t('field.row-max')">
                <el-input-number
                  v-model="selected.maxCharacters"
                  :min="1"
                  :max="21"
                  controls-position="right"
                />
              </el-form-item>
              <el-form-item :label="t('field.row-alignment')">
                <el-select v-model="selected.alignment">
                  <el-option
                    v-for="alignment in alignments"
                    :key="alignment"
                    :value="alignment"
                    :label="t(`align.${alignment}`)"
                  />
                </el-select>
              </el-form-item>
            </div>

            <div class="form-grid form-grid--two">
              <el-form-item :label="t('ui.label-alignment')">
                <el-select v-model="selected.labelAlignment">
                  <el-option
                    v-for="alignment in alignments"
                    :key="alignment"
                    :value="alignment"
                    :label="t(`align.${alignment}`)"
                  />
                </el-select>
              </el-form-item>
              <el-form-item :label="t('field.row-refresh')">
                <el-select v-model="selected.refreshMode">
                  <el-option
                    v-for="mode in refreshModes"
                    :key="mode"
                    :value="mode"
                    :label="t(`refresh.${mode}`)"
                  />
                </el-select>
              </el-form-item>
            </div>

            <el-form-item :label="t('field.row-interval')">
              <el-input-number
                v-model="selected.updateIntervalMs"
                :min="50"
                :max="60000"
                :step="50"
                :disabled="selected.refreshMode !== 'Poll'"
                controls-position="right"
              />
              <div class="form-hint">
                {{ t(
                  selected.refreshMode === "Poll"
                    ? "hint.row-interval.poll"
                    : selected.refreshMode === "Once"
                      ? "hint.row-interval.once"
                      : "hint.row-interval.push"
                ) }}
              </div>
            </el-form-item>

            <el-form-item :label="t('field.row-extra-glyphs')">
              <el-input v-model="selected.extraGlyphs" />
              <div class="form-hint">
                {{ t(
                  information.characterSetPreset === "project-subset"
                    ? "hint.extra-glyphs.subset"
                    : "hint.extra-glyphs.full"
                ) }}
                {{ t("hint.extra-glyphs.suffix") }}
              </div>
            </el-form-item>
          </el-form>
        </el-scrollbar>
      </section>
    </div>

    <div
      v-if="designer.validation && (designer.validation.errors.length || designer.validation.warnings.length)"
      class="validation-summary"
    >
      <el-alert
        v-for="message in designer.validation.errors"
        :key="`error-${message}`"
        :title="message"
        type="error"
        :closable="false"
        show-icon
      />
      <el-alert
        v-for="message in designer.validation.warnings"
        :key="`warning-${message}`"
        :title="message"
        type="warning"
        :closable="false"
        show-icon
      />
    </div>
  </div>
</template>
