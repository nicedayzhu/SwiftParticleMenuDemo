"use strict";

const assert = require("node:assert/strict");
const model = require("./preview_model.js");
const { constants } = model;

for (let itemIndex = 0; itemIndex < 6; itemIndex += 1) {
  const itemCenterY = constants.firstRowCenterY + (itemIndex * constants.rowSpacing);
  assert.equal(model.hitTest(constants.canvasHalf, itemCenterY, 0, 2), itemIndex);
}

const footerY = constants.firstRowCenterY + (6 * constants.rowSpacing);
assert.equal(model.hitTest(200, footerY, 0, 2), -1, "Previous is disabled on the first page");
assert.equal(
  model.hitTest(200, footerY, 0, 1, undefined, true),
  6,
  "Previous can return from the first page of a submenu"
);
assert.equal(model.hitTest(200, footerY, 1, 2), 6, "Previous is enabled after the first page");
assert.equal(model.hitTest(constants.canvasHalf, footerY, 0, 2), 7, "Next is enabled before the final page");
assert.equal(model.hitTest(constants.canvasHalf, footerY, 1, 2), -1, "Next is disabled on the final page");
assert.equal(model.hitTest(800, footerY, 0, 2), 8, "Close is available on every page");
assert.equal(model.hitTest(50, constants.firstRowCenterY, 0, 2), -1, "X outside CursorXLimit has no target");
assert.equal(
  model.hitTest(constants.canvasHalf, constants.firstRowCenterY, 0, 2, [false, true, true, true, true, true]),
  -1,
  "Disabled padding rows have no target"
);
assert.equal(model.itemFileName(0, 0), "menu_item_1_idle.png");
assert.equal(model.itemFileName(2, 5), "menu_item_6_page_3_idle.png");

console.log("menu preview model tests passed");
