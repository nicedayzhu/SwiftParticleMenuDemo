# 菜单客制化教程

[English](menu-customization-guide.md)

本教程介绍如何用最短路径把当前 `!pmenu` 示例变成实际业务菜单。日常开发时，开发者只需提供菜单树、注册叶子 handler；分页、子菜单返回和 Source 2 资源交给工具处理。首次接入请先阅读 [十分钟快速开始](getting-started_CN.md)；本页再展开菜单 JSON、样式和部署细节。

## 大多数开发者只需接触三个文件

| 文件 | 用途 |
| --- | --- |
| `config/authoring/menu_definition.json` | 面向开发者的标题、菜单树和样式 |
| `src/MenuActions.cs` | 叶子节点被选中后执行的业务代码 |
| SwiftlyS2 `config.jsonc` | 可选的运行时布局和光标调节 |

`config/runtime/menu_config.json`、PNG、MKS、VTEX、VPCF 属于生成结果或高级实现细节。普通客制化不要编辑 `resources_src` 下的文件。

## 1. 定义菜单

最小定义如下：

```json
{
  "title": "My Server Menu",
  "options": [
    "Inventory",
    "Loadout",
    "Market",
    "Settings",
    "Help",
    "About"
  ]
}
```

选项可以是扁平列表，也可以用 `children` 组成任意深度的子菜单。开发者不需要自己分页、写返回逻辑或写占位项；工具会拒绝超过 64 页的展开结果。

项目附带 `config/schemas/menu_definition.schema.json`，支持 JSON Schema 的编辑器可以直接提供校验和自动补全。

对于字符串选项，工具会自动生成 action ID，例如 `Inventory` → `inventory`、`Trade Offers` → `trade_offers`。如果显示标题改名后仍要保持 ID 不变，可以使用可选的对象形式：

```json
{
  "id": "inventory.open",
  "title": "Player Inventory",
  "subtitle": "Browse player items",
  "accent": "#65B8FF"
}
```

对象中只有 `title` 必填，`id`、`subtitle`、`accent` 都可省略。显式 ID 必须以字母开头，只能包含字母、数字、`.`、`_`、`-`，并且不能重复。

有 `children` 的对象是子菜单，不需要也不会生成业务回调；子菜单首页的 Previous 自动回到父菜单：

```json
{
  "id": "loadout",
  "title": "Loadout",
  "children": [
    { "id": "loadout.rifle", "title": "Rifle preset" }
  ]
}
```

还可以使用以下菜单级字段：

```json
{
  "title": "My Server Menu",
  "eyebrow": "MY SERVER",
  "hint": "MOUSE AIM   E SELECT   R / ESC CLOSE",
  "footer": "MY COMMUNITY",
  "closeGlyph": "X",
  "accent": "#E4AE39",
  "options": ["Inventory", "Settings"]
}
```

## 2. 一键生成并预览

