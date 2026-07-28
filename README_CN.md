# SwiftParticleMenuDemo

[English](README.md)

SwiftParticleMenuDemo 是一个基于 SwiftlyS2 的 CS2 粒子菜单示例。项目不加载自定义 Panorama XML，而是用 Source 2 粒子、图片材质和服务端输入事件实现贴近 HUD 的菜单。

同一插件现已包含私有四宫格娱乐音效菜单：输入 `!box`，移动鼠标选择图片，按 `E` 或 `Mouse1` 播放随项目提供的音频。完整说明见 [娱乐音效箱](docs/box-sound-feature_CN.md)。

还包含一版服务端权威的单机 21 点 Demo。2026-07-27 已完成当前版本的游戏内
实测，画面、输入、发牌/结算动画、音效和单局流程满足预期。实现、验证边界和
联机扩展说明见 [粒子 21 点 Demo](docs/blackjack-demo_CN.md)。

![CS2 游戏内的娱乐音效箱菜单](docs/images/box-sound-menu-in-game.png)

当前推荐入口是玩家在聊天框输入：

```text
!pmenu
```

玩家必须存活。菜单打开后，移动鼠标控制光标，按 `E` 或 `Mouse1` 确认，按 `R` 或 `Esc` 关闭；底部的 Previous、Next 和 Close 也可以直接点击。

> 当前仓库是菜单框架和资源流水线示例。大多数开发者只需修改 `menu_definition.json`，并在 `src/MenuActions.cs` 的 `RegisterMenuHandlers()` 注册叶子回调；分页、子菜单跳转和 Source 2 资源由工具自动生成。新项目请从 [十分钟快速开始](docs/getting-started_CN.md) 进入。

> 项目对“存在实现、自动化通过、资源编译通过、游戏内通过”采用不同证据
> 等级。当前证据边界和整体设计见 [技术白皮书](docs/technical-whitepaper_CN.md)。

## 游戏内效果

| 第 1 页：item 高亮 | 第 2 页：底部操作高亮 |
| :---: | :---: |
| ![Swift Particle Menu 第 1 页，Loadout item 处于高亮状态](screenshoot_1.png) | ![Swift Particle Menu 第 2 页，Close 操作处于高亮状态](screenshoot_2.png) |

## 当前功能

- `!bj` / `!blackjack` 打开已通过当前单机游戏内验收的 21 点 Demo；牌面、点数和结算状态通过 sequence atlas 原地更新。
- `!smb` 打开 60 Hz 定帧 Super Mario Bros. 小游戏；私有本地流程已接入原版 WORLD 1-1 和 17 类事件音效，4× 局部像素载体渲染与重复关闭清理已于 2026-07-28 通过单客户端实机复测。未安装本地素材时仍由显式 gate 拦截，可独立运行 `smb_core_test`。详细实现边界和验收清单见 [SMB 功能状态](docs/smb-implementation-status_CN.md)。
- 21 点包含发牌/结算动画、事件同步音效、独立胜负徽章和 `PLAY AGAIN?` 结算提示；规则状态机与粒子渲染会话保持分离。
- `!box`、`.box` 或 `box` 打开只向操作者传输的四宫格音效菜单，包含四张图片和由 MP3 编译得到的 VSND 音频。
- Box Sound HUD 使用一个 ScreenLocked 根粒子；CP33/CP34 传递光标与 hover 状态，运行时仅同步发生变化的控制点。
- Breakout 武器箱掉落、碰撞追踪和按键交互逻辑已经保留；当前直接打开模式下默认禁用。
- `!pmenu` 打开跟随玩家视角的 ScreenLocked 粒子 HUD；聊天命令会被插件消费，不会发送给其他玩家。
- 开发者提供菜单树；`children` 自动成为子菜单，叶子节点自动生成回调 stub。工具会生成每页 6 行、子菜单返回路径和不可见禁用补位，最多 64 页。
- 鼠标/视角移动驱动连续光标，`E` 或 `Mouse1` 激活当前目标，`R` 或 `Esc` 关闭。
- 可选 W/S 导航；默认关闭，因此菜单打开时不会冻结玩家移动。
- 提供 Fixed、FollowPosition 和内置粒子回退模式，便于调试输入、实体和资源问题。
- 菜单粒子只向打开菜单的玩家传输。
- 自定义粒子和材质通过 `OnPrecacheResource` 注册；客户端和服务端都必须安装相同资源。
- 菜单内容、图片、VTEX、MKS、VPCF 都可由配置和模板重复生成。

