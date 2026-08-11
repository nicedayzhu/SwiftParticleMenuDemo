# 可复用虚拟光标粒子菜单开发指南

本文回答两个问题：

1. `!pmenu` 与 Box Sound 的虚拟光标是否属于同一套原理。
2. 如果以后使用三张或更多素材制作新的图片菜单，当前项目能复用到什么程度，
   以及应如何演进为真正的数据驱动组件。

游戏内输入、命中、CP 和 VPCF 的完整运行链路见
[菜单交互实现原理](menu-interaction-internals_CN.md)。本文重点讨论复用边界和开发方法。

> 当前状态：项目已经共享粒子协议和部分基础设施，但尚未实现“给出 N 张图片和配置，
> 自动得到任意 N 项菜单”的通用运行时与生成器。新增三图菜单目前仍需要代码和资源工作。

## 结论

主菜单和 Box Sound 的虚拟光标核心原理一致：

```text
玩家视角 yaw/pitch 变化
  -> 服务端累加连续虚拟坐标
  -> 功能自己的 hit test 返回逻辑目标
  -> CP33.z / CP34.z 传递光标位置
  -> CP34.y 传递 hover 目标
  -> VPCF 子粒子显示光标和对应高亮
  -> E / Mouse1 激活当前业务 action
```

一致的是输入模型和粒子通信协议，不一致的是坐标语义、命中规则和业务状态机。
因此当前代码属于“共享底层协议、部分共享工具、上层控制器仍各自实现”，不是完整的
通用菜单引擎。

## 主菜单与 Box Sound 的主要差异

| 维度 | `!pmenu` ScreenLocked 菜单 | Box Sound |
| --- | --- | --- |
| 横向坐标 | 连续 renderer X | 连续 renderer X |
| 纵向坐标 | 先积累为逻辑行，再换算为 renderer Y | 直接积累 renderer Y |
| 命中 | 六个 item 行 + Previous/Next/Close footer | X/Y 符号划分四个象限 |
| 无 hover | 禁用项、footer 间隙或越界可返回 `-1` | 当前总会命中 `0..3`，视觉间隙也属于某格 |
| CP34.y | `0` 无目标，`1..6` item，`7..9` footer | 固定 `1..4` |
| 页码 | CP17.z 驱动分页 | 不分页，CP17.z 保持初始页 |
| 网络更新 | hover/页码立即更新，连续坐标按步长和时间限频 | 仅在值变化时更新，不使用主菜单的坐标限频 |
| 点击去重 | 两条输入路径统一经过 180ms 激活门限 | 250ms 只防打开穿透；没有同等的统一激活门限 |
| 激活结果 | 翻页、进子菜单、关闭或调用 `MenuActions`；叶子 action 后关闭 | 播放声音后保持菜单打开 |
| 内容来源 | `config/runtime/menu_config.json` 的页、item、action | `config/runtime/box_sounds.json` 的声音；四个 ID、图片和布局仍固定 |

`!pmenu` 的 Fixed/FollowPosition 等非 HUD 模式使用准星射线与世界面板求交，
不属于这里讨论的 ScreenLocked 虚拟光标核心。后续抽象时也不应强行把这条射线路径
塞进图片卡片菜单组件。

## 当前真正复用了什么

### 已直接共享

主插件是 partial class，Box Sound 可以直接使用主文件中的基础方法和常量：

- `TryGetViewPose`：读取 eye position 和 view angles。
- `NormalizeAngleDelta`：处理 `±180°` 环绕。
- `HasButton`：读取 `PressedButtons` 位。
- `SpawnMenuParticle` 与 `HudParticleLayout`：创建 `CParticleSystem`，先写 CP 再 Start。
- `ApplyHudLayout`：初始化 CP16、CP17、CP33、CP34 assignment。
- `StartParticleSystem`、`BeginParticleRemoval`：启动与安全回收。
- `PlayMenuSound` 及公共 UI 音效。
- 统一的 `OnTick`、`OnClientKeyStateChanged`、`OnPrecacheResource` 入口。
- 显式 precache、CP-before-Start 和 handle 清理这套生命周期约束。

