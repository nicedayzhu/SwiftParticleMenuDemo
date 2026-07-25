/// <reference types="vite/client" />

interface MenuPreviewConstants {
  canvasSize: number;
  canvasHalf: number;
  firstRowCenterY: number;
  firstRowHighlightTop: number;
  sourceHighlightTop: number;
  rowSpacing: number;
  cursorXLimit: number;
  cursorRowMin: number;
  cursorRowMax: number;
}

interface MenuPreviewModelApi {
  constants: MenuPreviewConstants;
  itemFileName(pageIndex: number, itemIndex: number): string;
  hitTest(
    x: number,
    y: number,
    pageIndex: number,
    pageCount: number,
    availableItems: boolean[],
    hasPrevious?: boolean
  ): number;
}

declare global {
  interface Window {
    MenuPreviewModel?: MenuPreviewModelApi;
  }
}

export {};
