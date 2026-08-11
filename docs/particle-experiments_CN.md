# 粒子实验与验证附录

本附录保留两个独立 PoC：`!pspeed` 验证限频数值 HUD，`!patlas` 验证存活粒子通过
控制点切换同一 VTEX 的 sequence。二者不属于 `!pmenu` 或 `!ptext` 的业务路径，分别拥有
会话、命令、配置与资源命名空间。

## `!pspeed`：独立动态数字 HUD

玩家存活时输入 `!pspeed`；再次输入或按 `R`/`Esc` 关闭。它显示水平速度（单位/秒），
完整命令名为 `swift_particle_dynamic_text_demo`。

`config/runtime/dynamic_text_demo.json` 独立控制布局与采样：

```json
{ "X": 0.55, "Y": 0.55, "Scale": 0.45, "UpdateIntervalMs": 100, "MaximumDisplayValue": 9999 }
```

- `X/Y` 限制为 `-5..5`，写入 CP33.x/y；`Scale` 限制为 `0.05..2`，写入 CP34.x。
- `pspeed_layout <x> <y> <scale>` 只实时调整当前运行；编辑 JSON 后执行
  `pspeed_layout reload` 才会持久化并重载。
- 服务端计算 `sqrt(x²+y²)`、按远离零方向取整、限制为 `0–9999`，最多每 100ms 采样；
  显示值未变时不写控制点。

| 控制点 | 含义 |
| --- | --- |
| CP16.x/y/z | 千、百、十位 |
| CP33.z | 个位 |
| CP33.x/y、CP34.x | overlay 原点与缩放 |
| CP17.x/y | 生命周期与透明度清理 |

前导空位编码为 `10`，固定子树仅有 `0–9` 选择器，因此保持透明。每个打开的 Demo
只创建一个网络实体，固定 VPCF 树包含面板与 `4 × 10` 数字选择子粒子；更新数字只改四个
CP 分量，不创建或删除实体。实现位于 `src/DynamicTextDemo.cs`，其 owner-only transmit、
tick、按键处理、清理路径都与普通菜单隔离。预览图为 `build/previews/dynamic_text_demo.png`。

## `!patlas`：sequence-atlas PoC

该 PoC 验证已发射粒子能否持续把网络 CP 写入 `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`（属性 9），
从同一张 VTEX 选择不同字形。输入 `!patlas` 打开，再次输入或按 `R`/`Esc` 关闭。

资源拓扑是 1 个面板、包含 `0–9 + 透明 10` 的共享数字 VTEX、1 个网络 root 和 4 个槽粒子；
每个槽用 `C_OP_SetFloat` 写入 `m_nOutputField = 9`：

| 槽 | sequence 来源 |
| --- | --- |
| 1–3 | CP16.x/y/z |
| 4 | CP33.z |

CP33.xy、CP34.x、CP17.xy 继续用于位置、缩放、生命周期与 alpha。独立
`config/runtime/particle_atlas_poc.json` 使用 `{ "X": 0, "Y": 0, "Scale": 0.45 }`；可用
`patlas_layout <x> <y> <scale>` 即时调整，编辑后执行 `patlas_layout reload`。

部署后预期画面依次为 `0123`、每 750ms 递进至 `9012`、全空白、回到 `0123`。整个循环只应
创建一次实体并只向打开者传输。成功说明多 sequence 图集、存活期间属性 9、每槽一个粒子都
可用：四位数字可从 `1 + 4×10 = 41` 粒子缩减到 `1 + 4 = 5`。若卡在 `0123`，检查属性 9
是否持续读取；所有槽相同则检查 CP 映射；面板在而数字不在则检查 MKS metadata、尺寸和
renderer animation；闪烁则检查单帧 sequence 时长与动画参数。

主要实现文件：`src/ParticleAtlasPoc.cs`、`src/ParticleAtlasPocConfig.cs`、
`config/runtime/particle_atlas_poc.json` 与 `tools/templates/particles/particle_ui_atlas_*`。ResourceCompiler
已验证 11 sequence 的 DXT5 图集格式；游戏内测试负责确认实际持续切换与清晰度。
