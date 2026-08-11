# 菜单资源生成器

[English](menu-resource-generator.md)

本文说明生成后的 `config/runtime/menu_config.json` 如何产生 PNG、MKS、VTEX、VPCF，并介绍 ScreenLocked 粒子拓扑。普通开发者应先从[十分钟快速开始](getting-started_CN.md)进入，再按需阅读[菜单客制化教程](menu-customization-guide_CN.md)；本文面向高级资源开发。玩家仍统一使用 `!pmenu` 打开运行时菜单。

## 为什么最终使用 PNG

Source 2 的 VTEX 流水线读取光栅图片帧，VPCF 看到的是编译后的纹理帧。因此即使设计稿使用 SVG，也需要在编译前光栅化。当前推荐流程是：

```text
JSON 菜单数据/样式 -> PowerShell + System.Drawing 绘制 PNG -> VTEX -> 编译纹理
```

SVG 适合保留图标或矢量装饰的源稿，但最终仍应转换为 PNG layer。不要把手工修改后的 PNG 当成唯一源文件。

## Authoring 与生成入口

普通开发使用以下命令，把菜单树转换为分页、隐藏禁用补位、稳定 action ID、`config/runtime/menu_config.json`、action-case stub、资源和离线预览：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1
```

底层资源生成器接收完整的 `config/runtime/menu_config.json` 格式。

默认配置是 `config/runtime/menu_config.json`。

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

指定另一份配置：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1 -ConfigPath .\menu_config.inventory.json
```

脚本要求 PowerShell 7。若从 Windows PowerShell 5.1 启动，会自动转交给 `pwsh`，从而避免不同 System.Drawing 运行时导致的字体抗锯齿差异。

图片继续由 PowerShell/System.Drawing 绘制；模板抽离只针对 Source 2 文本资源。生成器会在比较内容前统一换行符，因此仅 LF/CRLF 不同不会重写文件或制造无效 Git 变更。

## 配置结构

```json
{
  "title": "Swift Particle Menu",
  "eyebrow": "SERVER MENU",
  "closeGlyph": "X",
  "hint": "MOUSE AIM   E SELECT   R / ESC CLOSE",
  "footer": "SWIFT MENU",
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
  },
  "pages": [
    {
      "items": [
        { "id": "inventory", "number": "1", "title": "Inventory", "subtitle": "Browse player items", "accent": "#E4AE39", "enabled": true },
        { "number": "2", "title": "Loadout", "subtitle": "Equip saved presets", "accent": "#E4AE39" },
        { "number": "3", "title": "Market", "subtitle": "Open trade actions", "accent": "#E4AE39" },
        { "number": "4", "title": "Craft", "subtitle": "Combine materials", "accent": "#E4AE39" },
        { "number": "5", "title": "Settings", "subtitle": "Tune menu options", "accent": "#E4AE39" },
        { "number": "6", "title": "Help", "subtitle": "View menu guidance", "accent": "#E4AE39" }
      ]
    }
  ]
}
```

字段职责：

- `title`、`eyebrow`、`hint`、`footer`、`closeGlyph`：菜单公共文字。
- `style`：外框、行背景、强调色和可选背景纹理。
- `pages`：页面数组；总页数始终由 `pages.length` 推导。
- `id`：运行时业务路由键。
- `number`、`title`、`subtitle`、`accent`：一个 item 的显示内容。
- `enabled`：禁用槽位生成透明 layer，且不能被命中；通常只由工具作为最后一页补位生成。

粒子拓扑要求 `itemsPerPage` 必须为 `6`，底层配置每页必须正好有 6 个槽位。`build_menu.ps1` 会对扁平列表自动分页并添加透明禁用槽，因此普通开发者无需处理该限制。生成器支持 1–64 页。Previous、Next、Close 不占 item 行；顶层 legacy `items` 数组仍可作为单页输入。

`config/runtime/menu_config.json` 负责生成画面，发布时会以文件名 `menu_config.json` 放在插件目录，供运行时读取 item 的 `id`、`title` 和 `enabled` 状态。菜单位置、光标、World 命中和网络阈值属于 SwiftlyS2 的运行时 `config.jsonc`；业务行为在 `src/MenuActions.cs` 中实现。

## 样式字段说明

`menu_shell` 使用 `panelTopColor`/`panelTopAlpha` 生成连续的 gunmetal 表面。`panelBottomColor`/`panelBottomAlpha` 保留给 legacy panel 生成器。`panelShadowAlpha` 默认是 `0`，`panelLeftAccentWidth` 默认是 `5`；`rowBackgroundColor` 和 `rowBackgroundAlpha` 控制 item 的空闲背景。

`backgroundTextureOpacity`、`backgroundTextureTileSize` 和 `backgroundTextureTint` 控制烘焙进 `menu_shell.png` 的可选 `bluedots_large` 背景。默认透明度为 `0`，因为细点纹理经过粒子压缩并叠加复杂地图后容易显脏。它不是运行时 CSS layer。

