# Particle Text Runtime v2：可配置信息面板

> 当前实现采用“透明静态文字层 + 动态字形段”：标题、标签和页脚被合并为一张透明文字贴图，只有实时值使用 CP 驱动字形段；没有不透明背景面板。静态文字层和动态行共享同一套 text-space CP33/CP34 布局契约，既避免漂移，也不会让每个固定中文字符跨字库 bank 生成粒子实体。

## 设计目标

`!ptext` 是独立于 `!pmenu`、`!pspeed` 和 Panorama XML/VSS/VJS 的非交互
Particle HUD。开发者设计的是一个逻辑面板和任意 `rows[]`，不是“一个槽对应一张
菜单”，也不是固定四行：

- 可以新增、删除和排序信息行；
- 每行有固定标签、稳定字段 ID、数据来源和独立刷新策略；
- 面板高度、行间距、动态文字实体和控制点位置由生成器计算；
- 固定标签烘焙进面板 PNG，动态值使用 sequence atlas；
- 每个内部文字段支持 7 个 Unicode 字形，一行可配置 1–21 字符，生成器自动拆成
  1–3 个段。

因此速度、名称、等级和 SteamID 只是默认示例。开发者可以删掉它们，换成积分、
连杀、队伍、服务器状态或其他业务字段。

## 游戏内效果

![CS2 游戏内的可配置信息面板](images/information-panel-in-game.png)

## 推荐工作流

运行 `menu-studio.cmd`，选择“信息面板”：

1. 编辑固定标题、说明、底部文案和主题。
2. 用右侧 `＋` 增加行，或删除、排序现有行。
3. 为每行配置：
   - `字段 ID`：插件代码使用的稳定键；
   - `插件数据来源`：速度、玩家名称、SteamID64、固定值或自定义；
   - 标签字号、标签对齐；
   - `预览内容`：用于 Live Preview；固定值直接使用它，自定义插件无返回值时把它
     作为默认内容；
   - `数据类型`、`最大字符数`、内容对齐、刷新方式；只有“按间隔轮询”才使用
     刷新毫秒；
   - `字符包外的补充字符（可选）`：只填写完整常用字符包没有覆盖的生僻字或
     特殊符号。
4. 中央 Live Preview 会调用与“生成工程”相同的生成器，直接显示
   `build/previews/particle_text_runtime.png`，不是 CSS 仿真。
5. 点击“生成工程”，再编译、部署 Source 2 `*_c` 与插件 DLL。

