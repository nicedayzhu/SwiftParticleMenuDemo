<script setup lang="ts">
import { computed, ref, watch } from "vue";
import { FullScreen, Refresh } from "@element-plus/icons-vue";
import { countMenuPages } from "../../../designer-core.mjs";
import type { MenuOption } from "../../types/project";
import { useDesignerStore } from "../../stores/designer";
import { usePreviewStore } from "../../stores/preview";
import { useStudioLocale } from "../../composables/use-studio-locale";
import { optionsAtPath } from "../../utils/menu-tree";

const designer = useDesignerStore();
const preview = usePreviewStore();
const { t } = useStudioLocale();

const pageIndex = ref(0);
const menuPath = ref<number[]>([]);
const menuOpen = ref(true);
const hoverTarget = ref(0);
const cursorX = ref(512);
const cursorY = ref(301);
const activatedAction = ref("");
const informationFullscreen = ref(false);

const project = computed(() => designer.project);
const interactive = computed(() => designer.project?.interactive);
const information = computed(() => designer.project?.information);
const model = computed(() => window.MenuPreviewModel);
const currentOptions = computed(() =>
  project.value
    ? optionsAtPath(project.value.interactive.options, menuPath.value)
    : []
);
const pageCount = computed(() =>
  Math.max(1, Math.ceil(currentOptions.value.length / 6))
);
const pageItems = computed(() => {
  const start = pageIndex.value * 6;
  return Array.from(
    { length: 6 },
    (_, index) => currentOptions.value[start + index] ?? null
  );
});

const pageMap = computed(() => {
  if (!project.value) return [];
  const pages: Array<{ path: number[]; localPage: number }> = [];
  function addPages(
    options: MenuOption[],
    path: number[]
  ) {
    const count = Math.max(1, Math.ceil(options.length / 6));
    for (let localPage = 0; localPage < count; localPage += 1) {
      pages.push({ path, localPage });
    }
    options.forEach((option, index) => {
      if (option.children.length > 0) {
        addPages(option.children, [...path, index]);
      }
    });
  }
  addPages(project.value.interactive.options, []);
  return pages;
});

const assetPageIndex = computed(() => {
  const pathKey = menuPath.value.join(".");
  const index = pageMap.value.findIndex(
    (page) =>
      page.path.join(".") === pathKey &&
      page.localPage === pageIndex.value
  );
  return Math.max(0, index);
});

const itemLayers = computed(() =>
  pageItems.value.map((_, itemIndex) => {
    const fileName =
      model.value?.itemFileName(assetPageIndex.value, itemIndex) ??
      (
        assetPageIndex.value === 0
          ? `menu_item_${itemIndex + 1}_idle.png`
          : `menu_item_${itemIndex + 1}_page_${assetPageIndex.value + 1}_idle.png`
      );
    return preview.resourceUrl(fileName);
  })
);

const itemHighlightVisible = computed(
  () => menuOpen.value && hoverTarget.value >= 0 && hoverTarget.value < 6
);
const navigationHighlightVisible = computed(
  () => menuOpen.value && hoverTarget.value >= 6 && hoverTarget.value <= 8
);
const itemHighlightStyle = computed(() => {
  const constants = model.value?.constants;
  if (!constants) return {};
  const offset =
    constants.firstRowHighlightTop -
    constants.sourceHighlightTop +
    Math.max(0, hoverTarget.value) * constants.rowSpacing;
  return {
    transform: `translateY(${(offset / constants.canvasSize) * 100}%)`
  };
});
const cursorStyle = computed(() => {
  const constants = model.value?.constants;
  if (!constants) return {};
  return {
    transform: `translate(
      ${((cursorX.value - constants.canvasHalf) / constants.canvasSize) * 100}%,
      ${((cursorY.value - constants.canvasHalf) / constants.canvasSize) * 100}%
    )`
  };
});

const informationImageStyle = computed(() => {
  if (!information.value) return {};
  const imagePercent = Math.min(
    90,
    (65 * information.value.layoutScale) / 0.45
  );
  const half = imagePercent / 2;
  return {
    width: `${imagePercent}%`,
    height: `${imagePercent}%`,
    left: `${50 + information.value.layoutX * 9.25 - half}%`,
    top: `${50 - information.value.layoutY * 18.5 - half}%`
  };
});

