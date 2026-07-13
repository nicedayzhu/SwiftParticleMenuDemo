# 菜单客制化教程

[English](menu-customization-guide.md)

本文以项目当前的 `!pmenu` ScreenLocked 菜单为基础，介绍如何修改外观和文案、增加页面、替换 item、接入业务动作、调节光标以及生成和部署资源。

## 先理解四层职责

| 层 | 负责什么 | 主要文件 |
| --- | --- | --- |
| 菜单内容 | 标题、提示、页、item 文案、颜色 | `menu_config.json` |
| 运行时交互 | 菜单尺寸/位置、光标灵敏度、W/S、网络阈值 | SwiftlyS2 插件 `config.jsonc` |
| 业务动作 | 点击某个 item 后真正执行什么 | `src/SwiftParticleMenuDemoPlugin.cs` |
| Source 2 资源 | PNG 绘制和 MKS/VTEX/VPCF 结构 | `tools/generate_menu_assets.ps1`、`tools/templates` |

最重要的原则是：日常客制化只改 JSON 和业务 C#。`resources_src` 是生成结果，不应手改；换文字、增加 item 或页面也不需要编辑 VPCF。

## 1. 修改菜单公共内容和样式

打开仓库根目录 `menu_config.json`：

```json
{
  "title": "My Server Menu",
  "eyebrow": "MY SERVER",
  "closeGlyph": "X",
  "hint": "MOUSE AIM   E SELECT   R / ESC CLOSE",
  "footer": "MY COMMUNITY",
  "itemsPerPage": 6,
  "style": {
    "panelTopAlpha": 248,
    "panelBottomAlpha": 245,
    "panelTopColor": "#343532",
    "panelBottomColor": "#282927",
    "panelShadowAlpha": 0,
    "panelLeftAccentWidth": 5,
    "rowBackgroundAlpha": 30,
    "rowBackgroundColor": "#F1EEE7",
    "backgroundTextureOpacity": 0.0,
    "backgroundTextureTileSize": 576,
    "backgroundTextureTint": "#D6D0C4"
  }
}
```

常用修改：

- `title`：主标题。
- `eyebrow`：标题上方的小字。
- `hint`：操作提示。若服务器按键约定不同，应同步修改。
- `footer`：底部品牌文字。
- `panelTopColor`、`rowBackgroundColor`：主体和 item 背景色。
- `panelLeftAccentWidth`：左侧强调线宽度。
- `backgroundTextureOpacity`：点状背景透明度；默认 `0` 最清晰。

颜色使用 `#RRGGBB`，alpha 使用 `0–255`。修改后必须重新生成 PNG 和 Source 2 资源，仅重载插件不会改变已经编译进纹理的文字或颜色。

## 2. 修改或增加 item

每个 item 结构如下：

```json
{
  "number": "1",
  "title": "Inventory",
  "subtitle": "Browse player items",
  "accent": "#E4AE39"
}
```

- `number`：显示编号，不承担业务路由。
- `title`：显示标题；当前插件运行时也只读取这个字段作为选择反馈标签。
- `subtitle`：说明文字，只用于生成图片。
- `accent`：该行强调色。

当前每页必须正好有 6 个 item。要增加第 7 个功能，请新增页面；不要把 `itemsPerPage` 改成 7，否则生成器会拒绝配置，插件也会回退到内置页面。

如果某页暂时只需要 4 个功能，仍然要保留 6 个槽位。可以用 `Coming Soon` 等占位项，并在业务分发中返回“尚未开放”；不要删除两行。

## 3. 增加页面

在 `pages` 数组末尾追加一个包含 6 个 item 的对象：

```json
{
  "pages": [
    {
      "items": [
        { "number": "1", "title": "Inventory", "subtitle": "Browse items", "accent": "#E4AE39" },
        { "number": "2", "title": "Loadout", "subtitle": "Equip presets", "accent": "#E4AE39" },
        { "number": "3", "title": "Market", "subtitle": "Open market", "accent": "#E4AE39" },
        { "number": "4", "title": "Craft", "subtitle": "Combine materials", "accent": "#E4AE39" },
        { "number": "5", "title": "Settings", "subtitle": "Tune options", "accent": "#E4AE39" },
        { "number": "6", "title": "Help", "subtitle": "View guidance", "accent": "#E4AE39" }
      ]
    },
    {
      "items": [
        { "number": "1", "title": "Profile", "subtitle": "View profile", "accent": "#65B8FF" },
        { "number": "2", "title": "Collection", "subtitle": "Saved collection", "accent": "#65B8FF" },
        { "number": "3", "title": "Favorites", "subtitle": "Favorite items", "accent": "#65B8FF" },
        { "number": "4", "title": "Offers", "subtitle": "Active offers", "accent": "#65B8FF" },
        { "number": "5", "title": "History", "subtitle": "Recent activity", "accent": "#65B8FF" },
        { "number": "6", "title": "About", "subtitle": "Plugin information", "accent": "#65B8FF" }
      ]
    }
  ]
}
```

