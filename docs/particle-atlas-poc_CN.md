# Particle Sequence Atlas 技术验证

`!patlas` 是一个与 `!pmenu`、`!pspeed` 完全独立的运行时 sequence-atlas PoC。它只验证一个问题：

> 已经发射的粒子能否通过网络 CP 持续修改 `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`，从同一张 VTEX 中动态选择不同字形？

## 资源拓扑

PoC 使用：

- 1 个面板材质；
- 1 个包含 11 个 sequence 的共享数字 VTEX；
- 1 个网络根粒子；
- 4 个字形槽子粒子。

共享图集的 sequence 编号为：

| Sequence | 内容 |
| --- | --- |
| `0–9` | 对应数字 |
| `10` | 透明空白 |

每个槽的 `C_OP_SetFloat` 持续读取 CP 分量，并写入：

```text
m_nOutputField = 9
```

CS2 SDK 中粒子属性 9 是 `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`。

槽位映射：

| 槽 | 数据来源 |
| --- | --- |
| 1 | `CP16.x` |
| 2 | `CP16.y` |
| 3 | `CP16.z` |
| 4 | `CP33.z` |

`CP33.xy` 继续控制 overlay 位置，`CP34.x` 控制缩放，`CP17.xy` 控制生命周期和 alpha。

## 位置与缩放

PoC 使用独立的 `particle_atlas_poc.json`：

```json
{
  "X": 0.0,
  "Y": 0.0,
  "Scale": 0.45
}
```

`0,0` 是屏幕中心基准。面板打开时可实时调整：

```text
patlas_layout <x> <y> <scale>
```

不带参数会显示当前值。编辑 JSON 后执行 `patlas_layout reload` 重新加载并立即应用。该配置、命令和会话均不依赖 `!pspeed`。

数字 sequence 使用 `512×512` 等比超采样帧，再由 ResourceCompiler 打包进共享 VTEX。其归一化字形尺寸与 `!pspeed` 相同，但源像素密度更高，用于降低小字放大和 DXT5 插值造成的模糊。

## 游戏内验证

部署最新插件 DLL 和 addon 资源后，在聊天框输入：

```text
!patlas
```

预期行为：

1. 面板初始显示 `0123`。
2. 每 750ms 依次显示 `1234`、`2345`，直到 `9012`。
3. 接下来四个位置全部变为空白。
4. 然后返回 `0123`，继续循环。
5. 整个过程中日志只应出现一次 `PARTICLE_ATLAS_POC_OPEN` 和一次实体创建；数字切换不应重新创建实体。
6. 再次输入 `!patlas`，或按 `R`/`Esc`，面板关闭。

只向打开 PoC 的玩家传输该粒子。

## 成功判定

如果四个槽可以持续变化，并且空白 sequence 也能正常显示，则以下能力得到运行时确认：

- 多 sequence MKS/VTEX 可用；
- CP 可以在粒子发射后持续驱动属性 9；
- 一个字形槽只需要一个粒子，不需要为每个候选字形创建一个粒子；
- 后续可以将数字图集扩展为受限 ASCII/图标图集；
- 通用 Particle UI Runtime 可以使用 `field -> glyph sequence -> CP` 的数据通路。

当前 `!pspeed` 的数字拓扑是：

```text
1 root + 4 slots × 10 digits = 41 particle systems
```

PoC 的拓扑是：

```text
1 root + 4 atlas slots = 5 particle systems
```

## 失败判定

- 如果始终停留在 `0123`：说明属性 9 只在初始化阶段生效，或 renderer 没有在存活期间重新读取 sequence。
- 如果所有槽显示相同数字：检查 CP 组件映射和 child CP 继承。
- 如果数字不显示但面板存在：检查图集 sequence metadata、属性 9、glyph 尺寸和 renderer animation mode。
- 如果数字变化但产生闪烁：检查 MKS 单帧 sequence 的持续时间及 renderer animation 参数。

Valve ResourceCompiler 已确认当前资源格式有效，并将 11 个 sequence 打包进一张 DXT5 sheet。游戏内测试负责确认最后一项运行时行为和实际采样清晰度。

## 主要文件

- `src/ParticleAtlasPoc.cs`
- `src/ParticleAtlasPocConfig.cs`
- `particle_atlas_poc.json`
- `tools/templates/particles/particle_ui_atlas_sprite.vpcf.tmpl`
- `tools/templates/particles/particle_ui_atlas_sequence.vpcf.fragment`
- `resources_src/materials/swift_particle_menu/particle_ui_atlas_poc_digits.mks`
- `resources_src/particles/swift_particle_menu/particle_ui_atlas_poc_root.vpcf`
