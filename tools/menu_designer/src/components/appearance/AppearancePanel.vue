<script setup lang="ts">
import { computed } from "vue";
import {
  characterSetPresets,
  informationPositionPresets,
  themePresets
} from "../../../designer-core.mjs";
import { useDesignerStore } from "../../stores/designer";
import { useStudioLocale } from "../../composables/use-studio-locale";

const designer = useDesignerStore();
const { t } = useStudioLocale();

const project = computed(() => designer.project);
const interactive = computed(() => designer.project?.interactive);
const information = computed(() => designer.project?.information);

const positionNames = [
  "TopLeft",
  "TopRight",
  "BottomLeft",
  "BottomRight",
  "Center",
  "LeftCenter",
  "RightCenter",
  "Custom"
];

const glyphSpacingPresets = [
  {
    value: 0.75,
    labelKey: "spacing.compact",
    descriptionKey: "spacing.compact.desc"
  },
  {
    value: 1,
    labelKey: "spacing.standard",
    descriptionKey: "spacing.standard.desc"
  },
  {
    value: 1.25,
    labelKey: "spacing.relaxed",
    descriptionKey: "spacing.relaxed.desc"
  }
] as const;

function resetColor(field: "titleColor" | "subtitleColor" | "footerColor") {
  if (information.value) information.value[field] = "";
}

function setGlyphSpacing(value: number) {
  if (information.value) information.value.glyphSpacingFactor = value;
}

function isGlyphSpacingSelected(value: number) {
  return Math.abs((information.value?.glyphSpacingFactor ?? 0) - value) < 0.001;
}
</script>

