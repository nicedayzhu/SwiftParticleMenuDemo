(() => {
  "use strict";

  const root = document.getElementById("menu-preview");
  const configElement = document.getElementById("menu-config");
  if (!root || !configElement) {
    throw new Error("Menu preview root or configuration is missing.");
  }

  const model = globalThis.MenuPreviewModel;
  if (!model) {
    throw new Error("Menu preview model is missing.");
  }

  const config = JSON.parse(configElement.textContent);
  const pages = Array.isArray(config.pages) && config.pages.length > 0
    ? config.pages
    : [{ items: Array.isArray(config.items) ? config.items : [] }];
  if (pages.length === 0 || pages.some((page) => !Array.isArray(page.items) || page.items.length !== 6)) {
    throw new Error("The offline preview requires exactly six items on every page.");
  }

  const assetRoot = root.dataset.assetRoot || "";
  const shellLayer = document.getElementById("shell-layer");
  const itemHighlightLayer = document.getElementById("item-highlight-layer");
  const navigationHighlightLayer = document.getElementById("navigation-highlight-layer");
  const pageStatusLayer = document.getElementById("page-status-layer");
  const pageTotalLayer = document.getElementById("page-total-layer");
  const cursorLayer = document.getElementById("cursor-layer");
  const itemLayers = document.getElementById("item-layers");
  const gameStage = document.getElementById("game-stage");
  const menuFrame = document.getElementById("menu-frame");
  const closedState = document.getElementById("closed-state");
  const targetKind = document.getElementById("target-kind");
  const targetTitle = document.getElementById("target-title");
  const targetDetail = document.getElementById("target-detail");
  const pageOutput = document.getElementById("page-output");
  const previousPageButton = document.getElementById("previous-page");
  const nextPageButton = document.getElementById("next-page");
  const activateButton = document.getElementById("activate-button");
  const reopenButton = document.getElementById("reopen-button");
  const closedReopenButton = document.getElementById("closed-reopen-button");
  const backgroundSelect = document.getElementById("background-select");
  const backgroundFile = document.getElementById("background-file");
  const scaleRange = document.getElementById("scale-range");
  const scaleOutput = document.getElementById("scale-output");
  const cursorToggle = document.getElementById("cursor-toggle");
  const assetMessage = document.getElementById("asset-message");

  const requiredElements = [
    shellLayer,
    itemHighlightLayer,
    navigationHighlightLayer,
    pageStatusLayer,
    pageTotalLayer,
    cursorLayer,
    itemLayers,
    gameStage,
    menuFrame,
    closedState,
    targetKind,
    targetTitle,
    targetDetail,
    pageOutput,
    previousPageButton,
    nextPageButton,
    activateButton,
    reopenButton,
    closedReopenButton,
    backgroundSelect,
    backgroundFile,
    scaleRange,
    scaleOutput,
    cursorToggle,
    assetMessage
  ];
  if (requiredElements.some((element) => !element)) {
    throw new Error("The offline preview markup is incomplete.");
  }

  const { constants } = model;

  const state = {
    pageIndex: 0,
    hoverTarget: 0,
    cursorX: constants.canvasHalf,
    cursorY: constants.firstRowCenterY,
    open: true,
    showCursor: true,
    backgroundObjectUrl: null,
    selectionTimer: null
  };

  const missingAssets = new Set();

  function assetUrl(fileName) {
    return new URL(`${assetRoot}${fileName}`, document.baseURI).href;
  }

  function updateAssetMessage() {
    if (missingAssets.size === 0) {
      assetMessage.textContent = "All generated layers loaded.";
      assetMessage.classList.remove("is-error");
      return;
    }

    assetMessage.textContent = `Missing ${missingAssets.size} generated layer(s). Run preview_menu.ps1 without -SkipAssetGeneration.`;
    assetMessage.classList.add("is-error");
  }

  function setLayerSource(image, fileName) {
    if (image.dataset.fileName === fileName) {
      return;
    }

    const previousFile = image.dataset.fileName;
    if (previousFile) {
      missingAssets.delete(previousFile);
    }
    image.dataset.fileName = fileName;
    image.onload = () => {
      missingAssets.delete(fileName);
      updateAssetMessage();
    };
    image.onerror = () => {
      missingAssets.add(fileName);
      updateAssetMessage();
    };
    image.src = assetUrl(fileName);
  }

  function renderItems() {
    itemLayers.replaceChildren();
    for (let itemIndex = 0; itemIndex < 6; itemIndex += 1) {
      const image = document.createElement("img");
      image.alt = "";
      setLayerSource(image, model.itemFileName(state.pageIndex, itemIndex));
      itemLayers.append(image);
    }
  }

  function pageItem(itemIndex) {
    return pages[state.pageIndex].items[itemIndex] || {};
  }

  function enabledItems() {
    return pages[state.pageIndex].items.map((item) => item.enabled !== false);
  }

  function describeTarget() {
    if (!state.open) {
      return { kind: "CLOSED", title: "Menu closed", detail: "Use Reopen menu to continue" };
    }

    if (state.hoverTarget >= 0 && state.hoverTarget < 6) {
      const item = pageItem(state.hoverTarget);
      return {
        kind: "ITEM",
        title: item.title || `Item ${state.hoverTarget + 1}`,
        detail: `Page ${state.pageIndex + 1} · Item ${state.hoverTarget + 1}`
      };
    }

    if (state.hoverTarget === 6) {
      return { kind: "NAVIGATION", title: "Previous page", detail: `Page ${state.pageIndex + 1} of ${pages.length}` };
    }
    if (state.hoverTarget === 7) {
      return { kind: "NAVIGATION", title: "Next page", detail: `Page ${state.pageIndex + 1} of ${pages.length}` };
    }
    if (state.hoverTarget === 8) {
      return { kind: "NAVIGATION", title: "Close menu", detail: "Matches R / Esc close" };
    }

    return { kind: "NO TARGET", title: "Move over the menu", detail: `Page ${state.pageIndex + 1} of ${pages.length}` };
  }

  function renderTargetDescription(override) {
    const description = override || describeTarget();
    targetKind.textContent = description.kind;
    targetTitle.textContent = description.title;
    targetDetail.textContent = description.detail;
  }

  function renderHover() {
    const itemSelected = state.open && state.hoverTarget >= 0 && state.hoverTarget < 6;
    itemHighlightLayer.classList.toggle("is-visible", itemSelected);
    if (itemSelected) {
      const offsetPixels = constants.firstRowHighlightTop - constants.sourceHighlightTop
        + (state.hoverTarget * constants.rowSpacing);
      itemHighlightLayer.style.transform = `translateY(${(offsetPixels / constants.canvasSize) * 100}%)`;
    }

    const navigationSelected = state.open && state.hoverTarget >= 6 && state.hoverTarget <= 8;
    navigationHighlightLayer.classList.toggle("is-visible", navigationSelected);
    if (navigationSelected) {
      setLayerSource(navigationHighlightLayer, `menu_navigation_highlight_${state.hoverTarget - 5}.png`);
    }

    renderTargetDescription();
  }

  function renderCursor() {
    const xOffsetPercent = ((state.cursorX - constants.canvasHalf) / constants.canvasSize) * 100;
    const yOffsetPercent = ((state.cursorY - constants.canvasHalf) / constants.canvasSize) * 100;
    cursorLayer.style.transform = `translate(${xOffsetPercent}%, ${yOffsetPercent}%)`;
    cursorLayer.style.opacity = state.open && state.showCursor ? "1" : "0";
  }

  function renderPage() {
    setLayerSource(pageStatusLayer, `menu_page_status_${state.pageIndex + 1}.png`);
    renderItems();
    pageOutput.textContent = `${state.pageIndex + 1} / ${pages.length}`;
    previousPageButton.disabled = state.pageIndex === 0;
    nextPageButton.disabled = state.pageIndex === pages.length - 1;
    renderHover();
  }

  function renderOpenState() {
    menuFrame.classList.toggle("is-closed", !state.open);
    closedState.hidden = state.open;
    activateButton.disabled = !state.open || state.hoverTarget < 0;
    reopenButton.disabled = state.open;
    renderCursor();
    renderHover();
  }

  function clamp(value, minimum, maximum) {
    return Math.min(maximum, Math.max(minimum, value));
  }

  function updateCursorFromPointer(event) {
    if (!state.open) {
      return;
    }

    const bounds = menuFrame.getBoundingClientRect();
    const rawX = ((event.clientX - bounds.left) / bounds.width) * constants.canvasSize;
    const rawY = ((event.clientY - bounds.top) / bounds.height) * constants.canvasSize;
    const horizontalLimit = constants.cursorXLimit * constants.canvasHalf;
    state.cursorX = clamp(rawX, constants.canvasHalf - horizontalLimit, constants.canvasHalf + horizontalLimit);
    state.cursorY = clamp(
      rawY,
      constants.firstRowCenterY + (constants.cursorRowMin * constants.rowSpacing),
      constants.firstRowCenterY + (constants.cursorRowMax * constants.rowSpacing)
    );
    state.hoverTarget = model.hitTest(
      state.cursorX,
      state.cursorY,
      state.pageIndex,
      pages.length,
      enabledItems()
    );
    activateButton.disabled = state.hoverTarget < 0;
    renderCursor();
    renderHover();
  }

  function recomputeHover() {
    state.hoverTarget = model.hitTest(
      state.cursorX,
      state.cursorY,
      state.pageIndex,
      pages.length,
      enabledItems()
    );
    activateButton.disabled = !state.open || state.hoverTarget < 0;
    renderHover();
  }

  function setPage(pageIndex, resetCursor) {
    state.pageIndex = clamp(pageIndex, 0, pages.length - 1);
    if (resetCursor) {
      state.cursorX = constants.canvasHalf;
      state.cursorY = constants.firstRowCenterY;
      renderCursor();
    }
    recomputeHover();
    renderPage();
  }

  function closeMenu() {
    if (state.selectionTimer !== null) {
      window.clearTimeout(state.selectionTimer);
      state.selectionTimer = null;
    }
    menuFrame.classList.remove("is-activating");
    state.open = false;
    renderOpenState();
  }

  function reopenMenu() {
    if (state.selectionTimer !== null) {
      window.clearTimeout(state.selectionTimer);
      state.selectionTimer = null;
    }
    state.open = true;
    setPage(0, true);
    renderOpenState();
  }

  function activateTarget() {
    if (!state.open || state.hoverTarget < 0) {
      return;
    }

    if (state.hoverTarget === 6) {
      setPage(state.pageIndex - 1, false);
      return;
    }
    if (state.hoverTarget === 7) {
      setPage(state.pageIndex + 1, false);
      return;
    }
    if (state.hoverTarget === 8) {
      closeMenu();
      return;
    }

    const itemIndex = state.hoverTarget;
    const item = pageItem(itemIndex);
    menuFrame.classList.add("is-activating");
    renderTargetDescription({
      kind: "SELECTED",
      title: item.title || `Item ${itemIndex + 1}`,
      detail: `Page ${state.pageIndex + 1} · Item ${itemIndex + 1} · Menu closes after selection`
    });
    if (state.selectionTimer !== null) {
      window.clearTimeout(state.selectionTimer);
    }
    state.selectionTimer = window.setTimeout(() => {
      menuFrame.classList.remove("is-activating");
      state.selectionTimer = null;
      closeMenu();
    }, 420);
  }

  function setBackground(value) {
    gameStage.classList.remove("background-map", "background-bright", "background-dark", "background-flat", "has-custom-background");
    gameStage.style.backgroundImage = "";
    gameStage.classList.add(`background-${value}`);
  }

  menuFrame.addEventListener("pointermove", updateCursorFromPointer);
  menuFrame.addEventListener("pointerdown", (event) => {
    if (event.button === 0 && state.open) {
      event.preventDefault();
      updateCursorFromPointer(event);
      activateTarget();
    }
  });
  activateButton.addEventListener("click", activateTarget);
  previousPageButton.addEventListener("click", () => setPage(state.pageIndex - 1, true));
  nextPageButton.addEventListener("click", () => setPage(state.pageIndex + 1, true));
  reopenButton.addEventListener("click", reopenMenu);
  closedReopenButton.addEventListener("click", (event) => {
    event.stopPropagation();
    reopenMenu();
  });

  backgroundSelect.addEventListener("change", () => setBackground(backgroundSelect.value));
  backgroundFile.addEventListener("change", () => {
    const file = backgroundFile.files && backgroundFile.files[0];
    if (!file) {
      setBackground(backgroundSelect.value);
      return;
    }
    if (state.backgroundObjectUrl) {
      URL.revokeObjectURL(state.backgroundObjectUrl);
    }
    state.backgroundObjectUrl = URL.createObjectURL(file);
    gameStage.classList.remove("background-map", "background-bright", "background-dark", "background-flat");
    gameStage.classList.add("has-custom-background");
    gameStage.style.backgroundImage = `url("${state.backgroundObjectUrl}")`;
  });

  scaleRange.addEventListener("input", () => {
    const value = Number(scaleRange.value);
    gameStage.style.setProperty("--menu-scale", `${value}%`);
    scaleOutput.value = `${value}%`;
    scaleOutput.textContent = `${value}%`;
  });

  cursorToggle.addEventListener("change", () => {
    state.showCursor = cursorToggle.checked;
    renderCursor();
  });

  document.addEventListener("keydown", (event) => {
    const target = event.target;
    if (target instanceof HTMLInputElement || target instanceof HTMLSelectElement || target instanceof HTMLButtonElement) {
      return;
    }

    if (event.key === "e" || event.key === "E" || event.key === "Enter") {
      event.preventDefault();
      activateTarget();
      return;
    }
    if (event.key === "r" || event.key === "R" || event.key === "Escape") {
      event.preventDefault();
      closeMenu();
    }
  });

  window.addEventListener("beforeunload", () => {
    if (state.backgroundObjectUrl) {
      URL.revokeObjectURL(state.backgroundObjectUrl);
    }
  });

  setLayerSource(shellLayer, "menu_shell.png");
  setLayerSource(itemHighlightLayer, "menu_highlight.png");
  setLayerSource(pageTotalLayer, "menu_page_total.png");
  setLayerSource(cursorLayer, "menu_cursor.png");
  setBackground("map");
  renderPage();
  renderCursor();
  renderOpenState();
})();
