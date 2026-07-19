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

## 唯一受支持的运行时拓扑

```text
定义 -> 生成器 -> manifest + 57 个共享的 64-sequence VTEX/VPCF
                         |
                         v
玩家会话 -> 固定根面板 + 当前(逻辑文字段, bank)的 live batch
                         |
                         v
                 仅在值变化时更新控制点
```

一个逻辑文字段有 7 个字形槽。运行时对每个**当前实际需要**的 `(文字段, bank)` 创建一个
持久的 `segment_live_bank_M` 实体，不是每个字一个实体。7 个汉字通常只需一个 batch；
跨 bank 的文本才按 bank 增加 batch。新的值不再使用某 bank 时会关闭该 batch，因此玩家
连续输入落在很多 CJK 区间的文本也不会让会话实体越积越多。

渲染器经 CP16/17/33/34 获得全部 7 个全局字形 ID，只把属于自身 64-sequence bank 的 ID
映射到本地 frame，其他槽位完全透明。每个字形 batch 与面板位于同一屏幕平面，并使用明确的
前景 renderer depth bias，防止独立 `info_particle_system` collection 被半透明卡片混合到后面。
值变化时只写相同的复制 CP 契约，不会对每一位数字执行 Stop/Start；所以速度行应与所有动态行
一样稳定。

## 为什么保持每 bank 64 个 sequence

默认 `full-common` 包有 3630 个字形，按 64 分为 57 个 bank。改成 32 会变成 114 个
VPCF/VTEX，改成 16 会变成 227 个。这会增加预缓存记录、加载时间、资源表压力和状态切换，
却不会降低本面板当前 7 槽 CP 更新负载。

生产默认保持 64。只有在代表性客户端的实际 profile 证明纹理内存或编译时间收益足以抵消
资源数量翻倍时，才测试 32。不要采用每字一个 VTEX/VPCF。

## 刷新、生命周期与可见性规则

- `Once` 仅在打开时采样；`Poll` 按配置间隔比较；`Push` 只由
  `TryPushParticleTextRowValue` 或 `ptext_set` 改变。值相同不写 CP。
- 服务端等待初始 CP 状态有短暂复制窗口后才 Start；关闭时先写 VPCF 的结束信号再删除实体。
- 面板实体仅发送给所属玩家。回合切换、断开、显式关闭、无效句柄和 manifest 重载都走同一套
  清理路径。
- `ptext_layout reload` 先关闭全部会话，再只重开命令调用者的面板，避免旧字形映射残留。

## 开发流程

1. 修改 `particle_text_ui.json`，或使用 `menu-studio.cmd`。
2. 执行 `pwsh -File .\tools\build_menu.ps1 -NoOpen`，验证并重新生成面板资源与预览。
3. 执行 `dotnet build --no-restore` 和 Menu Studio Node 测试。
4. 执行 `pwsh -File .\tools\build_source2_assets.ps1`，部署后重载插件/服务器，并测试
   `!ptext` 的静态行、速度行、跨 bank CJK 文本以及关闭/重开。

生成的 Source 2 面板输出已忽略，因为它们可复现；应提交定义、生成器、模板、manifest、
运行时代码和文档。已特意移除废弃的 native RenderText fallback 与静态逐字 segment 生成分支：
CS2 返回的字体句柄不可用，保留一条永远到不了的第二渲染器只会让测试和维护变得含糊。