ScreenLocked 模式只创建一个网络根粒子。根粒子直接挂载静态外框、每页状态、所有 item、总页数、高亮、底部高亮和光标子粒子。CP17.z 表示页码，CP34.y 表示 hover 目标，CP33.z/CP34.z 表示连续光标位置。详细资源结构见 [菜单资源生成器](docs/menu-resource-generator_CN.md)。

## 玩家使用

1. 加入服务器并保持存活。
2. 在聊天框输入 `!pmenu`。
3. 移动鼠标，将光标移到 item 或底部操作上。
4. 按 `E` 或 `Mouse1` 确认。
5. 按 `R` 或 `Esc` 随时关闭。

聊天入口兼容 `!pmenu`、`.pmenu`、`pmenu`、`!swift_particle_menu` 和 `.swift_particle_menu`，但文档、服务器提示和后续开发统一推荐 `!pmenu`。

音效菜单使用 `!box` 打开；选择图片后按 `E` 或 `Mouse1` 播放，按 `R` 或 `Esc` 关闭。

21 点使用 `!bj` 打开；移动光标选择 `HIT` 或 `STAND`，按 `E` 或
`Mouse1` 确认。结算后左侧目标开始新一局，右侧目标关闭牌桌。

## 命令

| 命令 | 用途 |
| --- | --- |
| `!bj` / `!blackjack` / `bj` / `blackjack` | 打开服务端权威的单机 21 点 Demo |
| `!box` / `.box` / `box` | 打开私有四宫格娱乐音效菜单 |
| `!pmenu` | 推荐的玩家聊天入口，打开自定义 ScreenLocked 菜单 |
| `pmenu` / `swift_particle_menu` / `swift_particle_menu_hud` | 控制台/raw command 入口，打开相同的自定义 ScreenLocked 菜单 |
| `swift_particle_menu_fixed` | 打开固定在世界中的旧式面板 |
| `swift_particle_menu_follow` | 跟随玩家位置，但保留打开时的朝向 |
| `swift_particle_menu_builtin` / `swift_particle_menu_builtin_hud` | 用内置粒子测试 ScreenLocked 输入链路，不依赖自定义材质 |
| `swift_particle_menu_builtin_fixed` / `swift_particle_menu_builtin_follow` | 用内置粒子测试其他跟随模式 |
| `swift_particle_menu_prev` / `swift_particle_menu_next` | 调试：切换当前 item |
| `swift_particle_menu_confirm` | 调试：确认当前目标 |
| `swift_particle_menu_close` | 关闭当前菜单 |
| `swift_particle_menu_test` / `swift_particle_menu_overlay_test` | 粒子和 overlay 定位测试 |
| `!patlas` / `patlas` | 独立 sequence-atlas PoC；运行时循环切换同一 VTEX 中的数字和空白 sequence |
| `patlas_layout [x y scale\|reload]` | 查看、实时调节或重新加载 atlas PoC 的位置和缩放 |
| `!ptext` / `ptext` | 打开独立的可配置信息面板 |
| `ptext_set <rowId> <文字>` / `ptext_auto [rowId]` | 覆盖指定现有行，或恢复一行/全部行的数据源 |
| `ptext_layout [x y scale\|reload]` | 查看、实时调节或重新加载 Particle Text 的位置和缩放 |

## 配置分层

不要把三类配置混在一起：