当前字体使用 Segoe UI/Segoe UI Semibold。item layer 包含完整的一行背景、编号、强调条、标题和副标题；shell 只包含与页面无关的结构和底部空按钮。

## 生成输出和增量行为

生成器会为每页产生：

- 6 套单帧 item PNG/MKS/VTEX/VPCF。
- 1 套单帧 page-status PNG/MKS/VTEX/VPCF。
- root 中对应的 7 个直接子粒子引用。

与页面无关的 shell、总页数、高亮和 cursor 会按内容更新。追加页面时，现有 item 资源不会因为编号未变而被无意义重写；只会新增该页资源，并更新 root、总页数层和前一末页的 Next 状态。

同一个生成器还会输出独立动态文字 Demo 的资源命名空间：1 张面板、10 张可复用数字纹理、40 个“数字位/数字值”选择粒子，以及 `dynamic_text_demo_root.vpcf`。这些资源不是 `menu_hud_root.vpcf` 的子粒子。

生成器还会输出 `!patlas` 技术验证资源：1 张 PoC 面板、1 个包含 `0–9 + blank` 共 11 个 sequence 的共享 VTEX、4 个字形槽粒子和 `particle_ui_atlas_poc_root.vpcf`。它用于验证 sequence atlas，不属于普通菜单或 `!pspeed` 会话。

生成器还会调用 `generate_particle_text_assets.ps1`。Version 2
`config/authoring/particle_text_ui.json` 中的开发者 `Rows` 决定面板高度和字符容量。生成器输出
1 张固定且完整的面板、每 bank 64 个 sequence 的 micro-bank（当前 3630 字形完整包
实际为 57 个）、每个 bank 1 个无 renderer 的七槽 `segment_bank_M` root、它的 7 个
直接 slot/bank 字形子 VPCF、面板 root、整板预览和 manifest。每行按最大长度自动拆成
1–3 个逻辑七槽文字段。运行时以“文字段 + bank”批处理：一个稳定 bank-root 实体拥有
该组合的全部 7 个槽位，只接收 sequence/可见性 CP 更新，不会每个字形创建一个实体。
完整固定面板是唯一可见背景：没有每段 backdrop，也不挖空面板。该命名空间只属于
`!ptext`。

`resources_src` 是可重复生成的输出。正常客制化不要直接编辑其中的 MKS、VTEX 或 VPCF；下一次生成会覆盖这些修改。

## 运行时 VPCF 拓扑

`menu_hud_root.vpcf` 是 `!pmenu` 所用 ScreenLocked HUD 的入口。它自身绘制静态 shell，并直接拥有：

- 每页的 `menu_page_N_status.vpcf`。
- 每页 6 个 `menu_page_N_item_M.vpcf`。
- 总页数粒子。
- 一个行高亮。
- Previous、Next、Close 三个单帧底部高亮。
- 一个连续光标。

拓扑刻意保持扁平。Source 2 能可靠地将 root 的 CP16/17 和 CP33/34 传给直接子粒子；中间 page container 对孙级粒子的转发并不可靠。

控制点约定：

| 控制点 | 含义 |
| --- | --- |
| CP17.z | 从 1 开始的当前页码 |
| CP34.y | hover：`0` 无目标，`1..6` item，`7..9` Previous/Next/Close |
| CP33.z | 连续光标 X |
| CP34.z | 连续光标 Y |

从视角输入、命中测试、控制点同步到 VPCF 高亮的完整链路见
[菜单交互实现原理](menu-interaction-internals_CN.md)。
把同一协议扩展为三图或 N 图卡片菜单的步骤见
[可复用虚拟光标粒子菜单开发指南](reusable-particle-menu-guide_CN.md)。

页 item 和 page-status 都只有一个真实纹理帧。页可见性通过比较 CP17.z 得到 0/1 alpha mask，不通过切换纹理帧或重启粒子实现。切页只更新 root 控制点，不创建额外网络实体。

`dynamic_text_demo_root.vpcf` 属于独立的 `!pspeed` Demo，不属于菜单会话。CP16.xyz 选择千/百/十位，CP33.z 选择个位，CP17.xy 继续承担生命周期/透明度清理，CP34.x 表示 Demo 缩放。前导空位使用哨兵值 `10`，它不会命中任何 `0..9` 子粒子，因此保持透明。独立服务端会话每 100 毫秒采样水平速度，并且只在四舍五入后的整数变化时写入控制点。

`particle_ui_atlas_poc_root.vpcf` 使用相同的四个 CP 数据分量，但每个槽只有一个粒子。槽粒子的 `C_OP_SetFloat` 把对应 CP 分量写入输出字段 9，也就是 `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`。MKS 将 11 个单帧 sequence 编译为一张共享图集；运行时每 750ms 改变 CP，不创建新实体。