不需要填写 `totalPages`。生成器从 `pages.length` 自动计算总页数，并生成 Previous/Next 的启用状态。当前最多支持 64 页。

## 4. 给 item 接入真正功能

只修改 JSON 不会自动执行背包、商城或设置功能。当前 `SelectItem` 的默认行为是：

1. 读取 `(PageIndex, item index)` 和 `title`。
2. 播放选择声音。
3. 向玩家聊天框回显选择结果。
4. 关闭菜单。

在 `src/SwiftParticleMenuDemoPlugin.cs` 中找到 `SelectItem`，用页码和 item 索引分发业务。索引从 `0` 开始：

```csharp
private void ExecuteMenuAction(IPlayer player, int pageIndex, int itemIndex)
{
    switch ((pageIndex, itemIndex))
    {
        case (0, 0):
            player.SendChat("[Menu] Opening inventory...");
            // 调用你的背包服务
            break;
        case (0, 1):
            player.SendChat("[Menu] Opening loadout...");
            // 调用你的装备服务
            break;
        case (1, 0):
            player.SendChat("[Menu] Opening profile...");
            // 调用你的玩家资料服务
            break;
        default:
            player.SendChat("[Menu] This action is not implemented yet.");
            break;
    }
}
```

然后在 `SelectItem` 已取得有效 `player` 后，调用：

```csharp
ExecuteMenuAction(player, session.PageIndex, index);
```

如果动作完成后应关闭菜单，保留末尾的 `session.Closing = true` 和 `CloseSession(...)`。如果动作要留在菜单中、切到自定义子流程或异步等待，就要按业务生命周期调整关闭逻辑，避免先销毁 session。

### 生产项目建议使用稳定 action ID

按 `(pageIndex, itemIndex)` 分发能直接兼容当前代码，但重新排序 item 会改变业务含义。长期维护建议给 JSON item 增加稳定字段，例如：

```json
{
  "id": "inventory.open",
  "number": "1",
  "title": "Inventory",
  "subtitle": "Browse player items",
  "accent": "#E4AE39"
}
```

当前 loader 尚未读取 `id`。要采用该方案，需要同时扩展 `MenuPage`/item model、`TryReadMenuPage` 和 `SelectItem`，再按 ID 分发。不要只在 JSON 中增加 `id` 后误以为它会自动生效。

## 5. 调整菜单位置、尺寸和光标

运行一次插件后，SwiftlyS2 会创建 `config.jsonc`。服务端日志 `Particle menu config loaded from ...` 会打印确切路径。

### 光标灵敏度

```jsonc
{
  "ParticleMenu": {
    "Hud": {
      "CursorSensitivityX": 0.042,
      "CursorRowsPerPitchDegree": 0.20,
      "CursorXLimit": 0.66
    }
  }
}
```

- 水平太慢：增大 `CursorSensitivityX`，例如从 `0.042` 调到 `0.055`。
- 水平太快：减小 `CursorSensitivityX`。
- 垂直跨行太慢：增大 `CursorRowsPerPitchDegree`，例如从 `0.20` 调到 `0.24`。
- 垂直太敏感：减小 `CursorRowsPerPitchDegree`。
- 到不了左右按钮：检查 `CursorXLimit`；它只控制范围，不控制速度。

有效范围分别为：`CursorSensitivityX 0.001–0.25`、`CursorRowsPerPitchDegree 0.01–1.0`、`CursorXLimit 0.05–2.0`。配置会被自动 clamp。

建议每次只调整 10%–25%，保存后直接用已打开菜单试手感。灵敏度和范围会在下一 tick 热更新。

### HUD 布局

| 字段 | 作用 |
| --- | --- |
| `PanelScale` | 整体菜单缩放 |
| `PanelY` | 整体菜单垂直位置 |
| `ItemX` | 菜单/光标初始水平位置 |
| `ItemScale` | legacy/回退 item 缩放 |
| `HighlightScale` | legacy/回退高亮缩放 |
| `ItemSpacing` | legacy/回退 item 间距 |
| `HighlightYOffset` | legacy/回退高亮 Y 偏移 |