| 修改目标 | 修改位置 | 是否需要重新生成/部署 |
| --- | --- | --- |
| 菜单标题、菜单树和视觉样式 | `menu_definition.json` | 执行 `tools/build_menu.ps1`；自动生成分页、子菜单跳转、补位、配置、资源和预览 |
| 高级烘焙样式和生成页面 | `menu_config.json` | 高级路径；需要重新生成并部署资源 |
| 菜单位置、尺寸、光标灵敏度、W/S、网络阈值 | SwiftlyS2 插件目录中的 `config.jsonc` | 自动热重载；部分布局值需关闭并重开菜单 |
| 叶子 item 被选中后执行的功能 | `src/MenuActions.cs` 的 `RegisterMenuHandlers()` | 需要重新构建并部署插件 |
| 音效箱音频路径、交互距离、生命周期和广播方式 | `box_sounds.json` | 配置变更需重新构建/部署插件；MP3 变化还需重新编译 Source 2 资源 |
| 动态文字面板和字符包 | `particle_text_ui.json` | 重新生成、编译和部署资源；生成的 manifest 随插件发布 |
| 新的粒子行为或渲染器结构 | `tools/templates` 和生成脚本 | 需要生成、编译并部署资源 |

日常增加 item、换文案或增加页面时，不要手改 `resources_src` 下的 MKS、VTEX、VPCF；这些都是可再生输出。也不需要修改粒子模板。

## 运行时配置

插件首次加载时会通过 SwiftlyS2 配置服务创建 `config.jsonc`，并监听文件变化。日志中的 `Particle menu config loaded from ...` 会显示实际路径。

```jsonc
{
  "ParticleMenu": {
    "Hud": {
      "ItemScale": 0.18,
      "HighlightScale": 0.18,
      "ItemX": 0.0,
      "TopY": 1.35,
      "PanelY": 0.10,
      "PanelScale": 0.44,
      "ItemSpacing": 0.54,
      "HighlightYOffset": 0.0,
      "CursorSensitivityX": 0.042,
      "CursorRowsPerPitchDegree": 0.20,
      "CursorXLimit": 0.66
    },
    "World": {
      "ScreenDistance": 72.0,
      "WorldDistance": 115.0,
      "ItemHalfWidth": 32.0,
      "ItemHalfHeight": 4.2,
      "ItemSpacing": 8.2,
      "HighlightDepthOffset": 0.65,
      "MaxInteractDistance": 260.0
    },
    "Input": {
      "EnableWsNavigation": false
    },
    "Network": {
      "CursorXStep": 0.004,
      "CursorRowStep": 0.02,
      "CursorSyncIntervalMs": 15,
      "TransmitRefreshIntervalMs": 1000
    }
  }
}
```

光标灵敏度主要由两个值控制：

- `CursorSensitivityX`：水平灵敏度，值越大移动越快；有效范围 `0.001–0.25`。
- `CursorRowsPerPitchDegree`：垂直灵敏度，值越大跨行越快；有效范围 `0.01–1.0`。
- `CursorXLimit`：水平活动范围，不是灵敏度。

灵敏度、活动范围、输入和网络阈值会在下一次 tick 应用于已经打开的菜单。HUD 布局和 World 参数在打开菜单时保存为会话快照，修改后需要关闭并重新输入 `!pmenu`。

## 独立动态文字 Demo

输入 `!pspeed` 打开只向当前玩家传输的独立 overlay，实时显示玩家水平速度；再次输入 `!pspeed`，或按 `R`/`Esc` 关闭。

该 Demo 有意与 `!pmenu` 分离：它在 `src/DynamicTextDemo.cs` 中拥有自己的命令、会话字典、粒子根、生成面板/数字资源、Tick 更新、传输过滤和清理生命周期。普通菜单不会创建或更新任何速度实体。

服务端每 100 毫秒采样一次，将结果四舍五入并限制为 `0–9999`，而且只有显示整数变化时才更新四个控制点分量。固定 VPCF 树包含“4 个数字位 × 10 个可复用数字选择器”；更新数值不会创建新实体。详见 [粒子实验与验证](docs/particle-experiments_CN.md)。

信息面板没有鼠标、hover 或选择行为。独立的 `dynamic_text_demo.json` 控制屏幕位置、缩放、采样间隔和最大值。可用 `pspeed_layout <x> <y> <scale>` 实时调节已打开的面板；编辑文件后执行 `pspeed_layout reload` 重新加载。

