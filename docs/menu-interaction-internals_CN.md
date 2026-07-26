# 菜单鼠标输入、Hover 与点击实现原理

本文说明 CS2 游戏内菜单的交互链路。它描述的是 SwiftlyS2 服务端插件与
Source 2 粒子之间的运行时协议，不是 Menu Studio 或离线预览器中的浏览器事件。

当前代码复用到什么程度，以及如何制作三图菜单，见
[可复用虚拟光标粒子菜单开发指南](reusable-particle-menu-guide_CN.md)。

## 核心结论

游戏内没有 Panorama DOM，也没有读取 Windows 鼠标指针坐标。默认 `!pmenu`
把每帧玩家视角的 yaw/pitch 变化当作相对鼠标输入，累加为服务端虚拟光标；
插件完成命中测试后，把光标、hover 和页码写入一个私有根粒子的 CP33/CP34/CP17。
VPCF 子粒子读取这些控制点，移动光标并切换高亮透明度。

```text
鼠标移动
  -> CS2 改变玩家视角 yaw/pitch
  -> OnTick / TickSession
  -> UpdateHudCursor 累加虚拟光标
  -> ComputeHudCursorHover 得到逻辑目标
  -> SetHoverIndex / ApplyCompositeHudState
  -> 根粒子 CP33 / CP34
  -> menu_cursor、menu_highlight、navigation_highlight 改变显示

Mouse1 / E
  -> 按键事件或 PressedButtons 边沿
  -> ActivateHoverTarget
  -> 翻页 / 关闭 / SelectItem
  -> NavigateToPage 或 HandleMenuAction
```

这是一种“视角驱动的粒子 UI”，手感接近鼠标菜单，但并不等同于捕获硬件光标。
命中完全由服务端计算；`menu_cursor.vpcf` 只负责显示结果，不参与命中判断。

## 默认 HUD 的虚拟光标

`src/SwiftParticleMenuDemoPlugin.cs` 的 `TickSession` 每个服务器 tick 调用
`UpdateHudCursor`。会话保存上一帧视角，并计算归一化角度差：

```text
yawDelta   = Normalize(currentYaw   - previousYaw)
pitchDelta = Normalize(currentPitch - previousPitch)

cursorX   = clamp(cursorX - yawDelta * CursorSensitivityX)
cursorRow = clamp(cursorRow + pitchDelta * CursorRowsPerPitchDegree)
```

角度差先归一化到 `-180..180`，再限制到每 tick `-12..12` 度，降低传送、重连或
其他插件瞬间修改视角造成的光标跳变；它是 clamp，不是丢弃异常输入，光标仍可能到达
边界。水平坐标是连续值；垂直坐标使用逻辑行空间，其中 `0..5` 是六个菜单项，
`6` 是底部导航行。手柄、脚本或其他插件造成的视角变化也会被当成相对输入。

运行时参数位于 SwiftlyS2 的 `ParticleMenu` 配置节，并由
`src/ParticleMenuPluginConfig.cs` 校验：

| 参数 | 默认值 | 作用 |
| --- | ---: | --- |
| `Hud.CursorSensitivityX` | `0.042` | yaw 到水平光标位移的倍率 |
| `Hud.CursorRowsPerPitchDegree` | `0.20` | pitch 到垂直逻辑行位移的倍率 |
| `Hud.CursorXLimit` | `0.66` | 水平活动范围，不是灵敏度 |
| `Network.CursorXStep` | `0.004` | 触发水平网络同步的最小变化 |
| `Network.CursorRowStep` | `0.02` | 触发垂直网络同步的最小变化 |
| `Network.CursorSyncIntervalMs` | `15` | 连续光标更新的最短同步间隔 |

玩家的 DPI 和 CS2 鼠标灵敏度仍会影响“同样物理移动产生多少视角变化”，上述配置只负责
把已经产生的视角变化映射到菜单坐标。

### 主菜单命中测试

`ComputeHudCursorHover` 先将垂直连续值按最近行取整：

```text
row = floor(cursorRow + 0.5)
```

- `row = 0..5`：映射到当前页的六个 item；禁用或自动补位 item 返回无目标。
- `row = 6`：按水平范围映射底部操作。
  - `x <= -0.28`：Previous，仅在存在上一页时有效。
  - `-0.24 <= x <= 0.24`：Next，仅在存在下一页时有效。
  - `x >= 0.28`：Close。
  - 两个间隙区域返回无目标。
- 超出允许范围时返回 `-1`，表示没有 hover。

内部 hover 编号为 `0..5` 的 item、`6` Previous、`7` Next、`8` Close；
写入粒子前统一加一，因此 CP34.y 使用 `0` 表示无目标，`1..9` 表示上述目标。

## Hover 如何变成粒子画面

