# 独立离线菜单预览

[English](menu-preview.md)

日常可视化设计应优先使用 [Menu Studio](menu-studio_CN.md)，其中央 Live Preview 会在编辑项目时自动刷新。这个独立辅助工具可以在普通桌面浏览器中渲染当前粒子菜单，不需要启动 CS2、不需要连接游戏、不需要专用服务器，也不需要保持 Studio 服务运行。

需要单文件本地 HTML 预览、希望在自定义游戏截图上检查菜单，或想让生成结果独立于设计会话持续打开时，可以使用它。

它组合的就是 Source 2 资源所使用的生成 PNG layer，包括 shell、页面状态、总页数、六个 item、行高亮、导航高亮和 cursor。开发者可以在部署 VPK 前检查文字、对比度、分页和交互。

## 启动预览

使用普通“标题 + 选项”流程时，直接运行 authoring 工具，它会一次生成 `config/runtime/menu_config.json`、资源和预览：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1
```

如果要预览已经生成或手工维护的完整配置，则执行：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1
```

脚本会完成三件事：

1. 校验底层菜单配置，并要求每页正好有六个槽位。
2. 执行 `generate_menu_assets.ps1`，确保 PNG layer 与所选配置一致。
3. 生成 `build/menu-preview/index.html`，并使用默认浏览器打开。

生成结果是一个独立本地页面，不需要 Web server、Node package 或网络连接。

## 预览另一份配置

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1 -ConfigPath .\menu_config.inventory.json
```

打开预览前，脚本会用命名配置重新生成共享的 `swift_particle_menu` 源资源。它与正常生成器使用相同的命名空间规则：预览命名配置会替换当前生成资源集合。

如果正确的 PNG 已经存在，可以跳过生成：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1 -SkipAssetGeneration
```

只生成 HTML、不打开浏览器，适合自动检查：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1 -NoOpen
```

## 可操作效果

- 在菜单上移动鼠标，驱动生成 cursor 和 hover 目标。
- 单击、按 `E` 或 Enter 激活当前目标。
- Previous 和 Next 原地切换页面。
- 选择 item 后会短暂显示选择结果并关闭菜单，与当前插件 demo 行为一致。
- 按 `R` 或 Esc 关闭；使用 Reopen menu 重新打开。
- 切换模拟地图的明暗背景，或载入本地截图检查真实场景对比度。
- 调节预览缩放，并显示或隐藏生成 cursor。

命中测试使用与插件相同的逻辑值：六个物理 item 槽、禁用槽过滤、一个 footer 行、`CursorXLimit = 0.66`，以及当前 Previous/Next/Close 水平范围。自动补充的最后一页空槽不可见，也没有 hover/激活目标。

## 哪些效果完全一致，哪些属于模拟

预览器使用真实的生成 PNG layer、文件命名、页数、item 内容以及高亮/cursor 图片，因此能够较准确地还原菜单源画面。

以下部分仍然属于浏览器模拟：

- 背景不是 CS2 renderer；使用实际游戏截图最适合检查对比度。
- Source 2 纹理编译/压缩、粒子混合顺序和 overlay 缩放仍可能产生少量差异。
- 浏览器采用直接鼠标移动，不模拟 CS2 灵敏度、FOV、视角换算、网络阈值和延迟。
- 不渲染粒子 open/hover/select 特效，也不播放游戏本地声音。

最终仍应进游戏验证资源和输入链路，但大部分视觉迭代都可以离线完成。

## 文件说明

| 文件 | 用途 |
| --- | --- |
| `tools/preview_menu.ps1` | 校验/生成资源、创建预览页面并打开浏览器 |
| `tools/menu_preview/index.template.html` | 预览应用结构 |
| `tools/menu_preview/preview.css` | 桌面/响应式布局和模拟场景 |
| `tools/menu_preview/preview_model.js` | 共享资源命名和与插件一致的命中规则；Menu Studio 也会加载它 |
| `tools/menu_preview/preview.js` | layer 组合、命中测试、分页和控制器 |
| `tools/menu_preview/preview_model.test.js` | 无依赖的 item/footer 命中测试 |
| `build/menu-preview/index.html` | 生成的本地页面，不是源文件 |

`tools/menu_preview` 仍是有效的共享组件，并非被 Menu Studio 替代后遗留的废弃目录。独立页面拥有自己的 HTML、CSS 和控制器；`preview_model.js` 及其测试则与 Studio 共享，使两个预览界面使用相同的 1024×1024 命中模型。

## 常见问题

### 提示缺少 layer

不要使用 `-SkipAssetGeneration`，重新运行脚本。如果使用底层命名配置，确认每页正好有六个槽位；如果使用 `config/authoring/menu_definition.json`，运行 `build_menu.ps1` 让工具自动补齐。

### 页面打开后仍显示旧菜单

关闭旧浏览器标签页，不带 `-SkipAssetGeneration` 重新执行 `preview_menu.ps1`。脚本会重写 `build/menu-preview/index.html` 并重新生成源 PNG。

### 自定义背景截图没有保留

载入的截图只存在于当前浏览器页面，不会复制进仓库。刷新页面后回到内置模拟地图背景是预期行为。