## Sequence Atlas 技术验证

输入 `!patlas` 打开独立图集 PoC。面板会每 750ms 循环显示 `0123`、`1234`、……、`9012` 和一个全空白步骤，而且整个过程不会重建粒子实体。

该 PoC 使用一个共享数字 VTEX 和四个字形槽。每个槽通过 `C_OP_SetFloat` 将 CP 分量写入 `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`（属性 9）。资源拓扑从 `!pspeed` 的 41 个粒子系统缩减为 5 个。完整成功/失败判定见 [粒子实验与验证](docs/particle-experiments_CN.md)。

独立的 `particle_atlas_poc.json` 控制位置与缩放，默认 `X=0、Y=0、Scale=0.45`，即屏幕居中。面板打开时可执行 `patlas_layout <x> <y> <scale>` 实时调整；编辑 JSON 后执行 `patlas_layout reload`。这些设置不读取也不修改 `dynamic_text_demo.json`。

## 单机 21 点 Demo

> **状态：单机 Demo 已通过当前版本游戏内验收。** 2026-07-27 已确认画面、
> 输入、动画、音效与胜负结算流程满足预期；联机对战、系统化规则边界测试、
> 双客户端隔离和性能基准不包含在本次验收中。

输入 `!bj` 打开单机 21 点。庄家暗牌使用牌背 sequence，`HIT`、`STAND`、
点数与结算均在已有粒子实体上更新，不会每次操作都重建 HUD。当前支持自然
Blackjack、A 的 1/11 点换算、爆牌、庄家补牌和 Push；暂不包含下注、分牌、
加倍和保险。

牌面来自 CC0 素材并由 `tools/generate_blackjack_assets.ps1` 转换。
每名玩家的画面使用 7 个私有持久粒子实体，最多显示双方各 8 张牌。规则状态机
与渲染会话已分离，双人对战的 Match、回合、断线重连和公平随机方案见
[粒子 21 点 Demo](docs/blackjack-demo_CN.md)。

## 通用 Particle Text Runtime

输入 `!ptext` 打开独立的可配置信息面板。开发者可以自由新增、删除和排序
`Rows`；速度、名称、等级和 SteamID 只是示例。`ptext_set <rowId> <文字>` 覆盖
指定现有行，`ptext_auto [rowId]` 恢复一行或全部行的数据源。

![CS2 游戏内的可配置信息面板](docs/images/information-panel-in-game.png)

生成器根据行数计算面板高度。每个内部文字根提供 7 个字形槽；一行可配置
1–21 个 Unicode 字形，并自动拆成 1–3 个文字根。运行时只更新已有实体的控制点，
不会按刷新频率重建实体。完整流程见
[Particle Text Runtime](docs/particle-text-runtime_CN.md)。