owner-only transmit 的策略一致，但主菜单的 `ApplyMenuTransmit` 与 Box 的
`ApplyBoxSoundTransmit` 仍是两套循环，不属于已经抽取的公共 helper。

资源侧也有实质复用：

- 相同的 1024×1024 全画布透明图层模型。
- 相同的 CP33/CP34 光标与 hover 协议。
- Box 根粒子直接复用 `menu_cursor.vpcf`。
- Box 高亮生成复用 `hover_visibility.vpcf.fragment`。
- Box sprite VPCF 以已验证的 `menu_shell.vpcf` 为结构基础。

### 原理一致、代码仍重复

以下逻辑在主菜单与 `src/BoxSoundFeature.cs` 中分别实现：

- session 内的 `LastViewAngles`、Cursor、Hover、LastButtons 和 sent snapshot。
- yaw/pitch 差值计算、`±12°` clamp 和坐标积分。
- tick 中的按钮边沿检测。
- 后续 CP33/CP34 增量更新。
- 私有 transmit 刷新循环。
- session 字典、tick snapshot 和关闭路由。
- 按键事件与 tick 输入的重复激活处理。

这意味着第三个类似功能如果直接复制 Box Sound，会继续复制同一批状态机代码。
它可以工作，但维护成本会随功能数量线性增长。

另外，`config/runtime/box_sounds.json` 目前不是菜单拓扑定义：加载器仍按
`DefaultBoxSoundItems.Length` 和四个固定 ID 归一化；`BoxSoundItem.ParticlePath`
主要用于预缓存，真正可见的 children 已静态写入 `box_sound_hud_root.vpcf`。
`BoxSoundTileCenters` 的四个值中，运行时只使用 `[0]` 作为初始光标位置，后续命中完全
由 `ComputeBoxSoundHover` 的象限规则决定。

### 应保留为业务定制

以下部分不适合被一个巨大的基类统一：

- 卡片数量、矩形区域和是否允许间隙无 hover。
- 分页、footer、禁用项和子菜单规则。
- 播放声音、发命令、打开页面或调用插件 API 等 action。
- 打开后是否保持、选择后是否关闭。
- 美术风格、面板比例和素材生成方式。
- Box 实体掉落、瞄准箱子和声音广播等领域逻辑。

推荐使用组合式小组件，而不是让所有菜单继承一个包含分页、声音和世界实体逻辑的基类。

## 更换素材时，是否需要改代码

| 需求 | 当前工作量 |
| --- | --- |
| 保持 Box 四格、四个 ID 和 action，只替换四张图片 | 主要是替换源图并重新生成/编译；可视 label 烘焙在 PNG 中，也要同步生成脚本 |
| 保持四格，只替换声音 | 修改 `config/runtime/box_sounds.json`，确保路径通过校验并重新部署/预缓存 |
| 四格改为三个卡片 | 需要修改图片生成、VPCF 根拓扑、hover target、C# item 定义和 hit test |
| 三张图片执行非音频 action | 还需要新的 action 配置与分发代码 |
| 希望以后只填图片、矩形和 action | 需要先完成本文后半部分建议的通用抽象与 manifest 生成器 |

所以“三张图实现类似 Box Sound 的功能”在架构上完全可行，仍使用同一套
`CParticleSystem + CP33/CP34 + full-canvas children`；但当前不是删掉第四项就会自动工作。
每个 item 不需要独占一个 CP；CP34.y 是数值 selector，三项写 `1..3`，N 项可写
`1..N`。真正需要随数量生成的是 item/highlight 子粒子和命中定义，而不是增加网络 CP。

## 三图菜单教学示例

