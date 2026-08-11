# 命令参考

[English](command-reference.md)

玩家必须存活才能打开粒子 UI。交互界面使用鼠标/视角移动，按 `E` 或 `Mouse1` 确认，按 `R` 或 `Esc` 关闭。

## 玩家功能

| 命令 | 用途 |
| --- | --- |
| `!pmenu` | 打开主要的 ScreenLocked 粒子菜单 |
| `!ptext` / `ptext` | 打开可配置的信息面板 |
| `!box` / `.box` / `box` | 打开私有四宫格娱乐音效菜单 |
| `!pspeed` / `pspeed` | 开关独立水平速度 HUD |
| `!patlas` / `patlas` | 开关 sequence-atlas 技术验证 |

菜单聊天入口也兼容 `.pmenu`、`pmenu`、`!swift_particle_menu` 和 `.swift_particle_menu`，但文档与服务器提示应统一使用 `!pmenu`。

## 菜单与诊断命令

| 命令 | 用途 |
| --- | --- |
| `pmenu` / `swift_particle_menu` / `swift_particle_menu_hud` | 主要自定义 HUD 菜单的 raw command 入口 |
| `swift_particle_menu_fixed` | 打开旧式固定世界面板 |
| `swift_particle_menu_follow` | 跟随玩家位置，同时保留打开时的视角 |
| `swift_particle_menu_builtin` / `swift_particle_menu_builtin_hud` | 用内置粒子测试 ScreenLocked 输入链路 |
| `swift_particle_menu_builtin_fixed` / `swift_particle_menu_builtin_follow` | 用内置粒子测试其他跟随模式 |
| `swift_particle_menu_prev` / `swift_particle_menu_next` | 移动当前调试选择 |
| `swift_particle_menu_confirm` | 激活当前调试目标 |
| `swift_particle_menu_close` | 关闭当前菜单 |
| `swift_particle_menu_test` / `swift_particle_menu_overlay_test` | 测试粒子和 overlay 位置 |

## 文字与布局命令

| 命令 | 用途 |
| --- | --- |
| `ptext_set <rowId> <文字>` | 覆盖一个已配置的信息面板行 |
| `ptext_auto [rowId]` | 恢复一行或全部行的数据源 |
| `ptext_layout [x y scale\|reload]` | 查看、实时调节或重载 Particle Text 布局 |
| `pspeed_layout [x y scale\|reload]` | 查看、实时调节或重载速度 HUD |
| `patlas_layout [x y scale\|reload]` | 查看、实时调节或重载 atlas PoC |

运行原理和配置说明见[菜单交互实现原理](menu-interaction-internals_CN.md)、[Particle Text Runtime](particle-text-runtime_CN.md)和[粒子实验与验证](particle-experiments_CN.md)。