const previewStatusLabel = computed(() => {
  const labels = {
    ready: t("ui.preview-ready"),
    dirty: t("ui.preview-dirty"),
    syncing: t("ui.preview-syncing"),
    error: t("ui.preview-error"),
    idle: t("preview.not-ready")
  };
  return labels[preview.status];
});
const previewStatusType = computed(() => {
  if (preview.status === "error") return "danger";
  if (preview.status === "ready") return "success";
  if (preview.status === "syncing") return "warning";
  return "info";
});
const canvasStatus = computed(() => {
  if (!project.value) return "";
  return project.value.activeView === "interactive"
    ? t("canvas.interactive", {
        cmd: project.value.interactive.command,
        pages: countMenuPages(project.value.interactive.options)
      })
    : t("canvas.information", {
        cmd: project.value.information.command,
        rows: designer.rowCount,
        segments: designer.segmentCount
      });
});
const caption = computed(() => {
  if (preview.error) {
    return t("canvas.refresh-failed", { error: preview.error });
  }
  if (preview.syncing) {
    return project.value?.activeView === "interactive"
      ? t("canvas.sync-hint-int")
      : t("canvas.sync-hint-info");
  }
  if (preview.dirty) {
    return project.value?.activeView === "interactive"
      ? t("canvas.dirty-int")
      : t("canvas.dirty-info");
  }
  if (project.value?.activeView === "information") {
    return t("canvas.info-desc");
  }
  return targetDescription();
});

watch(
  () => project.value?.activeView,
  () => resetMenuPreview()
);
watch(
  () => designer.menuOptions.length,
  () => {
    if (menuPath.value.length && currentOptions.value.length === 0) {
      resetMenuPreview();
    }
    pageIndex.value = Math.min(pageIndex.value, pageCount.value - 1);
  }
);

function clamp(value: number, minimum: number, maximum: number) {
  return Math.min(maximum, Math.max(minimum, value));
}

function resetMenuPreview() {
  pageIndex.value = 0;
  menuPath.value = [];
  menuOpen.value = true;
  hoverTarget.value = 0;
  activatedAction.value = "";
  const constants = model.value?.constants;
  cursorX.value = constants?.canvasHalf ?? 512;
  cursorY.value = constants?.firstRowCenterY ?? 301;
}

function updatePointer(event: PointerEvent) {
  const constants = model.value?.constants;
  const frame = event.currentTarget as HTMLElement;
  if (
    !model.value ||
    !constants ||
    !menuOpen.value ||
    !preview.ready
  ) {
    return;
  }
  const bounds = frame.getBoundingClientRect();
  const rawX =
    ((event.clientX - bounds.left) / bounds.width) * constants.canvasSize;
  const rawY =
    ((event.clientY - bounds.top) / bounds.height) * constants.canvasSize;
  const horizontalLimit = constants.cursorXLimit * constants.canvasHalf;
  cursorX.value = clamp(
    rawX,
    constants.canvasHalf - horizontalLimit,
    constants.canvasHalf + horizontalLimit
  );
  cursorY.value = clamp(
    rawY,
    constants.firstRowCenterY + constants.cursorRowMin * constants.rowSpacing,
    constants.firstRowCenterY + constants.cursorRowMax * constants.rowSpacing
  );
  hoverTarget.value = model.value.hitTest(
    cursorX.value,
    cursorY.value,
    pageIndex.value,
    pageCount.value,
    pageItems.value.map((item) => item !== null),
    pageIndex.value > 0 || menuPath.value.length > 0
  );
}

function activateTarget(event: PointerEvent) {
  if ((event.target as Element).closest("button")) return;
  updatePointer(event);
  if (!menuOpen.value || hoverTarget.value < 0) return;

  if (hoverTarget.value === 6) {
    if (pageIndex.value > 0) {
      pageIndex.value -= 1;
    } else if (menuPath.value.length > 0) {
      const childIndex = menuPath.value.at(-1) ?? 0;
      menuPath.value = menuPath.value.slice(0, -1);
      pageIndex.value = Math.floor(childIndex / 6);
    }
    return;
  }
  if (hoverTarget.value === 7) {
    pageIndex.value = Math.min(pageCount.value - 1, pageIndex.value + 1);
    return;
  }
  if (hoverTarget.value === 8) {
    menuOpen.value = false;
    activatedAction.value = "";
    return;
  }

  const option = pageItems.value[hoverTarget.value];
  if (!option) return;
  if (option.children.length > 0) {
    menuPath.value = [
      ...menuPath.value,
      pageIndex.value * 6 + hoverTarget.value
    ];
    pageIndex.value = 0;
    hoverTarget.value = 0;
    return;
  }
  activatedAction.value = option.id;
  menuOpen.value = false;
}

function targetDescription() {
  if (!menuOpen.value) return t("preview.closed");
  const option = pageItems.value[hoverTarget.value];
  if (hoverTarget.value >= 0 && hoverTarget.value < 6) {
    if (!option) return t("preview.no-option");
    return option.children.length
      ? t("preview.open-submenu", { title: option.title })
      : t("preview.activate-action", {
          title: option.title,
          id: option.id
        });
  }
  if (hoverTarget.value === 6) {
    return t("preview.prev-page", {
      current: pageIndex.value + 1,
      total: pageCount.value
    });
  }
  if (hoverTarget.value === 7) {
    return t("preview.next-page", {
      current: pageIndex.value + 1,
      total: pageCount.value
    });
  }
  if (hoverTarget.value === 8) return t("preview.close-menu");
  return t("preview.move-mouse");
}
</script>