下面以一行三卡片为例。示例尺寸不是强制 UI 规范，只用于说明如何让视觉、命中和
粒子坐标来自同一份数据。

### 1. 先确定画布与命中矩形

继续使用 1024×1024 透明画布：

| target | 像素矩形 `(x, y, w, h)` | 像素中心 | CP 中心 `(x, y)` |
| ---: | --- | --- | --- |
| 1 | `(104, 300, 256, 320)` | `(232, 460)` | `(-0.546875, 0.1015625)` |
| 2 | `(384, 300, 256, 320)` | `(512, 460)` | `(0, 0.1015625)` |
| 3 | `(664, 300, 256, 320)` | `(792, 460)` | `(0.546875, 0.1015625)` |

像素与 CP renderer 坐标的转换：

```text
cpX = (pixelX - 512) / 512
cpY = (512 - pixelY) / 512

pixelX = 512 + cpX * 512
pixelY = 512 - cpY * 512
```

推荐直接将虚拟光标换算回像素后测试矩形。这样卡片之间的视觉空隙自然返回无 hover，
不必像当前 Box 四象限那样把所有空白区域强制归入某格。

### 2. 建立单一菜单定义

长期方案应由一份定义同时生成资源和运行时命中清单。例如：

```jsonc
{
  "id": "three_image_demo",
  "canvas": { "width": 1024, "height": 1024 },
  "panelScale": 0.60,
  "cursor": {
    "sensitivityX": 0.035,
    "sensitivityY": 0.035,
    "minX": -0.85,
    "maxX": 0.85,
    "minY": -0.55,
    "maxY": 0.55
  },
  "items": [
    {
      "id": "first",
      "label": "第一项",
      "source": "tools/assets/three_image_demo/first.png",
      "rect": { "x": 104, "y": 300, "width": 256, "height": 320 },
      "actionId": "three_image.first"
    },
    {
      "id": "second",
      "label": "第二项",
      "source": "tools/assets/three_image_demo/second.png",
      "rect": { "x": 384, "y": 300, "width": 256, "height": 320 },
      "actionId": "three_image.second"
    },
    {
      "id": "third",
      "label": "第三项",
      "source": "tools/assets/three_image_demo/third.png",
      "rect": { "x": 664, "y": 300, "width": 256, "height": 320 },
      "actionId": "three_image.third"
    }
  ]
}
```

这是推荐的目标 schema，当前项目还不会直接读取它。不要把它误认为已经实现的配置文件。

### 3. 生成全画布图层

使用独立命名空间，例如 `three_image_*`；不要覆盖当前 `box_sound_*`，否则两个功能
无法独立生成、预缓存和部署。

生成器应输出：

- 一个 1024×1024 shell PNG。
- 三个 item PNG；每张仍是完整透明画布，只在自己的矩形绘制图片和文字。
- 三个 highlight PNG；每张只绘制对应矩形的高亮。
- 每个 PNG 对应的 MKS 和 VTEX。
- 三个 item VPCF 和三个 highlight VPCF。
- 一个 ScreenLocked 根 VPCF，直接拥有上述 item/highlight 和共享 cursor。

三个高亮分别使用 `hover_visibility.vpcf.fragment` 的 target `1`、`2`、`3`。
根拓扑保持扁平，避免依赖不可靠的孙级 CP 传播：

```text
three_image_hud_root.vpcf
  ├─ item_1.vpcf
  ├─ item_2.vpcf
  ├─ item_3.vpcf
  ├─ highlight_1.vpcf   <- CP34.y == 1
  ├─ highlight_2.vpcf   <- CP34.y == 2
  ├─ highlight_3.vpcf   <- CP34.y == 3
  └─ menu_cursor.vpcf   <- CP33.z / CP34.z
```

`resources_src/` 仍然只是输出目录。结构修改应落在通用生成器和
`tools/templates/`，不能把生成后的 VPCF 当作源文件维护。

### 4. 运行时状态