在仓库根目录执行：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1
```

工具会自动完成：

1. 校验 `config/authoring/menu_definition.json`。
2. 把菜单树按每页 6 行自动分页，并为子菜单写入跳转和返回目标。
3. 给不满 6 项的最后一页添加不可见、不可用的补位槽。
4. 生成运行时和资源生成器使用的 `config/runtime/menu_config.json`。
5. 在 `build/menu-authoring/MenuActions.generated.cs.txt` 生成可直接复制的叶子回调注册代码。
6. 重新生成 PNG layer，并打开交互式离线预览。

自动化环境可使用 `-NoOpen`，生成预览但不启动浏览器；如果只需要 `config/runtime/menu_config.json` 和 action stub，则使用 `-NoPreview`。还可以通过 `-DefinitionPath`、`-OutputPath`、`-ActionStubPath` 指定路径。

每页 6 行只是内部粒子布局约束。补位槽不会绘制，鼠标不能 hover/选择，W/S 导航也会跳过它们。

## 3. 实现选项 Handler

只需编辑 `src/MenuActions.cs` 中的 `RegisterMenuHandlers()`：

```csharp
private void RegisterMenuHandlers()
{
    RegisterMenuAction("inventory.open", (player, action) =>
    {
        player.SendChat("[Menu] Opening inventory...");
        OpenInventory(player);
    });

    RegisterMenuAction("settings", (player, action) => OpenSettings(player));
}
```

可把生成的注册文件内容复制到这个方法，再填写具体业务。`MenuActionContext` 提供：

| 属性 | 含义 |
| --- | --- |
| `Id` | 稳定的业务路由键 |
| `Label` | 当前显示标题 |
| `PageIndex` | 自动生成的页索引，从 0 开始 |
| `ItemIndex` | 当前页槽位索引，从 0 开始 |
| `Source` | 鼠标/按钮等输入来源 |

业务应按 `Id` 分发，不要按页码和位置分发，这样调整选项顺序不会改变行为。handler 返回后菜单会关闭；handler 抛出的异常会被记录并提示玩家，不会直接逃出选择事件。

## 代码集成 API

除了聊天命令，持有 `SwiftParticleMenuDemoPlugin` 实例的业务代码可在**游戏主线程**直接
打开或关闭菜单，无需伪造 `!pmenu`：

```csharp
plugin.TryOpenParticleMenu(player);
plugin.TryCloseParticleMenu(player.Slot);
```

打开会安全替换该玩家已有菜单会话。方法以 `bool` 返回无效玩家、死亡玩家或没有活动会话
等失败状态，不需要异常控制流。

`!ptext` 也提供同样的业务入口：

```csharp
plugin.TryOpenParticleTextPanel(player);
plugin.TryPushParticleTextRowValue(player.Slot, "notice", "Round starts soon");
plugin.TrySetParticleTextRowValue(player.Slot, "notice", "Maintenance");
plugin.TryCloseParticleTextPanel(player.Slot);
```

`TryPush...` 适合 `Push` 行的持续外部数据；`TrySet...` 等价于 `ptext_set`，会保持手工
覆盖，直到 `ptext_auto` 恢复 provider。所有方法对无效玩家、未打开面板或不存在的行返回
`false`。`notice` 是默认 `custom_4` 行的兼容别名；自定义项目应使用自己的稳定行 ID。

## 4. 可选样式

建议先使用默认样式。如需调整，可在 `config/authoring/menu_definition.json` 中增加 `style`：

```json
"style": {
  "panelBackgroundOpacity": 0.35,
  "panelTopAlpha": 248,
  "panelTopColor": "#343532",
  "panelLeftAccentWidth": 5,
  "rowBackgroundAlpha": 30,
  "rowBackgroundColor": "#F1EEE7",
  "backgroundTextureOpacity": 0.0,
  "backgroundTextureTileSize": 576,
  "backgroundTextureTint": "#D6D0C4"
}
```

颜色使用 `#RRGGBB`，alpha 使用 `0–255`。`panelBackgroundOpacity` 使用 `0–1`，只缩放面板、行和底部按钮的背景/阴影，不会降低文字、图标或高亮透明度。修改烘焙文字或样式后，重新执行 `build_menu.ps1`。

高级开发者仍可直接修改生成的 `config/runtime/menu_config.json`，再运行 `tools/preview_menu.ps1` 或 `tools/generate_menu_assets.ps1`。不要在高级路径和 `build_menu.ps1` 之间交替编辑，因为后者会根据简化定义覆盖运行时配置。

## 5. 光标和布局调节

插件首次加载后，SwiftlyS2 会创建 `config.jsonc`；服务端日志会显示确切路径。

```jsonc
{
  "ParticleMenu": {
    "Hud": {
      "PanelScale": 0.44,
      "PanelY": 0.10,
      "CursorSensitivityX": 0.042,
      "CursorRowsPerPitchDegree": 0.20,
      "CursorXLimit": 0.66
    },
    "Input": {
      "EnableWsNavigation": false
    }
  }
}
```