命令行也可以直接运行：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_particle_text_assets.ps1
```

## v2 配置模型

`config/authoring/particle_text_ui.json` 由 Studio 生成。关键结构如下：

```json
{
  "Version": 2,
  "ResourceName": "particle_text_runtime",
  "FontSize": 39,
  "CharacterSetPreset": "full-common",
  "GlyphCorpusFiles": [
    "tools/charset/symbols.txt",
    "tools/charset/3500.txt"
  ],
  "MaximumSequences": 4096,
  "Layout": { "X": 0, "Y": 0, "Scale": 0.45 },
  "Panel": {
    "Title": "PLAYER INFORMATION",
    "Subtitle": "LIVE PLAYER DATA",
    "Footer": "PARTICLE HUD · SERVER CONTROLLED",
    "StylePreset": "midnight-blue",
    "BackgroundOpacity": 1.0
  },
  "Rows": [
    {
      "Id": "speed",
      "Label": "速度",
      "Source": "player_speed",
      "DataKind": "integer",
      "Sample": "250",
      "LabelFontSize": 24,
      "LabelAlignment": "Left",
      "MaxCharacters": 4,
      "SegmentCount": 1,
      "Alignment": "Right",
      "ExtraGlyphs": "",
      "RefreshMode": "Poll",
      "UpdateIntervalMs": 250
    },
    {
      "Id": "player_name",
      "Label": "玩家名称",
      "Source": "player_name",
      "DataKind": "text",
      "Sample": "PlayerA",
      "LabelFontSize": 24,
      "LabelAlignment": "Left",
      "MaxCharacters": 14,
      "SegmentCount": 2,
      "Alignment": "Right",
      "ExtraGlyphs": "",
      "RefreshMode": "Once",
      "UpdateIntervalMs": 1000
    }
  ]
}
```

当前透明静态文字层不生成底色或投影；`Panel.BackgroundOpacity` 仅为兼容旧项目保留，Designer 会固定导出为 `0`。标题、固定标签与页脚在同一透明贴图中，动态文字仍独立通过字形段更新。

`FontSize` 是动态内容（例如 `250`、`PlayerA`）共用的 64×64 字形源图字号，不是游戏屏幕像素；`Rows[].LabelFontSize` 仅控制固定标签（例如“速度”）。两者使用同一个 `FontFamily`，但字号可独立配置。当前默认组合 `FontSize=39`、`TextScale=0.045` 经过校准，在游戏内视觉上约等于 `LabelFontSize=24`。由于动态内容共用一套粒子字库，`FontSize` 是全局设置；修改后需点击“生成工程”重新烘焙字形资源。

`SegmentCount` 由 Studio 根据 `MaxCharacters` 自动生成，不需要开发者计算。
当前限制为最多 8 行、每行最多 21 个 Unicode 字形、最多 4096 个全局字形 ID。
生成器使用 64×64 的带透明边界字形帧，**每个物理 bank 固定 64 个 sequence**；
当前 3630 字形的完整常用包实际生成 **57 个 bank**，不是 5 个大 bank。插件和
业务代码仍只处理普通字符串。小 bank 能控制活动 sequence 表和纹理成本，避免旧版
512×512 帧令客户端展开超大纹理并显著降低 FPS。

JSON 中 `Sample` 对应 Studio 的“预览内容”，`ExtraGlyphs` 对应“字符包外的
补充字符”。`LabelAlignment` 控制固定标签，`Alignment` 控制右侧动态内容，
两者互不影响。固定标签下方不会再烘焙字段 ID、字符上限等开发调试信息；这些内容
只在 Studio 的内容结构区域显示。

每行的 `RefreshMode` 控制数据源调用：

| RefreshMode | 行为 |
| --- | --- |
| `Once` | 面板打开时读取一次，之后保持不变 |
| `Poll` | 按 `UpdateIntervalMs` 轮询；新字符串不变时不写任何粒子控制点 |
| `Push` | 打开时显示 `Sample`，之后只接受 `ptext_set` 或插件主动更新 |

默认速度行使用 `Poll/250ms`，玩家名和 SteamID 使用 `Once`，自定义行使用
`Push`。因此一个打开后内容不再变化的信息菜单不会持续刷新粒子。

## 插件端数据绑定

内置 `Source`：

| Source | 运行时值 |
| --- | --- |
| `player_speed` | 玩家水平速度 |
| `player_name` | `IPlayer.Name` |
| `steamid64` | `IPlayer.SteamID` |
| `literal` | 配置中的 `Sample` |
| `custom` | `BuildCustomParticleTextRowValue(player, rowId)` |

Studio 会输出：

```text
build/menu-authoring/ParticleTextBinding.generated.cs.txt
```

开发者只需把自定义字段的 switch case 实现到
`src/ParticleTextRowValues.cs`。面板实体、每行的 1–3 个文字段实体、控制点编码、
更新节流、owner-only transmit、断线/卸载清理都由
`src/ParticleTextDemo.cs` 处理。

运行时命令：

```text
!ptext
ptext_set <rowId> <text>
ptext_auto [rowId]
ptext_layout
ptext_layout <x> <y> <scale>
ptext_layout reload
```

`ptext_layout reload` 会重载全局 manifest 契约。它会先原子关闭所有已打开的信息
面板，再重新打开执行命令者的面板，避免任何会话继续使用旧 manifest 的 VPCF/字库映射。

`ptext_set` 只覆盖指定行，不会重建面板；`ptext_auto` 恢复该行或全部行的数据源。
插件事件可以在游戏线程调用
`TryPushParticleTextRowValue(playerSlot, rowId, text)` 主动更新 `Push` 行。

## 运行时粒子拓扑

一个逻辑面板会话包含：

- 1 个 `${ResourceName}_root.vpcf`：只绘制透明的固定文字层（标题、标签、页脚），不绘制背景；
- 每个 7 字符逻辑文字段按实际使用的字库创建并复用稳定的
  `${ResourceName}_segment_bank_M.vpcf` 银行根；一个根对应一个“文字段 + bank”组合，
  根本身没有可见 renderer；
- 每个银行根有 7 个直接 `segment_slot_N_bank_M` 字形子粒子；空白槽或不属于该 bank 的
  槽位保持透明；
- 当前完整常用包共享 57 个、每个 64-sequence 的字形 VTEX bank。

这是一种“每文字段 / 每 bank”的批处理结构，**不是每个字形创建一个网络实体**。
根粒子是透明固定文字层：不再有 segment backdrop 或不透明面板。动态文字在固定文字层之上
稳定渲染，由跨 collection 的 `m_flDepthSortBias` 排序保证——固定文字根 VPCF 使用 `+10`
（先绘制、在底层），银行根使用 `−10`（后绘制、在上层）。文字变化只更新保留银行根的
控制点，不会因每个字符变化而创建、停止或替换粒子实体。

一个 `CParticleSystem` 的 CP 契约仍只有 7 个字形：

| 数据 | CP 分量 |
| --- | --- |
| 字形 1–3 | CP16.xyz |
| 字形 4 | CP17.z |
| 字形 5 | CP33.z |
| 字形 6–7 | CP34.yz |
| HUD X/Y | CP33.xy（文字段中心） |
| HUD 缩放 | CP34.x |
| CP17.x | 透明固定文字根：持久生命周期；银行根：激活标记 `1` |
| CP17.y | 共享 alpha/清理分量 |

Particle Text 在 `Start` 前写入并复制服务端 CP。透明固定文字根直接使用持久生命周期；银行根和字形
VPCF 会把 CP17.x = `1` 映射为持久生命周期，其他激活值会使根 decay。关闭时统一清理路径会
先结束粒子，再删除服务端实体。

超过 7 字的行仍按逻辑文字段计算位置与 CP 映射。一个文字段可以命中多个 atlas
bank，但只为当前值真正使用到的 bank 保留 live batch；后续会更新保留 batch 的
sequence/可见性 CP，并移除已不再使用的 bank。这样玩家依次输入不同 CJK bank 的
文本时，会话实体不会持续增长，也不会触发每字 Stop/Start。每个粒子的稳定槽位偏移
在 VPCF 生成时烘焙。

动态文字段使用 text-space 坐标体系：位置和槽偏移统一除以 `TextScale`（通常约 0.045）
后写入 CP33.xy。字形槽 VPCF 通过 REMAP 将烘焙的槽偏移加上 CP33.x 得到最终渲染位置。
面板根 VPCF 的 `m_flCenterXOffset` / `m_flCenterYOffset` 已配置 slope=1 的 REMAP
（映射范围 [-1000, 1000]），运行时直接传入原始 `layout.X` / `layout.Y`（不除以
TextScale），由 VPCF 侧的 REMAP 处理到 overlay 坐标空间。

`ptext_layout` 重定位面板时，面板根 CP33.xy 更新为 `(layout.X, layout.Y)`，动态文字段
更新为 `((layout.X+row.X)/ts, (layout.Y+row.Y)/ts)`；由于面板根 VPCF 的 REMAP 与
文字段 VPCF 的 REMAP 使用同一斜率，两者在 overlay 中的偏移量保持同步，不会漂移。

多段行根据 `Alignment` 分别计算 segment 偏移：Left 模式下首段中心在 `row.X`，
后续段依次右移 `SegmentAdvance`；Right 模式下末段中心在 `row.X`，前续段依次左移；
Center 保持对称分布。`TextScale` 控制 CP34.x 的单粒子尺寸倍率（文字段
`layout.Scale * TextScale`，面板根 `layout.Scale`）。

### Overlay 坐标系统原理

信息面板通过 `C_OP_SetControlPointToPlayer` 跟随玩家视角，渲染在 CS2 的效果
覆盖层（effects game overlay）中。面板的屏幕位置由 CenterOffset 决定：

```
玩家眼睛位置  ──投影──▶  覆盖层虚拟平面（距相机 D 单位）
                              │
                    CenterOffset 平移 ◀── CP33.xy
                              │
                              ▼
                         屏幕可见区域