新功能的 session 至少需要：

```text
owner slot
root particle handle
last view angles
cursor X/Y
current target
last sent cursor/target snapshot
last raw buttons
activation gate timestamp
transmit refresh timestamp
closing flag
```

打开时：

1. 读取当前 view angles。
2. 把光标放到第一个有效卡片中心。
3. 构造初始 `HudParticleLayout`，令 CP34.y 为 `target + 1`，再调用
   `SpawnMenuParticle`；该 helper 会先完成 CP assignment/初始值再 Start。
4. `SpawnMenuParticle` 只对 owner 写入 transmit `true`，并不会替所有其他在线玩家写
   `false`；返回后必须立即遍历在线玩家应用 owner-only transmit。

每 tick：

1. 归一化 yaw/pitch delta，并 clamp 到 `±12°`。
2. 根据可配置灵敏度和方向累加 X/Y。
3. 用 manifest 的矩形做 hit test，得到 `-1` 或 `0..2`。
4. 仅在位置或 target 变化时更新 CP33.z、CP34.yz。
5. 处理 Mouse1/E 的新按下边沿。

### 5. 点击与 action

不要把“播放声音”写进虚拟光标组件。功能层只接收 target：

```text
target 0 -> actionId three_image.first
target 1 -> actionId three_image.second
target 2 -> actionId three_image.third
```

action 可以调用 `MenuActions` 风格的注册表、发送命令、播放声音或打开另一个页面。
按键事件和 raw button edge 必须汇合到同一个 activation gate，避免同一物理按下执行两次。
是否在 action 后关闭应是功能配置，而不是光标组件的固定行为。

### 6. 预缓存、传输与清理

- 在 `OnPrecacheResource` 显式加入根粒子和所有直接子 VPCF。
- 如果 action 使用自定义 VSND，也要在同一阶段预缓存。
- 创建后立即对所有在线玩家应用 owner-only transmit；新玩家连接后也要重新应用可见性。
- 关闭、死亡、断线、换图或插件卸载时停止并回收根实体。
- 延迟回收只保存 `CHandle<CParticleSystem>`，不要保存可能失效的 wrapper。
- 客户端和服务器必须安装同版本编译资源。

### 7. 接入构建

当前 Box 生成器和构建收集规则使用 `box_sound_*` 前缀并固定四项。新三图功能至少需要：

- 新的源素材目录和定义文件。
- 通用或专用资源生成入口。
- 让 `build_source2_assets.ps1` 收集、同步和编译新前缀。
- 若增加运行时 JSON，将其加入 `.csproj` 的 publish/content 清单。
- 在验证脚本中核对 PNG、MKS、VTEX、VPCF 计数与引用。

## 推荐的最小代码抽象

不建议一次把整个主菜单和 Box Sound 改成庞大的泛型框架。先提取四个稳定组件：

| 组件 | 只负责 | 不负责 |
| --- | --- | --- |
| `ViewDrivenCursor` | 角度归一化、clamp、灵敏度、坐标 bounds | hit test、粒子、action |
| `HudHitRegionSet` | 数据驱动矩形命中和 enabled 状态 | 输入采样、业务行为 |
| `ParticleHudReplica` | CP33.z/CP34.yz snapshot、限频与 Updated 调用 | 决定 target 含义 |
| `ActivationGate` | 合并 key callback/raw edge，保证一次物理按下一次激活 | 选择后的业务动作 |

建议使用组合：

```csharp
internal sealed class ViewCursorState
{
    public QAngle LastViewAngles { get; set; }
    public float X { get; set; }
    public float Y { get; set; }
}

internal readonly record struct ViewCursorSettings(
    float XSensitivity,
    float YSensitivity,
    float MinX,
    float MaxX,
    float MinY,
    float MaxY,
    float XDirection,
    float YDirection,
    float MaxAngleDelta = 12f);

internal readonly record struct HudHitRegion(
    int Target,
    float MinX,
    float MaxX,
    float MinY,
    float MaxY,
    bool Enabled = true);
```