默认完整字符包使用 `tools/charset/` 中的 3500 常用汉字及英文、数字、
中英文标点和常用符号（源自 [wy-luke/All-Chinese-Character-Set](https://github.com/wy-luke/All-Chinese-Character-Set)，感谢），
生成到 57 个自动分片、每个 64-sequence 的字形 bank。运行时只为
实际使用的“文字段 + bank”创建 `segment_bank_M` root；每个无 renderer 的 root 直接拥有
7 个字形子粒子。完整固定面板是唯一背景，不挖空文字区域，也没有每段 backdrop。开发者
只需为生僻字或特殊符号填写补充字符；插件仍直接传入普通字符串。

## 客制化菜单

内容优先的开发建议直接运行或双击 `menu-studio.cmd`。本地可视化设计器同时覆盖可交互 `!pmenu` 和非交互 `!ptext` 信息面板，提供实时预览、自动分页/字形收集、安全主题预设、约束校验、一键生成工程和 C# handle stub。详见 [Swift Particle Menu Studio](docs/menu-studio_CN.md)。

开发者从这里开始：

- [技术白皮书](docs/technical-whitepaper_CN.md)：统一说明问题、架构、控制点协议、同步、生命周期、动态文字和复现边界。
- [十分钟快速开始](docs/getting-started_CN.md)：从设计、回调、动态文字到验证/部署的一条最短路径。
- [Swift Particle Menu Studio](docs/menu-studio_CN.md)：无需编辑布局、PNG、VTEX 或 VPCF，直观设计交互菜单和动态信息面板。
- [菜单交互实现原理](docs/menu-interaction-internals_CN.md)：视角输入如何变成虚拟光标、hover 控制点、粒子高亮和去重点击。
- [可复用虚拟光标粒子菜单](docs/reusable-particle-menu-guide_CN.md)：当前复用边界、三图菜单教学和推荐的数据驱动架构。
- [菜单客制化教程](docs/menu-customization-guide_CN.md)：改文案/样式、增加页面、接入 item 动作、调光标、生成和部署。
- [菜单客制化教程](docs/menu-customization-guide_CN.md#代码集成-api)：菜单树、回调注册、代码打开/关闭和 `!ptext` API。
- [离线菜单预览](docs/menu-preview_CN.md)：不启动 CS2，直接检查生成菜单、分页、hover、cursor 和场景对比度。
- [粒子实验与验证](docs/particle-experiments_CN.md)：`!pspeed` 的限频数字 HUD 与 `!patlas` 的 sequence-atlas 技术验证。
- [Particle Text Runtime](docs/particle-text-runtime_CN.md)：配置完整常用字符包、调用运行时编码器，并按需补充生僻字符。
- [Workshop 正式部署](docs/workshop-deployment_CN.md)：通过 CS2 Workshop Tools 发布资源，搭配 SwiftlyS2 AddonsManager 分发，不为本菜单修改 `gameinfo.gi`。
- [菜单资源生成器](docs/menu-resource-generator_CN.md)：PNG、MKS、VTEX、VPCF 的生成规则和运行时拓扑。
- [Source 2 模板说明](tools/templates/README_CN.md)：只有增加粒子行为时才需要阅读。

最快的开发流程是：

```powershell
# 1. 打开 Menu Studio，可视化编辑内容
.\menu-studio.cmd
# 2. 在浏览器中点击“生成工程”
# 3. 实现生成的交互菜单/动态文字 stub
# 4. 发布/编译，但不安装本地 override VPK，也不写 gameinfo.gi
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
# 5. 用 CS2 Workshop Manager 发布 addon，并把 ID 加入 AddonsManager
# 6. 部署插件，按需重启/重载，再用 !pmenu 验证
```

## 离线预览

不进服务器，直接生成当前资源并打开交互式浏览器预览：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\preview_menu.ps1
```

预览器组合真实生成 PNG layer，支持鼠标 hover、选择、Previous/Next/Close、缩放调节和自定义游戏截图背景。输出为 `build/menu-preview/index.html`，不需要本地 Web server 或网络连接。参数和精度边界见 [离线菜单预览](docs/menu-preview_CN.md)。

## 一键项目验证

提交或部署前，运行以下命令验证当前菜单、嵌套菜单示例、资源源文件生成和
C# 插件构建。它不会部署到服务器：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\verify_menu.ps1
```

默认会生成菜单与 Blackjack 的 PNG/MKS/VTEX/VPCF 源资源，但跳过 3,000+
Particle Text 字形 PNG。只检查配置/API/编译时追加
`-SkipAssetGeneration`；修改 `particle_text_ui.json` 后需要完整字形生成时
追加 `-IncludeParticleTextAssetGeneration`。

自动化通过不代表 ResourceCompiler、部署、双客户端隔离、生命周期或性能
已经通过；当前证据边界见 [技术白皮书](docs/technical-whitepaper_CN.md)。

## 只生成或编译资源

生成仓库内的 PNG、MKS、VTEX 和 VPCF 源文件：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

同步到 CS2 addon content 并用 Valve `resourcecompiler.exe` 编译：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

资源构建默认是增量的：内容未变化的源文件和编译输出会保留；没有变化时跳过 resource compiler。需要完整重编译时使用 `-ForceAssetRebuild`，排查编译问题时加 `-VerboseAssetCompiler`。

## 构建插件

```powershell
dotnet build .\SwiftParticleMenuDemo.csproj
```

输出目录为 `build/`。

## 构建和部署

### 正式环境：Workshop + AddonsManager（推荐）

正式资源分发应使用 CS2 Workshop Tools 和 [SwiftlyS2-Plugins/AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager)。不要在客户端或服务器 `gameinfo.gi` 中增加本项目的本地 override-VPK SearchPath。

构建并部署插件/编译 addon，同时跳过全部本地 override 步骤：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
```

然后在 CS2 Workshop Tools 的 Workshop Manager 中发布或更新 `swift_particle_menu_demo`，并把得到的 Workshop item ID 配置到：

```text
game/csgo/addons/swiftlys2/configs/plugins/AddonsManager/config.jsonc
Main.Addons
```

Workshop 分发粒子/材质资源；`SwiftParticleMenuDemo` C# 插件及其运行时 `menu_config.json` 仍需单独部署到服务器。完整步骤、AddonsManager 命令和更新流程见 [Workshop 正式部署](docs/workshop-deployment_CN.md)。

### 仅本地 Override 测试

不带参数运行脚本只适合明确需要的本地/进服 override 测试：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

默认流程会生成 `game/csgo/overrides/swift_particle_menu_demo.vpk`、复制到配置的专用服务器，并在两端 `gameinfo.gi` 的 `Game csgo` 之前加入：

```text
Game    csgo/overrides/swift_particle_menu_demo.vpk
```

Workshop 正式部署不要使用这条本菜单 SearchPath。如果之前本地测试遗留了该行，应在验证 Workshop 分发前删除，避免旧 override 覆盖 Workshop 版本。它不包括 SwiftlyS2 自身必须的 loader 行 `Game csgo/addons/swiftlys2`；服务器仍需保留后者。

其他本地构建参数：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ServerRoot F:\csgoserver_win\cs2 -Cs2Root "F:\Program Files (x86)\Steam\steamapps\common\Counter-Strike Global Offensive"
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ForceAssetRebuild -VerboseAssetCompiler
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -IncludeLegacyAssets
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -IncludePrivateSmb
```

用户提供的 SMB 私有图像、关卡与音效资源默认不会进入 VPK。`-IncludePrivateSmb`
只用于素材所有者自己的本地客户端/服务器联调，不得用于 Workshop 或公开部署。

修改本地 override VPK 或 `gameinfo.gi` 挂载后，需要重启对应客户端/服务器。Workshop 正式部署则由 AddonsManager 为服务器和连接客户端下载并挂载同一个 Workshop 资源。

## 当前边界

- 这不是真正的 Panorama UI，没有 DOM 和客户端布局引擎；光标是由服务端虚拟坐标驱动的粒子。
- 21 点当前是已完成单机游戏内验收的无筹码庄家 Demo；双人 Match、匹配、回合超时和持久化结算尚未实现，系统化边界规则与性能测试仍待补充。
- 私有 SMB 小游戏当前启用原版 WORLD 1-1；无 tile 拼缝渲染和重复关闭无残留已通过单客户端实机复测，完整通关、双客户端隔离及其余已抽取关卡仍待后续实现或验收。
- Particle Text Runtime 最多支持 8 个开发者行、每行 21 个 Unicode 字形，并使用
  构建期项目字形子集。无界任意字符串、运行时新纹理、段落和自动换行仍不属于
  Particle 方案的能力范围。
- 运行时粒子拓扑仍固定每页 6 个槽位，但 `build_menu.ps1` 会自动分页并添加透明禁用补位，普通开发者无需处理该约束。
- 运行时使用稳定 item ID，并统一从 `src/MenuActions.cs` 的注册表分发。字符串选项会自动派生 ID；显示标题可能改名时应使用显式对象 `id`。有 `children` 的节点仅导航，不会调用 handler。
- 当前资源命名空间只代表一个自定义菜单。命名配置可以替换这套菜单，但多个可同时寻址的独立菜单需要新的资源命名空间、粒子常量、预缓存项和命令路由。
- `resources_src` 是生成结果，`tools/templates` 才是 Source 2 文本资源结构的源模板。
