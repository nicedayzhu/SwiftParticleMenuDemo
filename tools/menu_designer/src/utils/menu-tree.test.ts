import { describe, expect, it } from "vitest";
import type { MenuOption } from "../types/project";
import {
  findOptionLocation,
  flattenOptions,
  moveOption,
  removeOption
} from "./menu-tree";

function option(id: string, children: MenuOption[] = []): MenuOption {
  return { id, title: id, subtitle: "", accent: "", children };
}

describe("menu tree mutations", () => {
  it("finds and reorders nested siblings without changing action ids", () => {
    const nestedA = option("nested.a");
    const nestedB = option("nested.b");
    const root = [option("parent", [nestedA, nestedB]), option("other")];

    expect(findOptionLocation(root, nestedB)?.index).toBe(1);
    expect(moveOption(root, nestedB, -1)).toBe(true);
    expect(root[0].children.map((item) => item.id)).toEqual([
      "nested.b",
      "nested.a"
    ]);
    expect(flattenOptions(root).map((item) => item.id)).toEqual([
      "parent",
      "nested.b",
      "nested.a",
      "other"
    ]);
  });

  it("keeps at least one root option while allowing nested removal", () => {
    const child = option("child");
    const onlyRoot = option("root", [child]);
    const root = [onlyRoot];

    expect(removeOption(root, onlyRoot)).toBe(false);
    expect(removeOption(root, child)).toBe(true);
    expect(onlyRoot.children).toEqual([]);
  });
});
