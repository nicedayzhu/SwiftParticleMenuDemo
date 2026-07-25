import type { MenuOption } from "../types/project";

export interface MenuTreeNode {
  key: string;
  option: MenuOption;
  children: MenuTreeNode[];
}

interface OptionLocation {
  siblings: MenuOption[];
  index: number;
}

const nodeKeys = new WeakMap<MenuOption, string>();
let nextNodeKey = 1;

export function menuNodeKey(option: MenuOption): string {
  let key = nodeKeys.get(option);
  if (!key) {
    key = `menu-node-${nextNodeKey}`;
    nextNodeKey += 1;
    nodeKeys.set(option, key);
  }
  return key;
}

export function toMenuTree(options: MenuOption[]): MenuTreeNode[] {
  return options.map((option) => ({
    key: menuNodeKey(option),
    option,
    children: toMenuTree(option.children)
  }));
}

export function findOptionLocation(
  options: MenuOption[],
  target: MenuOption
): OptionLocation | null {
  const index = options.indexOf(target);
  if (index >= 0) {
    return { siblings: options, index };
  }
  for (const option of options) {
    const location = findOptionLocation(option.children, target);
    if (location) {
      return location;
    }
  }
  return null;
}

export function moveOption(
  options: MenuOption[],
  target: MenuOption,
  direction: -1 | 1
): boolean {
  const location = findOptionLocation(options, target);
  if (!location) return false;
  const nextIndex = location.index + direction;
  if (nextIndex < 0 || nextIndex >= location.siblings.length) return false;
  const [option] = location.siblings.splice(location.index, 1);
  location.siblings.splice(nextIndex, 0, option);
  return true;
}

export function removeOption(
  options: MenuOption[],
  target: MenuOption
): boolean {
  const location = findOptionLocation(options, target);
  if (!location) return false;
  if (location.siblings === options && options.length === 1) return false;
  location.siblings.splice(location.index, 1);
  return true;
}

export function flattenOptions(options: MenuOption[]): MenuOption[] {
  return options.flatMap((option) => [
    option,
    ...flattenOptions(option.children)
  ]);
}

export function optionAtPath(
  options: MenuOption[],
  path: number[]
): MenuOption | null {
  let current = options;
  let option: MenuOption | undefined;
  for (const index of path) {
    option = current[index];
    if (!option) return null;
    current = option.children;
  }
  return option ?? null;
}

export function optionsAtPath(
  options: MenuOption[],
  path: number[]
): MenuOption[] {
  if (path.length === 0) return options;
  return optionAtPath(options, path)?.children ?? [];
}

export function createMenuOption(index: number, title: string, subtitle: string): MenuOption {
  return {
    id: `action_${index}`,
    title,
    subtitle,
    accent: "",
    children: []
  };
}