<template>
  <div v-if="project" class="preview-workspace">
    <div class="canvas-toolbar">
      <div>
        <span class="panel-heading__eyebrow">{{ t("panel.live-preview") }}</span>
        <h2>{{ t("panel.in-game") }}</h2>
      </div>
      <div class="canvas-toolbar__status">
        <span>{{ canvasStatus }}</span>
        <el-tag
          size="small"
          effect="dark"
          :type="previewStatusType"
        >
          {{ previewStatusLabel }}
        </el-tag>
        <el-button
          circle
          size="small"
          :icon="Refresh"
          :loading="preview.syncing"
          :title="t('ui.refresh-preview')"
          @click="preview.refresh"
        />
      </div>
    </div>

    <div class="game-canvas">
      <div class="game-canvas__grid" aria-hidden="true" />
      <div class="game-canvas__safe-area" aria-hidden="true" />
      <div class="game-canvas__crosshair" aria-hidden="true" />

      <div
        v-if="!preview.ready"
        class="preview-empty-state"
      >
        <el-icon :size="28"><Refresh /></el-icon>
        <strong>
          {{ preview.syncing
            ? t("preview.syncing")
            : t("preview.not-ready") }}
        </strong>
        <p>{{ preview.error || t("preview.no-css-sim") }}</p>
        <el-button
          v-if="!preview.syncing"
          type="primary"
          @click="preview.refresh"
        >
          {{ t("preview.generate-load") }}
        </el-button>
      </div>

      <div
        v-else-if="project.activeView === 'interactive'"
        class="exact-preview"
      >
        <div
          class="exact-menu-frame"
          :class="{ 'is-closed': !menuOpen }"
          @pointermove="updatePointer"
          @pointerdown.left.prevent="activateTarget"
        >
          <img
            class="menu-layer"
            alt=""
            draggable="false"
            :src="preview.resourceUrl('menu_shell.png')"
          >
          <img
            class="menu-layer menu-effect-layer"
            :class="{ 'is-visible': itemHighlightVisible }"
            :style="itemHighlightStyle"
            alt=""
            draggable="false"
            :src="preview.resourceUrl('menu_highlight.png')"
          >
          <img
            v-if="navigationHighlightVisible"
            class="menu-layer menu-effect-layer is-visible"
            alt=""
            draggable="false"
            :src="preview.resourceUrl(`menu_navigation_highlight_${hoverTarget - 5}.png`)"
          >
          <img
            class="menu-layer"
            alt=""
            draggable="false"
            :src="preview.resourceUrl(`menu_page_status_${assetPageIndex + 1}.png`)"
          >
          <img
            class="menu-layer"
            alt=""
            draggable="false"
            :src="preview.resourceUrl('menu_page_total.png')"
          >
          <img
            v-for="(url, index) in itemLayers"
            :key="`${assetPageIndex}-${index}`"
            class="menu-layer"
            alt=""
            draggable="false"
            :src="url"
          >
          <img
            class="menu-layer menu-cursor-layer"
            :style="cursorStyle"
            alt=""
            draggable="false"
            :src="preview.resourceUrl('menu_cursor.png')"
          >

          <div v-if="!menuOpen" class="menu-closed-state">
            <strong>
              {{ activatedAction
                ? t("preview.activated", { action: activatedAction })
                : t("preview.menu-closed") }}
            </strong>
            <p>{{ t("preview.closed-desc") }}</p>
            <el-button type="primary" @click.stop="resetMenuPreview">
              {{ t("ui.reopen") }}
            </el-button>
          </div>
        </div>
      </div>

      <div v-else-if="information" class="exact-preview exact-preview--information">
        <img
          class="information-output"
          :style="informationImageStyle"
          alt=""
          :src="preview.informationUrl()"
        >
        <el-button
          class="fullscreen-button"
          size="small"
          :icon="FullScreen"
          @click="informationFullscreen = true"
        >
          {{ t("ui.fullscreen") }}
        </el-button>
      </div>

      <div
        v-if="preview.syncing || preview.dirty"
        class="preview-sync-pill"
      >
        <span class="preview-sync-pill__dot" />
        {{ preview.syncing
          ? t("preview.sync-refreshing")
          : t("preview.sync-dirty") }}
      </div>
    </div>

    <div class="preview-caption">
      <span>{{ caption }}</span>
      <code>1024 × 1024 · PNG / VPCF</code>
    </div>

    <el-dialog
      v-model="informationFullscreen"
      fullscreen
      class="information-fullscreen-dialog"
      :show-close="true"
      :title="t('ui.real-output')"
    >
      <div class="information-fullscreen-stage">
        <img
          alt=""
          :src="preview.informationUrl()"
          :style="{
            width: `${Math.min(48, (34 * (information?.layoutScale ?? 0.45)) / 0.45)}vw`,
            left: `${50 + (information?.layoutX ?? 0) * 9}vw`,
            top: `${50 - (information?.layoutY ?? 0) * 18}vh`
          }"
        >
      </div>
    </el-dialog>
  </div>
</template>