主菜单 session 和 Box session 各自持有这些小组件，仍保留自己的 Page、Sound、Action
和 Close 逻辑。这样不会通过继承把互不相关的业务耦合在一起。

### 推荐目录

```text
src/ParticleHud/
  ViewDrivenCursor.cs
  HudHitRegion.cs
  ParticleHudReplica.cs
  ActivationGate.cs
tools/
  generate_card_menu_resources.ps1
  schemas/card_menu_definition.schema.json
```

### 资源与运行时必须使用同一数据源

当前 Box 有三处需要人工保持一致：

1. `prepare_box_sound_images.ps1` 的像素矩形。
2. `BoxSoundTileCenters` 的 CP 中心。
3. `ComputeBoxSoundHover` 的四象限规则。

这对固定四格可接受，但扩展到任意布局很容易漂移。通用生成器应从一个 manifest 同时输出：

```text
card_menu_definition.json
  ├─ PNG / MKS / VTEX
  ├─ item / highlight / root VPCF
  └─ card_menu_runtime.json
       ├─ normalized hit regions
       ├─ item IDs / action IDs
       └─ resource paths / initial cursor
```

C# 只加载 runtime manifest，不再手写与图片生成器重复的坐标。

## 推荐迁移顺序

1. 为现有主菜单和 Box 建立角度环绕、方向、边界、hit test 和输入顺序测试。
2. 只提取纯 `ViewDrivenCursor`，保持两边当前坐标结果不变。
3. 提取 `ActivationGate`；Box 是否修复 tick-first 重复播放应作为明确行为变更测试。
4. 提取 `ParticleHudReplica` 和 owner-only transmit helper。
5. 把 Box 四象限替换为数据驱动矩形，并验证视觉间隙的预期。
6. 建立通用 card-menu manifest 与资源生成器。
7. 用三图菜单作为第一个新增样例。
8. 最后再评估是否让 `!pmenu` 的 ScreenLocked 路径使用相同组件；世界射线路径保持独立。

这个顺序能先减少重复，再实现 N 图配置驱动，同时避免一次性改动已通过游戏测试的全部菜单。

## 回归验证

### 纯逻辑

- yaw 跨越 `179° -> -179°` 时只有最短角度差。
- 单 tick 差值只 clamp，不被错误丢弃。
- X/Y 方向、灵敏度和边界与旧行为一致。
- 卡片边缘、卡片间隙和画布外正确返回 target 或 `-1`。
- disabled region 不可 hover/激活。
- callback→tick 与 tick→callback 都只激活一次。

### 粒子与网络

- CP34.y 与高亮 target 一致。
- CP33.z/CP34.z 与可见 cursor 一致。
- 未变化时不发送冗余 CP update。
- 初始 CP 在 Start 前就绪。
- 两位玩家只看到自己的根实体。
- hover 与点击不会增加长期粒子实体数量。

### 资源与生命周期

- 所有 VPCF/VTEX/VSND 已生成、编译、预缓存并安装在客户端。
- 客户端日志无 missing resource。
- 关闭、死亡、断线、地图切换、reload 和 unload 后没有残留实体或延迟回调。

## 什么时候值得先做抽象

- 只替换现有四格素材：可以继续使用当前 Box 流程，不必先重构。
- 已经确定要做三图菜单，或后面还有第二个图片菜单：建议先完成
  `ViewDrivenCursor + HudHitRegionSet + ParticleHudReplica + ActivationGate` 的最小抽取。
- 希望非程序开发者只配置素材、区域和 action：还必须增加通用 manifest 和生成器；
  仅做 C# 抽取仍不够。

最终目标不是让所有功能变成同一个菜单，而是让“视角输入、命中区域、CP 复制和生命周期”
成为稳定积木，业务功能只描述素材、区域和 action。