```

覆盖层使用自己的长度单位，不是像素也不是百分比。一个基准是 `m_flMinSize`：
面板设为 0.45 单位。实测确定覆盖层可见范围约为 X∈[-2, 2]、Y∈[-1.1, 1.1]
（16:9 屏幕下 X 比 Y 宽约 1.78 倍）。

因此 `ptext_layout` 的 X 参数的含义是"以覆盖层单位表示的从屏幕中心的水平偏移量"。
X=-2 表示面板左边缘贴屏幕左边界，X=2 贴右边界。Y=1 贴上边界，Y=-1 贴下边界。

REMAP 的 `[-5,5]` 或 `[-1000,1000]` 只是 CP 值的钳位保护，不决定可见范围。
可见范围由 CS2 引擎内部的覆盖层投影管线决定（相机 FOV 和虚拟渲染平面距离），
这些参数不暴露在 VPCF 中，因此坐标映射只能通过游戏内实测标定。

## 完整中英文常用字符包

默认 `full-common` 包会读取相邻项目的 `source/symbols.txt` 与 `source/3500.txt`，
生成 3630 个去重字形：空白和 fallback、大小写英文字母、数字、中英文标点、常用
符号以及 3500 常用汉字。任意英文单词和这些常用汉字的任意组合都可直接由插件
`SetText` 显示，不需要开发者逐行列字。

生僻字或项目专用符号放进 `ExtraGlyphs`，生成器会追加到稳定字符包之后。仍未收录
的 Unicode 标量显示为 `?`。更改面板行、标签或预览值时，字形指纹缓存会复用现有
3630 张 PNG；只有字符包、字体、颜色或补充字符改变时才重画字形并重编译 bank。
旧版每个 bank 包含最多 1024 张 512×512 帧，客户端展开成本过高，而且
ResourceCompiler 会因无法装入透明边界而强制 alpha crop。当前 64×64 / 64-sequence
的 micro-bank 保留正常透明边界，运行时按逻辑 512px 画布补偿缩放，避免文字覆盖并
大幅降低 overlay 纹理成本。

当前 3630 张 64×64 源码 PNG 合计约 2.4 MB。发布这些字表或相关字体前仍应由
项目维护者确认上游资源的再分发授权。

## 生成结果

- `config/runtime/particle_text_ui_manifest.json`：字形映射、面板布局、每行坐标，以及为未来纯字形渲染预留的 `StaticTexts`（标题/标签/页脚的预编码序列 `EncodedSequences`）；
- `${ResourceName}_panel.png/.vtex`：透明固定文字层；
- `${ResourceName}_glyphs_bank_1..57.vtex`：当前完整常用包的分片动态字形图集，
  每个 bank 64 个 sequence；
- `${ResourceName}_root.vpcf`：透明固定文字根；
- 57 个无可见 renderer 的 `${ResourceName}_segment_bank_M.vpcf` 银行根，及其 7 槽字形
  子粒子 VPCF；
- `build/previews/particle_text_runtime.png`：包含全部行示例的最终生成预览。

这些 `resources_src` 文件是可重复生成的产物，不应手工修改。

## 客制化建议

- `MaxCharacters` 应贴近真实上限：1–7 字为 1 段、8–14 字为 2 段、15–21 字为 3 段。
- 只有会变化的字段才选 `Poll` 或 `Push`，并设定合理周期；字符串未变化时不会发送
  新的批次 CP 数据。
- 面向玩家姓名等开放文本优先选完整字符包；项目子集模式必须把所有可能出现的
  运行时字符补入 `ExtraGlyphs`，否则显示为 `?`。
- `MaximumSequences` 是全局字形预算，不是单张纹理容量；生成器会按每 bank 64 个
  sequence 自动分片。

## 维护契约

本节是维护运行时实现时必须遵守的架构边界。

- `config/runtime/particle_text_ui_manifest.json` 的 Unicode → sequence 映射是运行时与已编译 VPCF
  共同使用的契约。生成器保留既有 sequence 顺序，只把新字追加到末尾；不要手动替换
  glyph PNG 或重排字库。
- 一个逻辑段只为当前需要的 `(segment, bank)` 保留 renderer-less bank root；值离开某 bank
  后要清理其 root，不能按字符创建实体，也不能让跨 CJK bank 的历史输入无限累积实体。
- 初始化 CP 必须在 `Start` 前设置并复制。面板 root 用持久生命周期值，bank root 用
  CP17.x=`1`；关闭、换图、断线、manifest 重载和无效句柄都必须走同一清理路径。
- 透明固定文字根以 `m_flDepthSortBias=+10` 先绘制，bank root 以 `-10`
  后绘制；不要恢复不透明背景或逐段 backdrop。
- 面板根 VPCF 的 `m_flCenterXOffset` / `m_flCenterYOffset` 依赖 slope=1 REMAP
  （映射 [-1000,1000]）；运行时传入原始 `layout.X/Y`（不除 TextScale）。动态文字段
  仍使用 `((layout+row)/ts)` 写入 CP33.xy。不要改写为统一除 TextScale 的设计——
  面板根 overlay sprite 的 CenterOffset 需要较小量程。
- 多段行的 segment 偏移必须按 `Alignment` 分派：Left→`segmentIndex`，
  Right→`segmentIndex-(count-1)`，Center→对称分布。不要对所有行使用相同的居中逻辑。

修改行、字符包或补充字后，执行：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\verify_menu.ps1 -IncludeParticleTextAssetGeneration
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

随后部署并测试静态行、Poll 行、跨 bank CJK、关闭/重开与 `ptext_layout reload`。普通
开发无需直接编辑 PNG、MKS、VTEX、VPCF 或 manifest。