<template>
  <div v-if="project" class="panel-shell">
    <div class="panel-heading">
      <div>
        <span class="panel-heading__eyebrow">{{ t("panel.design") }}</span>
        <h2>{{ t("ui.appearance") }}</h2>
      </div>
      <el-tag size="small" effect="dark">
        {{ project.activeView === "interactive"
          ? t("tab.interactive")
          : t("tab.information") }}
      </el-tag>
    </div>

    <el-scrollbar class="panel-scroll">
      <el-form
        v-if="interactive && project.activeView === 'interactive'"
        label-position="top"
        class="inspector-form"
      >
        <section class="inspector-section">
          <h3>{{ t("group.static-text") }}</h3>
          <el-form-item :label="t('field.menu-title')">
            <el-input v-model="interactive.title" maxlength="21" show-word-limit />
          </el-form-item>
          <el-form-item :label="t('field.eyebrow')">
            <el-input v-model="interactive.eyebrow" maxlength="21" show-word-limit />
          </el-form-item>
          <el-form-item :label="t('field.footer')">
            <el-input v-model="interactive.footer" maxlength="21" show-word-limit />
          </el-form-item>
          <el-form-item :label="t('field.hint')">
            <el-input v-model="interactive.hint" maxlength="64" />
          </el-form-item>

          <div class="form-grid form-grid--two">
            <el-form-item :label="t('ui.command')">
              <el-input v-model="interactive.command" disabled>
                <template #prepend>!</template>
              </el-input>
            </el-form-item>
            <el-form-item :label="t('ui.close-glyph')">
              <el-input v-model="interactive.closeGlyph" maxlength="1" />
            </el-form-item>
          </div>
        </section>

        <section class="inspector-section">
          <h3>{{ t("group.auto-style") }}</h3>
          <el-form-item :label="t('field.theme')">
            <el-select v-model="interactive.theme">
              <el-option
                v-for="(preset, key) in themePresets"
                :key="key"
                :label="preset.label"
                :value="key"
              >
                <span class="theme-option">
                  <i :style="{ background: preset.accent }" />
                  {{ preset.label }}
                </span>
              </el-option>
            </el-select>
          </el-form-item>
          <el-form-item :label="t('field.panel-bg-opacity')">
            <el-slider
              v-model="interactive.panelBackgroundOpacity"
              :min="0"
              :max="1"
              :step="0.01"
              :format-tooltip="(value: number) => `${Math.round(value * 100)}%`"
            />
          </el-form-item>
          <el-form-item :label="t('field.position-preset')">
            <el-select v-model="interactive.positionPreset">
              <el-option
                v-for="name in positionNames"
                :key="name"
                :label="t(`position.${name}`)"
                :value="name"
              />
            </el-select>
          </el-form-item>
        </section>
      </el-form>

      <el-form
        v-else-if="information"
        label-position="top"
        class="inspector-form"
      >
        <section class="inspector-section">
          <h3>{{ t("group.panel-content") }}</h3>

          <div
            v-for="field in ([
              ['title', 'titleFontSize', 'titleColor', 'field.panel-title'],
              ['subtitle', 'subtitleFontSize', 'subtitleColor', 'field.subtitle'],
              ['footer', 'footerFontSize', 'footerColor', 'field.panel-footer']
            ] as const)"
            :key="field[0]"
            class="compound-field"
          >
            <label class="compound-field__label">
              {{ t(field[3]) }}
            </label>

            <el-input
              v-model="information[field[0]]"
              class="compound-field__input"
              maxlength="21"
              show-word-limit
            />

            <div class="compound-field__controls">
              <div class="compound-field__control">
                <span>{{ t("field.font-size-abbr") }}</span>
                <el-input-number
                  v-model="information[field[1]]"
                  :min="8"
                  :max="72"
                  controls-position="right"
                  :aria-label="`${t(field[3])} ${t('field.font-size-abbr')}`"
                />
              </div>

              <div class="compound-field__control">
                <span>{{ t("field.color-abbr") }}</span>
                <div class="compound-field__color">
                  <el-color-picker
                    v-model="information[field[2]]"
                    :predefine="Object.values(themePresets).map((preset) => preset.accent)"
                    :aria-label="`${t(field[3])} ${t('field.color-abbr')}`"
                  />
                  <el-button
                    text
                    @click="resetColor(field[2])"
                  >
                    {{ t("button.color-default") }}
                  </el-button>
                </div>
              </div>
            </div>
          </div>

          <el-form-item :label="t('ui.command')">
            <el-input v-model="information.command" disabled>
              <template #prepend>!</template>
            </el-input>
          </el-form-item>
        </section>

        <section class="inspector-section">
          <h3>{{ t("group.style") }}</h3>
          <el-form-item :label="t('field.theme')">
            <el-select v-model="information.theme">
              <el-option
                v-for="(preset, key) in themePresets"
                :key="key"
                :label="preset.label"
                :value="key"
              >
                <span class="theme-option">
                  <i :style="{ background: preset.accent }" />
                  {{ preset.label }}
                </span>
              </el-option>
            </el-select>
          </el-form-item>
          <el-form-item :label="t('field.backdrop-opacity')">
            <el-slider
              v-model="information.backdropOpacity"
              :min="0"
              :max="1"
              :step="0.01"
              :format-tooltip="(value: number) => `${Math.round(value * 100)}%`"
            />
          </el-form-item>
          <el-form-item :label="t('field.font-size-unified')">
            <el-slider
              :model-value="information.valueFontSize"
              :min="14"
              :max="64"
              :step="1"
              @update:model-value="designer.updateUnifiedFontSize(Number($event))"
            />
          </el-form-item>
          <el-form-item :label="t('field.font-family')">
            <el-input v-model="information.fontFamily" />
          </el-form-item>
        </section>

        <section class="inspector-section">
          <h3>{{ t("group.position") }}</h3>
          <el-form-item :label="t('field.default-position')">
            <el-select
              v-model="information.positionPreset"
              @change="designer.applyInformationPositionPreset"
            >
              <el-option
                v-for="(_, key) in informationPositionPresets"
                :key="key"
                :label="t(`position.${key}`)"
                :value="key"
              />
            </el-select>
          </el-form-item>
          <div class="position-grid">
            <el-form-item label="X">
              <el-input-number
                v-model="information.layoutX"
                :min="-5"
                :max="5"
                :step="0.05"
                :precision="2"
              />
            </el-form-item>
            <el-form-item label="Y">
              <el-input-number
                v-model="information.layoutY"
                :min="-5"
                :max="5"
                :step="0.05"
                :precision="2"
              />
            </el-form-item>
            <el-form-item :label="t('field.scale')">
              <el-input-number
                v-model="information.layoutScale"
                :min="0.05"
                :max="2"
                :step="0.05"
                :precision="2"
              />
            </el-form-item>
          </div>
        </section>

        <section class="inspector-section">
          <h3>{{ t("group.glyph") }}</h3>
          <div class="glyph-spacing-field">
            <div class="glyph-spacing-field__heading">
              <label id="glyph-spacing-label">
                {{ t("ui.glyph-spacing") }}
              </label>
              <output>
                {{ information.glyphSpacingFactor.toFixed(2) }}×
              </output>
            </div>
            <p id="glyph-spacing-description" class="field-help">
              {{ t("hint.glyph-spacing") }}
            </p>

            <div
              class="glyph-spacing-presets"
              role="group"
              aria-labelledby="glyph-spacing-label"
              aria-describedby="glyph-spacing-description"
            >
              <button
                v-for="preset in glyphSpacingPresets"
                :key="preset.value"
                type="button"
                class="glyph-spacing-preset"
                :class="{ 'is-selected': isGlyphSpacingSelected(preset.value) }"
                :aria-pressed="isGlyphSpacingSelected(preset.value)"
                @click="setGlyphSpacing(preset.value)"
              >
                <span class="glyph-spacing-preset__topline">
                  <strong>{{ t(preset.labelKey) }}</strong>
                  <b>{{ preset.value.toFixed(2) }}×</b>
                </span>
                <small>{{ t(preset.descriptionKey) }}</small>
              </button>
            </div>

            <div class="glyph-spacing-exact">
              <div>
                <label for="glyph-spacing-exact-input">
                  {{ t("field.glyph-spacing-exact") }}
                </label>
                <small>{{ t("hint.glyph-spacing-exact") }}</small>
              </div>
              <el-input-number
                id="glyph-spacing-exact-input"
                v-model="information.glyphSpacingFactor"
                :min="0.3"
                :max="2.5"
                :step="0.05"
                :precision="2"
                controls-position="right"
                :aria-label="t('field.glyph-spacing-exact')"
              />
            </div>
          </div>

          <el-form-item :label="t('field.character-set')">
            <el-select v-model="information.characterSetPreset">
              <el-option
                v-for="(_, key) in characterSetPresets"
                :key="key"
                :label="t(`charset.${key}`)"
                :value="key"
              >
                <div class="select-option-rich">
                  <strong>{{ t(`charset.${key}`) }}</strong>
                  <small>{{ t(`charset.${key}.desc`) }}</small>
                </div>
              </el-option>
            </el-select>
          </el-form-item>
        </section>
      </el-form>
    </el-scrollbar>
  </div>
</template>
