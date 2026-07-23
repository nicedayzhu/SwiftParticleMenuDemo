# Particle Text 信息面板架构

本文是可配置 `!ptext` 信息面板的维护契约。第一轮试验性实现已经收束为唯一受支持的
渲染器，后续改动应遵守本架构。

## 产品与视觉约束

面板是屏幕锁定的小型信息卡：固定标签负责稳定的视觉节奏，动态值使用独立的值列。
默认定义中标签统一采用 24px 源字体，动态字形采用一套经过画布补偿的运行时缩放。值的
对齐由每一行决定：数字一般右对齐，名称一般左对齐。因此“文字出现在右侧”是
`Alignment: Right` 的配置结果，而不是渲染器补丁。

应在 `particle_text_ui.json` 或 Menu Studio 中编辑行。不要手动改生成的 PNG、MKS、VTEX、
VPCF 或 manifest 坐标。

## 字形序列契约

`particle_text_ui_manifest.json` 中的 Unicode → sequence 映射是运行时与已编译 VPCF
共同使用的契约。生成器会先保留现有 manifest 的 sequence 顺序，只把新发现的补充字符
追加到末尾；它不会因为修改行、样例或标签而重排 3,000+ 常用字。这样已有字形 PNG、
已编译 VTEX 和运行时名称显示不会错位。

默认完整包当前固定为 3630 个字形、57 个每 bank 64-sequence 的图集。没有收录的字符
按 fallback 显示为 `?`；只有确实需要显示的生僻字或项目符号才填入 `ExtraGlyphs`。新增
字符需要重新生成并编译资源，但不应手动替换单张 glyph PNG。

## 唯一受支持的运行时拓扑

```text
定义 -> 生成器 -> manifest + 57 个共享的 64-sequence VTEX 字库
                         |
                         v
玩家会话 -> 完整根面板 + 当前(逻辑文字段, bank)的银行根
                         |
                         v
                 仅在值变化时更新控制点
```

一个逻辑文字段有 7 个字形槽。运行时对每个**当前实际需要**的 `(文字段, bank)` 创建一个
持久的 `${ResourceName}_segment_bank_M.vpcf` 网络实体，不是每个字一个实体。银行根本身没有
可见 renderer，只直接拥有 7 个 `segment_slot_N_bank_M` 字形子粒子。7 个汉字通常只需一个
银行根；跨 bank 的文本才按 bank 增加根。新的值不再使用某 bank 时会关闭对应根，因此玩家连续
输入落在很多 CJK 区间的文本也不会让会话实体越积越多。

完整 `${ResourceName}_root.vpcf` 面板是唯一背景面；刻意不再生成分段底板，也不在面板纹理上
挖空。字形子粒子经 CP16/17/33/34 获得全局字形 ID，只把属于自身 64-sequence bank 的 ID 映射
到本地 frame；空白或不属于该 bank 的槽位保持透明。字形子粒子通过跨 collection 的 `m_flDepthSortBias` 排序渲染在完整面板之上：
面板根 VPCF 使用 `+10`（先绘制、在底层），银行根使用 `-10`（后绘制、在上层）。
同一银行根的 7 个直接子粒子共用一个 `CParticleCollection`，保证组内绘制关系稳定。
每个槽的 X 偏移在生成时烘焙进 VPCF，面板、文字段、VPCF 槽三者统一除以 `TextScale`
共享同一套 text-space 坐标体系；`TextScale` 同时控制 CP34.x 的粒子尺寸和所有位置坐标缩放。值变化时只写同一份复制 CP 契约，
不会对每一位数字执行 Stop/Start。

## 为什么保持每 bank 64 个 sequence

默认 `full-common` 包有 3630 个字形，按 64 分为 57 个 bank。改成 32 会变成 114 个
VPCF/VTEX，改成 16 会变成 227 个。这会增加预缓存记录、加载时间、资源表压力和状态切换，
却不会降低本面板当前 7 槽 CP 更新负载。

生产默认保持 64。只有在代表性客户端的实际 profile 证明纹理内存或编译时间收益足以抵消
资源数量翻倍时，才测试 32。不要采用每字一个 VTEX/VPCF。

## 刷新、生命周期与可见性规则

- `Once` 仅在打开时采样；`Poll` 按配置间隔比较；`Push` 只由
  `TryPushParticleTextRowValue` 或 `ptext_set` 改变。值相同不写 CP。
- 服务端在 `Start` 前写入并复制全部初始 CP。面板根使用持久生命周期值；银行根在 CP17.x 写入
  `1`，由其 VPCF 映射为持久生命周期。关闭时经统一粒子清理路径后再删除实体。
- 面板实体仅发送给所属玩家。回合切换、断开、显式关闭、无效句柄和 manifest 重载都走同一套
  清理路径。
- `ptext_layout reload` 先关闭全部会话，再只重开命令调用者的面板，避免旧字形映射残留。

## 开发流程

1. 修改 `particle_text_ui.json`，或使用 `menu-studio.cmd`。
2. 仅修改菜单时运行 `pwsh -File .\tools\verify_menu.ps1`；修改行、字符包或补充字后运行
   `pwsh -File .\tools\verify_menu.ps1 -IncludeParticleTextAssetGeneration`。后者会验证并
   更新面板、manifest 与字形源资源。
3. 执行 `dotnet build --no-restore` 和 Menu Studio Node 测试。
4. 执行 `pwsh -File .\tools\build_source2_assets.ps1`，部署后重载插件/服务器，并测试
   `!ptext` 的静态行、速度行、跨 bank CJK 文本以及关闭/重开。

生成的 Source 2 面板输出已忽略，因为它们可复现；应提交定义、生成器、模板、manifest、
运行时代码和文档。已特意移除废弃的 native RenderText fallback 与静态逐字 segment 生成分支：
CS2 返回的字体句柄不可用，保留一条永远到不了的第二渲染器只会让测试和维护变得含糊。
