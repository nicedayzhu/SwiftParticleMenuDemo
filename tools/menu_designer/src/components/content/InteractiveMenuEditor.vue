<script setup lang="ts">
import { computed, nextTick, ref, watch } from "vue";
import {
  ArrowDown,
  ArrowUp,
  Delete,
  Plus
} from "@element-plus/icons-vue";
import { ElMessageBox, type ElTree } from "element-plus";
import type { MenuOption } from "../../types/project";
import {
  menuNodeKey,
  toMenuTree,
  type MenuTreeNode
} from "../../utils/menu-tree";
import { useDesignerStore } from "../../stores/designer";
import { useStudioLocale } from "../../composables/use-studio-locale";

const designer = useDesignerStore();
const { t } = useStudioLocale();
const tree = ref<InstanceType<typeof ElTree>>();
const selected = ref<MenuOption | null>(
  designer.project?.interactive.options[0] ?? null
);

const treeData = computed(() =>
  toMenuTree(designer.project?.interactive.options ?? [])
);
const selectedKey = computed(() =>
  selected.value ? menuNodeKey(selected.value) : undefined
);
const moveAvailability = computed(() =>
  selected.value
    ? designer.optionMoveAvailability(selected.value)
    : { up: false, down: false }
);
const canDelete = computed(() =>
  Boolean(
    selected.value &&
    (
      designer.project!.interactive.options.length > 1 ||
      !designer.project!.interactive.options.includes(selected.value)
    )
  )
);

watch(
  () => designer.project?.interactive.options,
  (options) => {
    if (!selected.value || !designer.menuOptions.includes(selected.value)) {
      selected.value = options?.[0] ?? null;
    }
  },
  { deep: true }
);

function selectNode(data: MenuTreeNode) {
  selected.value = data.option;
}

async function focusSelection() {
  await nextTick();
  if (selectedKey.value) tree.value?.setCurrentKey(selectedKey.value);
}

async function addRoot() {
  selected.value = designer.addRootOption() ?? null;
  await focusSelection();
}

async function addChild() {
  if (!selected.value) return;
  selected.value = designer.addChildOption(selected.value);
  await focusSelection();
}

async function removeSelected() {
  if (!selected.value || !canDelete.value) return;
  try {
    await ElMessageBox.confirm(
      `${t("ui.remove")} “${selected.value.title}”?`,
      t("ui.remove"),
      { type: "warning" }
    );
  } catch {
    return;
  }
  const all = designer.menuOptions;
  const currentIndex = all.indexOf(selected.value);
  designer.deleteOption(selected.value);
  selected.value =
    designer.menuOptions[
      Math.min(currentIndex, designer.menuOptions.length - 1)
    ] ?? null;
  await focusSelection();
}
</script>

<template>
  <div v-if="designer.project" class="panel-shell">
    <div class="panel-heading panel-heading--with-action">
      <div>
        <span class="panel-heading__eyebrow">{{ t("panel.content") }}</span>
        <h2>{{ t("ui.menu-structure") }}</h2>
      </div>
      <el-button type="primary" size="small" :icon="Plus" @click="addRoot">
        {{ t("ui.add-root") }}
      </el-button>
    </div>

    <div class="metric-strip">
      <span>
        <strong>{{ designer.menuOptions.length }}</strong>
        {{ t("ui.actions-unit") }}
      </span>
      <span>
        <strong>{{ designer.menuPageCount }}</strong>
        {{ t("ui.pages-unit") }}
      </span>
      <span
        :class="{ 'is-danger': (designer.validation?.errors.length ?? 0) > 0 }"
      >
        <strong>{{ designer.validation?.errors.length ?? 0 }}</strong>
        {{ t("ui.errors") }}
      </span>
    </div>

    <div class="content-editor">
      <section class="tree-section">
        <el-scrollbar>
          <el-tree
            ref="tree"
            class="menu-tree"
            :data="treeData"
            node-key="key"
            default-expand-all
            highlight-current
            :current-node-key="selectedKey"
            :expand-on-click-node="false"
            @node-click="selectNode"
          >
            <template #default="{ data }">
              <div class="menu-tree-node">
                <span class="menu-tree-node__title">
                  {{ (data as MenuTreeNode).option.title || "Untitled" }}
                </span>
                <el-tag
                  v-if="(data as MenuTreeNode).option.children.length"
                  size="small"
                  effect="plain"
                >
                  {{ (data as MenuTreeNode).option.children.length }}
                </el-tag>
                <code v-else>{{ (data as MenuTreeNode).option.id }}</code>
              </div>
            </template>
          </el-tree>
        </el-scrollbar>
      </section>

      <section class="item-editor">
        <div class="subsection-heading">
          <h3>{{ t("ui.selected-item") }}</h3>
          <div v-if="selected" class="compact-actions">
            <el-tooltip :content="t('ui.move-up')">
              <el-button
                circle
                size="small"
                :icon="ArrowUp"
                :disabled="!moveAvailability.up"
                @click="designer.shiftOption(selected, -1)"
              />
            </el-tooltip>
            <el-tooltip :content="t('ui.move-down')">
              <el-button
                circle
                size="small"
                :icon="ArrowDown"
                :disabled="!moveAvailability.down"
                @click="designer.shiftOption(selected, 1)"
              />
            </el-tooltip>
            <el-tooltip :content="t('ui.add-child')">
              <el-button
                circle
                size="small"
                :icon="Plus"
                @click="addChild"
              />
            </el-tooltip>
            <el-tooltip :content="t('ui.remove')">
              <el-button
                circle
                size="small"
                type="danger"
                plain
                :icon="Delete"
                :disabled="!canDelete"
                @click="removeSelected"
              />
            </el-tooltip>
          </div>
        </div>

        <el-scrollbar v-if="selected" class="item-editor__scroll">
          <el-form label-position="top" class="inspector-form">
            <el-form-item :label="t('field.option-title')">
              <el-input v-model="selected.title" maxlength="21" show-word-limit />
            </el-form-item>
            <el-form-item :label="t('field.option-subtitle')">
              <el-input v-model="selected.subtitle" maxlength="48" />
            </el-form-item>
            <el-form-item :label="t('field.option-id')">
              <el-input v-model="selected.id">
                <template #prefix>id:</template>
              </el-input>
            </el-form-item>
            <el-form-item :label="t('ui.option-accent')">
              <div class="color-field">
                <el-color-picker v-model="selected.accent" />
                <el-input
                  v-model="selected.accent"
                  placeholder="Theme default"
                />
                <el-button text @click="selected.accent = ''">
                  {{ t("button.color-default") }}
                </el-button>
              </div>
            </el-form-item>
            <el-alert
              v-if="selected.children.length"
              type="info"
              :closable="false"
              show-icon
            >
              {{ t("card.submenu", { count: selected.children.length }) }}
            </el-alert>
          </el-form>
        </el-scrollbar>

        <el-empty v-else :description="t('ui.no-selection')" :image-size="72" />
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
