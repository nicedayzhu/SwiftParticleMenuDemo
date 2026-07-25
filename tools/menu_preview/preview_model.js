(function exposeMenuPreviewModel(root, factory) {
  "use strict";

  const model = factory();
  if (typeof module === "object" && module.exports) {
    module.exports = model;
  }
  root.MenuPreviewModel = model;
})(typeof globalThis === "object" ? globalThis : this, () => {
  "use strict";

  const constants = Object.freeze({
    canvasSize: 1024,
    canvasHalf: 512,
    firstRowCenterY: 301,
    rowSpacing: 90,
    cursorXLimit: 0.66,
    cursorRowMin: -0.5,
    cursorRowMax: 6.5,
    previousMaxX: -0.28,
    nextMinX: -0.24,
    nextMaxX: 0.24,
    closeMinX: 0.28,
    sourceHighlightTop: 471,
    firstRowHighlightTop: 260
  });

  function itemFileName(pageIndex, itemIndex) {
    return pageIndex === 0
      ? `menu_item_${itemIndex + 1}_idle.png`
      : `menu_item_${itemIndex + 1}_page_${pageIndex + 1}_idle.png`;
  }

  function hitTest(
    canvasX,
    canvasY,
    pageIndex,
    pageCount,
    enabledItems,
    hasPrevious = pageIndex > 0
  ) {
    const normalizedX = (canvasX - constants.canvasHalf) / constants.canvasHalf;
    if (Math.abs(normalizedX) > constants.cursorXLimit) {
      return -1;
    }

    const rowPosition = (canvasY - constants.firstRowCenterY) / constants.rowSpacing;
    if (rowPosition < constants.cursorRowMin || rowPosition > constants.cursorRowMax) {
      return -1;
    }

    const row = Math.floor(rowPosition + 0.5);
    if (row >= 0 && row < 6) {
      return !enabledItems || enabledItems[row] !== false ? row : -1;
    }
    if (row !== 6) {
      return -1;
    }

    if (normalizedX <= constants.previousMaxX) {
      return hasPrevious ? 6 : -1;
    }
    if (normalizedX >= constants.nextMinX && normalizedX <= constants.nextMaxX) {
      return pageIndex + 1 < pageCount ? 7 : -1;
    }
    return normalizedX >= constants.closeMinX ? 8 : -1;
  }

  return Object.freeze({ constants, hitTest, itemFileName });
});