`particle_text_runtime_root.vpcf` 只绘制完整固定面板。插件通过
`ParticleGlyphAtlas` 把 Unicode scalar 映射为 sequence，并按 7 字符段与实际使用的
bank 创建稳定的 `particle_text_runtime_segment_bank_M.vpcf` root。该 root 没有
renderer；它的 7 个直接 `segment_slot_N_bank_M.vpcf` 字形子粒子读取
CP16.xyz、CP17.z、CP33.z、CP34.yz。CP33.xy 表示逻辑文字段中心，CP34.x 表示缩放，
CP17.xy 继续用于清理。CP17.x 的 `1` 是激活标记，bank root 与字形子粒子将其映射为
持久生命周期。bank root 会复用到面板关闭；空槽只是不绘制字形，不再因每个字形变化
反复重建，也不会产生可见的文字 backdrop。

overlay renderer 必须保留 `m_bOnlyRenderInEffecsGameOverlay`、`m_flMinSize` 和 `m_flMaxSize`。生成器会验证它们；缺少尺寸字段时，粒子虽然已联网且输入正常，sprite 仍可能以零尺寸不可见。

`menu_item_1..6` 不在 ScreenLocked root 中，但 Fixed 和 FollowPosition 模式仍直接使用它们。它们还与第一页共享图片，因此 legacy MKS/VTEX/VPCF 兼容集仍然是活动资源，不应误删。

## 模板策略

维护入口分为三层：

1. 菜单数据和样式：通常修改 `config/authoring/menu_definition.json` 并运行 `build_menu.ps1`；只有高级控制才直接编辑完整 `config/runtime/menu_config.json`。
2. 粒子行为变体：增加小型 `*.vpcf.fragment`，并在 `New-MenuParticleDefinition` 中组合。
3. 渲染器拓扑：只有底层 sprite renderer 结构变化时才修改 `sprite.vpcf.tmpl`。

Particle Editor 导出的 VPCF 通常约 1,600 行，因为会序列化大量 schema 默认值。Valve resource compiler 和运行时会补充可省略的默认值，所以本项目模板只保留实际使用的 operator 和字段。普通生成 VPCF 约 149–172 行，root 因为列出子粒子会稍长；MKS 模板为 3–4 行，VTEX 模板约 46 行。

不要把 Particle Editor 的完整默认值导出重新粘回模板。需要新增行为时：

1. 从导出中找出真正改变行为的 operator/字段。
2. 添加最小 fragment，或只增加必要的 renderer override。
3. 重新生成全部资源。
4. 使用 Valve `resourcecompiler` 编译，并用 `resourceinfo` 检查结果。

模板文件的逐项说明见 [tools/templates/README_CN.md](../tools/templates/README_CN.md)。

## 编译与部署

只编译 Source 2 资源：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

正式环境应通过 CS2 Workshop Manager 发布编译 addon，并用 [SwiftlyS2 AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager) 挂载。如果使用 `build_and_deploy.ps1` 发布插件和编译 addon，应跳过全部本地 override 步骤：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
```

`build_source2_assets.ps1` 将源文件同步到：

```text
<CS2>\content\csgo_addons\swift_particle_menu_demo
```

Valve 编译输出位于：

```text
<CS2>\game\csgo_addons\swift_particle_menu_demo
```

Workshop Manager 把编译 addon 打包为 Workshop 资源。把 item ID 加入 AddonsManager `Main.Addons` 后，AddonsManager 会在服务器下载/挂载资源，并参与客户端 addon 下载流程。插件 precache 仍然必须保留，以便 Source 2 在网络序列化材质句柄前把资源视为 resident。

正式环境 `gameinfo.gi` 不要增加本地测试行 `Game csgo/overrides/swift_particle_menu_demo.vpk`。不带参数的 `build_and_deploy.ps1` 和 `tools/install_gameinfo_override.ps1` 只用于明确的本地/直连 override 测试。SwiftlyS2 自身的 `Game csgo/addons/swiftlys2` loader 行是另一层，服务器必须保留。

具体 SearchPath 区分、Workshop Manager 操作和 AddonsManager 配置见 [Workshop 正式部署](workshop-deployment_CN.md)。

### 使用命名配置的限制

`-MenuConfigPath` 会把指定配置传给资源生成/编译，但 `dotnet publish` 会把 `config/runtime/menu_config.json` 发布为插件目录下的平铺文件 `menu_config.json`。因此：

- 推荐做法是把要上线的菜单保存为 `config/runtime/menu_config.json`，完成编译、更新已有 Workshop item，并把同一份运行时配置随 C# 插件部署。
- 如果使用 `menu_config.inventory.json` 生成资源，还必须把同一份文件以文件名 `menu_config.json` 放入插件发布/服务器插件目录，确保运行时标题与画面一致；替换后需要重载插件或重启服务器。
- 同一资源命名空间一次只代表一个菜单版本。多个可独立打开的菜单需要不同资源命名空间和插件路由，不能只复制 JSON。