HUD 布局和 World 参数在打开菜单时保存为 session 快照。保存配置后，需要关闭菜单并再次输入 `!pmenu` 才能完整应用。

### W/S 导航

```jsonc
"Input": {
  "EnableWsNavigation": true
}
```

默认是 `false`。启用后 W/S 切换 item，并在菜单打开期间冻结玩家移动，避免导航同时移动角色。项目推荐保留鼠标光标为主交互。

## 6. 生成、构建和部署

### 推荐：修改默认菜单

把要上线的内容直接保存在仓库根目录 `menu_config.json`，然后执行：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

该流程发布插件、生成/编译资源、制作本机 VPK、复制到专用服务器并安装两端 SearchPath。

只想先检查生成结果：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

生成相同资源并在交互式离线预览器中检查：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1
```

命名配置、操作和精度边界见 [离线菜单预览](menu-preview_CN.md)。

只编译 Source 2 资源：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

### 使用命名菜单配置

可以保留多个设计文件：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1 -ConfigPath .\menu_config.inventory.json
```

但当前 `-MenuConfigPath` 只控制资源生成/编译，`dotnet publish` 仍从项目根目录发布默认 `menu_config.json`。上线命名配置时，必须确保同一份配置最终以 `menu_config.json` 的名字存在于插件发布/服务器插件目录，否则图片文案与服务端选择反馈可能不一致。插件只在加载时读取这份菜单配置，替换后还要重载插件或重启服务器；它不像运行时 `config.jsonc` 那样热重载。

最稳妥的发布方式是：设计阶段使用命名配置，确定上线版本后复制为仓库根目录 `menu_config.json`，再执行完整部署。

## 7. 新增“另一个菜单”时如何选择方案

需求可能是两种不同情况：

### 替换现有 `!pmenu`

只需要替换 `menu_config.json`、更新 `SelectItem` 动作并重新部署。资源仍使用 `particles/swift_particle_menu` 命名空间。

### 同一插件中同时提供多个独立菜单

仅复制 JSON 不够，因为生成输出会覆盖同一资源命名空间。需要进一步扩展：

1. 为新菜单使用独立的 material/particle 资源前缀。
2. 让生成器可接收输出命名空间或菜单 ID。
3. 在插件中增加对应 root particle 常量和 precache 项。
4. 增加聊天命令/业务入口，并将它路由到正确的页面和资源集合。
5. 为每套菜单保存自己的 action ID 或分发器。

当前仓库提供的是一套可替换、可分页的 `!pmenu` 示例，不是多命名空间菜单注册系统。

## 8. 验证清单

部署后逐项检查：

- 玩家存活时输入 `!pmenu` 能打开菜单。
- `!pmenu` 不会出现在公共聊天中。
- 所有页面都正好有 6 个 item，Previous/Next 状态正确。
- 鼠标能覆盖 6 行以及 Previous、Next、Close。
- `E` 和 `Mouse1` 能确认，`R` 和 `Esc` 能关闭。
- item 显示标题与服务端反馈标题一致。
- 每个已实现 item 执行正确业务动作，未实现项有明确反馈。
- 只有打开菜单的玩家能看到粒子。
- 客户端和服务端使用相同 VPK，重启后没有旧资源缓存。

## 常见问题

### 有声音和输入，但菜单不可见

优先检查客户端和服务端是否都安装并挂载相同 override VPK、插件是否 precache 到对应粒子、VPCF overlay renderer 是否保留尺寸字段。服务器日志若出现 `Serialized nonresident asset`，通常是服务端无法解析材质。

### 改了文字，但游戏里还是旧版本

文字已经烘焙进 PNG/VTEX。确认重新生成、重新编译、重新打包 VPK并重启客户端。只重载 C# 插件不会更新纹理。

### 选择反馈和图片标题不一致

插件运行时读取部署目录中的 `menu_config.json`，图片来自生成时传入的配置。确认两边使用的是同一份文件，尤其是在使用 `-MenuConfigPath` 时。

### 配置写错后仍出现菜单

插件对缺失/无效的 `menu_config.json` 会回退到内置页面。检查日志中的 warning；每页必须正好 6 个含 `title` 的 item。

### 光标抖动或网络更新太频繁

先调灵敏度，再考虑 `Network.CursorXStep`、`CursorRowStep` 和 `CursorSyncIntervalMs`。这些网络字段是同步阈值，不是手感灵敏度；阈值太小会增加更新，太大则可能让光标显得阶梯化。