默认 ScreenLocked 自定义菜单为每位玩家创建一个
`info_particle_system` 根实体 `menu_hud_root.vpcf`。根实体拥有扁平的直接子粒子：
静态外框、所有页的 item/status、行高亮、三个底部高亮和连续光标。根实体仅 transmit
给所属玩家。

根粒子的四个服务端控制点槽约定如下：

| 控制点 | 运行时含义 |
| --- | --- |
| CP16.xyz | sprite tint |
| CP17.x/y | 粒子生命周期与 alpha |
| CP17.z | 当前页，从 `1` 开始 |
| CP33.x/y | HUD 面板位置 |
| CP33.z | 连续光标 X |
| CP34.x | HUD 面板缩放 |
| CP34.y | hover 目标：`0` 无、`1..6` item、`7..9` Previous/Next/Close |
| CP34.z | 连续光标 Y（渲染坐标） |

具体显示行为：

- `menu_cursor.vpcf` 直接用 CP33.z、CP34.z 设置指针的 X/Y offset。
- `menu_highlight.vpcf` 用 CP34.y 的 `1..6` 决定行位置；值不在该范围时 alpha 为 0。
- `menu_navigation_highlight_1..3.vpcf` 分别只在 CP34.y 精确等于 `7/8/9` 时可见。
- 每页 item/status 通过 CP17.z 的精确匹配切换 alpha，不切纹理帧，也不重建实体。
- 进入新的有效 hover 目标时还会播放本地 rollover 音效。

`ApplyCompositeHudState` 对连续位置做步长和时间限频，但 hover 或页码变化会立即同步。
它最终通过 `ApplyHudLayout` 写入 CP，并调用
`ServerControlPointAssignmentsUpdated()` 与 `ServerControlPointsUpdated()`。

根粒子创建时先保持 inactive，完成 CP assignment 和初始值写入后再 `Start` 并调用
`ActiveUpdated()`。这可避免早期子粒子在 `DispatchSpawn` 期间读到默认 CP，而后面的
子粒子读到最终 CP。后续只改变已有实体的控制点，不为每次 hover 重建粒子。

`OnPrecacheResource` 会在创建实体前显式加入主菜单、页资源、Box 根粒子及其子资源，
Box 的已校验音频也在同一阶段加入。运行中会定期刷新 owner-only transmit；关闭、
死亡或失效玩家会停止并延迟回收粒子，插件卸载时关闭全部会话并同步清空待回收 handle。

> `resources_src` 是生成结果。需要改变这套行为时，应修改
> `tools/templates/particles/`、`tools/generate_menu_resources.ps1` 或对应生成器，
> 不要直接维护生成后的 VPCF。

## 点击、确认与重复输入保护

主菜单同时监听两种输入来源：

1. `OnClientKeyStateChanged` 接收 SwiftlyS2 的 `E`、`Mouse1`、`R`、`Esc` 事件。
2. `TickSession` 读取 `player.PressedButtons`，并用
   `pressed = current & ~last` 只保留本 tick 新按下的边沿。

保留两条路径是为了兼容不同 SwiftlyS2 构建中的按键事件差异。因为同一次物理按下可能被
两条路径同时报告，`ActivateHoverTarget` 使用 180ms 的 `NextActivationAtMs` 门限。
这尤其防止进入子菜单后，同一次按键又激活子页相同光标位置的 item。

激活当前目标后的分发规则：

- Previous / Next：`ChangePage`，只更新页码和 hover CP。
- Close：`CloseSession`。
- 有 `targetPage` 的 item：`NavigateToPage`。
- 叶子 item：`SelectItem` 调用 `HandleMenuAction`，然后关闭菜单。
- `HoverIndex = -1`、禁用项或越界项不会触发 action。

可选的 W/S 导航也从 `PressedButtons` 做边沿检测，最后仍调用同一套
`SetHoverIndex` 和 `ActivateHoverTarget` 状态机。

## 非 HUD 模式为什么使用准星射线

当 `session.UseHudOverlay == false` 时，插件不累加虚拟光标，而由
`ComputeHoverIndex` 将视角转换为世界射线，与菜单平面求交：

```text
denom = dot(rayDirection, panelNormal)
t     = dot(panelCenter - eye, panelNormal) / denom
hit   = eye + rayDirection * t
```

插件拒绝近似平行、在玩家身后或超过 `World.MaxInteractDistance` 的交点，再把 hit
投影到面板的 Right/Up 局部轴，与每个 item 的半宽、半高比较。该路径用于 Fixed、
FollowPosition 以及不使用自定义 ScreenLocked 根粒子的兼容模式；它只能命中 item，
没有 HUD 底部 Previous/Next/Close 的坐标命中。