- 增大 `CursorSensitivityX` 可加快水平移动，减小则变慢。
- 增大 `CursorRowsPerPitchDegree` 可更快地纵向跨行。
- `CursorXLimit` 控制水平活动范围，不是灵敏度。
- `PanelScale`、`PanelY` 控制菜单尺寸和垂直位置。

灵敏度和范围会热重载。修改布局字段后请关闭菜单，再输入 `!pmenu` 重开，让 session 使用新的布局快照。

视角增量如何经过命中测试、CP 网络同步并最终驱动 VPCF 高亮，详见
[菜单交互实现原理](menu-interaction-internals_CN.md)。

## 6. 构建和部署

正式服/社区服应通过 CS2 Workshop Tools 和 [SwiftlyS2 AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager) 分发 Source 2 资源。构建时跳过仓库的本地 override VPK 和本菜单专用 `gameinfo.gi` 修改：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
```

通过 Workshop Manager 发布或更新编译后的 `swift_particle_menu_demo` addon，再把数字 item ID 写入下面配置的 `Main.Addons`：

```text
game/csgo/addons/swiftlys2/configs/plugins/AddonsManager/config.jsonc
```

Workshop item 向服务器和客户端分发粒子/材质资源；C# 插件及其运行时 `menu_config.json` 仍需单独部署到 `game/csgo/addons/swiftlys2/plugins/SwiftParticleMenuDemo`。

正式客户端或服务器 `gameinfo.gi` 不要增加 `Game csgo/overrides/swift_particle_menu_demo.vpk`。该行只由可选的本地 override 测试流程生成。SwiftlyS2 自身的 `Game csgo/addons/swiftlys2` loader 行属于另一层，服务器必须继续保留。

Workshop Manager 操作、完整 AddonsManager 配置、服务器命令、更新方法和本地测试替代流程见 [Workshop 正式部署](workshop-deployment_CN.md)。

插件只在加载时读取部署后的 `menu_config.json`，不会热重载。替换后需要重载插件或重启服务器。

## 高级边界：多个独立菜单

当前工具生成的是 `particles/swift_particle_menu` 命名空间中的一套可分页菜单，可直接替换 `!pmenu` 背后的菜单。

同一插件同时运行多套独立菜单时，需要独立资源命名空间、root particle 常量、precache 项和命令路由。仅复制 `config/authoring/menu_definition.json` 不够，否则生成资源会互相覆盖。

## 验证清单

- `tools/build_menu.ps1` 输出的选项数、页数、隐藏补位数符合预期。
- 离线预览文案正确，补位行不可见。
- 所有正式选项在 `src/MenuActions.cs` 中都有 case。
- `dotnet build` 无错误。
- 玩家存活时可以用 `!pmenu` 打开菜单。
- 调整选项顺序后，显式 ID 仍执行同一个业务动作。
- Previous、Next、Close、`E`、`Mouse1`、`R`、`Esc` 均正常。
- Workshop item ID 已加入 AddonsManager `Main.Addons`，并可通过 `sw_searchpath` 确认挂载。
- 正式环境 `gameinfo.gi` 中没有本菜单的 `Game csgo/overrides/swift_particle_menu_demo.vpk` 行。

## 常见问题

### 修改选项标题后，生成的 handler ID 也变了

字符串选项的 ID 来自标题。要绑定长期业务行为，应把该选项改成对象并填写显式 `id`。

### JSON 文字已修改，但游戏仍显示旧文字

文字会烘焙进 PNG/VTEX。重新执行 `build_menu.ps1` 和编译，再更新已有 Workshop item；AddonsManager 中保持同一个 Workshop ID。

### 有输入和声音，但菜单不可见

在服务器控制台执行 AddonsManager 的 `sw_searchpath`，确认 Workshop VPK 已挂载；同时检查 Workshop ID 正确且服务器已下载当前版本。`Serialized nonresident asset` 通常表示服务器无法解析资源。

### 配置无效却仍然能打开菜单

部署目录中的 `menu_config.json` 缺失或无效时，插件会回退到内置页面。检查服务端 warning。生成页面固定包含 6 个槽位；启用槽位必须有标题，禁用的补位槽可为空。
