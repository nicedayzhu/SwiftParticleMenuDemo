# 独立动态文字 Demo

[English](dynamic-text-demo.md)

该 Demo 是用于实时数字内容的独立信息 HUD，不向普通 `!pmenu` 菜单添加任何状态、实体或视觉 layer，也没有鼠标、hover 或选择行为。

## 使用方法

1. 在客户端和服务端安装同一版本的插件及 Source 2 编译资源。
2. 玩家存活时输入 `!pspeed`。
3. 走动、跑动、跳跃或停止；面板会以“单位/秒”显示水平速度。
4. 再次输入 `!pspeed`，或按 `R`/`Esc` 关闭。

完整命令名为 `swift_particle_dynamic_text_demo`，`pspeed` 是短别名。

## 位置和尺寸

`dynamic_text_demo.json` 与普通粒子菜单配置完全独立：

```json
{
  "X": 0.55,
  "Y": 0.55,
  "Scale": 0.45,
  "UpdateIntervalMs": 100,
  "MaximumDisplayValue": 9999
}
```

- `X`、`Y` 限制在 `-5..5`，写入 CP33.x/y。
- `Scale` 限制在 `0.05..2`，写入 CP34.x。
- 在当前 overlay renderer 中，正 X 向右移动，正 Y 向上移动。
- 打开面板时保存配置快照。

直接执行 `pspeed_layout` 可以查看当前值。使用 `pspeed_layout <x> <y> <scale>` 可以在不重建实体的情况下更新本次运行默认值和当前已打开面板：

```text
pspeed_layout 0.55 0.55 0.45
```

实时调参不会写入磁盘。要永久保存，请编辑 `dynamic_text_demo.json`，然后执行 `pspeed_layout reload` 或重载插件。

## 与菜单的分离边界

Demo 位于 `src/DynamicTextDemo.cs`，独立拥有：

- 命令和聊天别名；
- 每玩家会话字典；
- Tick 采样和关闭按键处理；
- 独立的 `dynamic_text_demo.json` 布局/数据配置；
- owner-only 传输刷新；
- 根粒子及 `dynamic_text_demo_*` 资源；
- 先写 CP17、再清理实体的生命周期。

`MenuSession`、`!pmenu`、`menu_hud_root.vpcf` 和 `ParticleMenuPluginConfig` 都不包含速度显示状态。

## 更新协议

服务端计算 `sqrt(velocity.x² + velocity.y²)`，按远离零方向四舍五入，限制到 `0–9999`，并且最多每 100 毫秒采样一次。只有显示整数变化时才写入控制点。

| 控制点 | 含义 |
| --- | --- |
| CP16.x/y/z | 千位、百位、十位 |
| CP33.x/y | 独立 Demo overlay 原点 |
| CP33.z | 个位 |
| CP34.x | 独立 Demo 缩放 |
| CP17.x/y | 粒子生命周期与透明度清理 |

前导空白编码为 `10`。固定子树只包含 `0–9` 选择器，因此该数字位不会显示任何 child。

每个打开的 Demo 只创建一个网络实体。VPCF 树包含静态面板以及 40 个子选择器（4 个数字位 × 10 个数字）。数值变化只更新四个控制点分量，不创建或删除实体。

## 当前边界

这个方案验证的是“生成字形 sprite + 有界数字”的运行时内容，不提供任意字符串、Unicode 段落、自动换行或 Panorama DOM。IDA 分析确认 ClientUI world-text panel 存在联网 message-text 路径，但它属于独立的世界空间后端；接入前仍需在游戏内验证其 overlay 适用性。

生成的视觉参考图位于 `build/previews/dynamic_text_demo.png`。