## Box Sound 四宫格的复用与差异

`src/BoxSoundFeature.cs` 复用同一输入与 CP 协议：

- `UpdateBoxSoundCursor` 同样读取 yaw/pitch 差，并限制单 tick 角度突变。
- 连续 X 写入 CP33.z，连续 Y 与 hover 目标写入 CP34.z/CP34.y。
- 四个图片层、高亮层和 `menu_cursor.vpcf` 都是一个私有
  `box_sound_hud_root.vpcf` 的直接子粒子。
- hover 变化会更新 CP 并播放 rollover 音效。

Box 不使用主菜单的 `CursorXStep`、`CursorRowStep` 和 `CursorSyncIntervalMs` 限频；
它只在值确实变化时直接改 CP。assignment 在创建时已经固定，后续只调用
`ServerControlPointsUpdated()`。

它的命中测试比六行菜单简单：`x < 0` 为左列，否则为右列；`y >= 0` 为上行，
否则为下行。因此当前实现按四个象限选择，而不是逐像素检查图片矩形；视觉上的图片间隙
也始终归属于某一格。CP34.y 固定为 `HoverIndex + 1`，即 `1..4`，没有无 hover 状态。

Box 菜单也同时处理按键事件和 `PressedButtons` 边沿。按键事件路径会把对应按钮写入
`LastButtons`，避免“按键回调先到、tick 后到”时再次处理；打开后的前 250ms 不接受
选择，以免打开操作穿透。Box 没有主菜单的 180ms 激活门限，因此若特定运行时改为
`PressedButtons` 边沿先到、按键回调后到，理论上可能重复播放，升级 SwiftlyS2 后应
覆盖两种事件顺序做回归。选择只播放音频并保持菜单打开，`R`/`Esc` 才关闭它。Box
菜单在统一按键回调中优先处理，因此打开时具有模态输入优先级。

## Web Studio 与离线预览器

Menu Studio 和 `tools/menu_preview` 运行在浏览器中，可以直接读取 pointer 坐标。它们把
浏览器坐标转换为相同的六行、footer 和水平范围，用于预演布局与 hit test；它们不会
模拟 CS2 视角采样、服务器 tick、网络限频、输入事件时序或粒子 operator 的运行误差。

因此：

- 浏览器预览中的 hover 正确，是资源布局与逻辑命中正确的必要条件。
- 最终手感、网络更新和 VPCF 高亮仍必须在游戏内验证。
- 信息面板 `!ptext` 是只读展示，没有这套 hover/点击状态机。

## 代码与资源索引

| 位置 | 职责 |
| --- | --- |
| `src/SwiftParticleMenuDemoPlugin.cs` | 主菜单会话、tick、虚拟光标、射线命中、点击分发、CP 同步 |
| `src/BoxSoundFeature.cs` | Box 四宫格虚拟光标、象限命中、选择与音频播放 |
| `src/ParticleMenuPluginConfig.cs` | HUD 灵敏度和网络同步参数的默认值与范围 |
| `src/MenuActions.cs` | 叶子 item action 注册与分发 |
| `resources_src/particles/swift_particle_menu/menu_hud_root.vpcf` | 主菜单根粒子与直接子层拓扑 |
| `resources_src/particles/swift_particle_menu/menu_cursor.vpcf` | CP33.z/CP34.z 到指针位置 |
| `resources_src/particles/swift_particle_menu/menu_highlight.vpcf` | CP34.y 到六行高亮 |
| `tools/templates/particles/*visibility.vpcf.fragment` | hover/page 可见性 operator 模板 |
| `tools/menu_preview/preview_model.js` | 浏览器预览的逻辑命中模型 |

## 修改后的验证清单

- 缓慢和快速移动鼠标时，光标方向正确且不会因跨越 `±180°` 跳变。
- 六个 item、禁用补位、Previous、Next、Close 的 hover 边界正确。
- `E` 和 Mouse1 各只激活一次；进入子菜单时不会穿透到子页。
- 主菜单分别覆盖 callback→tick 与 tick→callback 顺序，确认 180ms 门限均能去重。
- hover 改变后 CP34.y、高亮层和 rollover 音效同步变化。
- 翻页只切 CP17.z，不重建根实体。
- 两位玩家同时打开菜单时，各自只看到自己的根粒子和状态。
- Fixed/FollowPosition 模式的射线距离、面板局部边界和禁用项判定正确。
- Box 四个象限、250ms 防穿透、连续播放和 R/Esc 关闭符合预期，并分别验证
  callback→tick 与 tick→callback 时一次按下只播放一次。
- 断线、死亡、关闭、插件卸载时，会话和粒子实体都被清理。
- 预缓存阶段和客户端日志中没有缺失 VPCF、VTEX 或 VSND。
