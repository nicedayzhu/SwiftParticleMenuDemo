# SwiftParticleMenuDemo 技术白皮书

> 文档版本：0.2
> 最近技术审计：2026-07-27
> 适用范围：SwiftParticleMenuDemo 当前工作区

## 摘要

SwiftParticleMenuDemo 是一套面向 Counter-Strike 2 和 SwiftlyS2 的服务端驱动粒子界面实验框架。它不向客户端注入自定义 Panorama XML，而是复用 Source 2 粒子资源、持久网络粒子实体、服务器控制点以及服务端输入事件，构造随主视角显示的菜单、动态信息面板和交互式 Demo。

项目的核心不是“把图片做成粒子”，而是把界面状态压缩到少量网络控制点中：

- 一个持久根粒子承载预先生成的界面子树；
- 服务端根据视角变化维护虚拟光标并执行命中判定；
- 页码、悬停、光标和布局共享四个服务器控制点槽；
- 离散状态立即同步，连续光标按变化阈值和最小间隔同步；
- 每个会话只向所属玩家传输；
- 关闭时先发送粒子终止状态，再延迟停止和回收实体。

本项目是一项工程实验，不是 Source 2、SwiftlyS2 或 Panorama 的官方组成部分。当前功能的证据等级并不相同；“存在代码”“能够编译”“资源契约通过”和“已在当前版本完成游戏内验收”必须分别理解。21 点单机 Demo 已于 2026-07-27 完成当前画面与基本玩法验收，但该结果不覆盖联机、双客户端隔离、系统化规则边界或性能基准。

## 1. 问题与适用场景

常规游戏界面通常依赖客户端 DOM、布局文件和事件脚本。在服务器插件不能部署自定义 Panorama 界面，或希望把交互逻辑保留在服务端时，可使用粒子作为有限的图形输出通道。

直接为面板、每个选项、高亮和光标分别创建网络实体，会带来以下问题：

1. 每个玩家使用较多网络实体；
2. 翻页和文字变化可能频繁创建、删除粒子；
3. 每 tick 更新连续光标会产生无意义的小幅网络变化；
4. 私有菜单可能因默认实体传输策略被其他玩家接收；
5. 同一 tick 内停止并删除粒子时，客户端可能来不及处理结束状态；
6. 粒子资源和服务器代码版本不一致时，故障往往只表现为“看不到”或位置异常。

本项目针对的是小规模、服务器权威、构建期资源可控的 HUD 类界面。它不试图替代完整客户端 UI 框架。

## 2. 设计目标

### 2.1 目标

- 不加载项目自定义的 Panorama XML；
- 交互状态和业务动作由服务器维护；
- ScreenLocked 菜单以一个联网根粒子实体承载；
- 状态变化尽量复用既有实体和控制点；
- 支持按玩家隔离传输；
- 资源可由配置和模板重复生成；
- 对预缓存、控制点更新和实体清理采用明确生命周期；
- 提供离线设计、预览、生成和自动化静态验证。

### 2.2 非目标

- 不提供 DOM、自动布局、可访问性树或客户端输入焦点；
- 不支持运行时任意生成新纹理；
- 不保证无限字符、段落排版或自动换行；
- 不承诺可用于大规模全服并发 UI；
- 不直接发送 `CUserMsg_ParticleManager` CREATE 消息；
- 不把离线预览或编译通过等同于游戏内可用。

## 3. 总体架构

```mermaid
flowchart LR
    A["Menu Studio / JSON"] --> B["生成器"]
    B --> C["PNG / MKS / VTEX / VPCF 源资源"]
    B --> D["menu_config.json / C# action stub"]
    C --> E["Source 2 ResourceCompiler"]
    E --> F["客户端与服务器同版编译资源"]
    D --> G["SwiftlyS2 插件"]
    G --> H["会话状态机"]
    H --> I["视角差分虚拟光标"]
    I --> J["服务器命中与动作分发"]
    H --> K["控制点编码与增量同步"]
    K --> L["owner-only CParticleSystem"]
    L --> F
```

系统分为四层：

| 层 | 职责 | 主要位置 |
| --- | --- | --- |
| 创作层 | 菜单树、文字行、主题和预览 | `menu_definition.json`、`particle_text_ui.json`、`tools/menu_designer` |
| 生成层 | 分页、图片、图集和 VPCF 拓扑 | `tools/build_menu.ps1`、`tools/generate_*_assets.ps1`、`tools/templates` |
| 运行时层 | 会话、输入、命中、状态同步和清理 | `src/*.cs` |
| 部署层 | 资源编译、Workshop 分发和插件部署 | `tools/build_source2_assets.ps1`、`build_and_deploy.ps1` |

## 4. 粒子执行路径的选择

Source 2 中不同粒子能力的语义不能混用：

| 路径 | 适合用途 | 本项目用法 |
| --- | --- | --- |
| `DispatchParticleEffect` | 一次性、由 VPCF 自行结束的短效果 | 声音/提示等瞬时视觉反馈的候选路径 |
| `info_particle_system` / `CParticleSystem` | 长生命周期、可改变控制点、可按实体设置传输 | 菜单、文字、图集和 21 点的主要承载方式 |
| `CUserMsg_ParticleManager` | 引擎内部索引化粒子协议 | 不作为普通插件便利 API 使用 |

项目中的交互界面选择持久 `CParticleSystem`，因为它需要在多个 tick 中保留实体身份、修改服务器控制点、显式 Start/Stop，并对不同玩家设置 transmit 状态。

## 5. 交互菜单协议

### 5.1 持久根粒子

ScreenLocked 菜单为每个打开菜单的玩家创建一个网络根粒子。根资源直接挂载：

- 静态外框；
- 页面状态；
- 每页固定槽位的项目；
- 当前项目高亮；
- Previous、Next、Close 高亮；
- 粒子光标。

页面和项目节点由构建工具预先生成。运行时翻页或悬停只修改控制点，不重新创建整个界面实体。

### 5.2 四控制点复合编码

SwiftlyS2 当前 `CParticleSystem` 暴露四个服务器控制点向量槽。项目把它们映射到 CP16、CP17、CP33 和 CP34：

| 控制点 | 当前菜单中的含义 |
| --- | --- |
| CP16.xyz | 精灵颜色 |
| CP17.x | 粒子寿命/终止信号 |
| CP17.y | 透明度或资源专用通道 |
| CP17.z | 当前页编号加一 |
| CP33.x/y | ScreenLocked 原点 |
| CP33.z | 虚拟光标 X |
| CP34.x | 整体缩放 |
| CP34.y | 当前 hover 目标 |
| CP34.z | 虚拟光标 Y/行位置 |

更新时同时调用 `ServerControlPointAssignmentsUpdated()` 和 `ServerControlPointsUpdated()`。仅修改服务端对象内存而不标记网络属性更新，客户端可能收不到变化。

### 5.3 初始化顺序

HUD 粒子采用以下顺序：

1. 创建 `info_particle_system`；
2. 以非活动状态完成 `DispatchSpawn`；
3. 设置不保存、不冻结等属性；
4. 分配并写入完整初始控制点；
5. 对所属玩家允许 transmit，对其他玩家禁止 transmit；
6. 最后启动粒子。

这样做是为了避免子粒子在控制点复制前读取默认值，产生错误页码、错误位置或短暂闪烁。

## 6. 服务端虚拟光标

服务端在相邻 tick 读取玩家偏航角和俯仰角，计算归一化差值：

```text
Δyaw   = Normalize(yaw(t)   - yaw(t-1))
Δpitch = Normalize(pitch(t) - pitch(t-1))
```

为过滤传送、重连或外部视角设置产生的不连续变化，单次差值限制在 `[-12°, 12°]`。随后：

```text
cursorX = Clamp(cursorX - Δyaw × sensitivityX, -xLimit, xLimit)
cursorY = Clamp(cursorY + Δpitch × rowsPerPitchDegree, rowMin, rowMax)
```

命中判定在服务器完成：

- 项目区域按连续行位置映射到菜单项；
- 页脚区域再按 X 区间区分 Previous、Next 和 Close；
- 服务器只接受当前会话、当前页面和有效目标对应的激活动作。

输入同时兼容高层按键事件和原始按钮边沿，并使用短时间防抖，避免一次物理输入先翻页、又触发新页面中的项目。

## 7. 分级状态同步

状态被分为：

- 离散状态：hover 目标、页码；
- 连续状态：光标 X 和 Y。

离散状态变化时立即更新。连续状态只有在相对最近已发送位置达到 `CursorXStep` 或 `CursorRowStep`，并满足 `CursorSyncIntervalMs` 时才更新：

```text
if selectionChanged or pageChanged:
    send()
else if cursorMovedBeyondThreshold and minIntervalElapsed:
    send()
else:
    skip()
```

该策略的目标是减少没有可见意义的控制点写入，不代表项目已经完成网络带宽或大规模并发基准测试。实际节省量仍需在明确的服务器 tick、玩家数量和输入轨迹下测量。

## 8. 可见性与生命周期

### 8.1 按玩家隔离

持久粒子不用瞬时特效的 `CRecipientFilter` 控制可见性。项目遍历有效玩家：

- 对会话所属 slot 设置 `SetTransmitState(true, slot)`；
- 对其他 slot 明确设置 `false`；
- 会话存续期间按配置周期刷新传输状态；
- 新玩家连接时重新应用已有会话的隔离状态。

多客户端隔离仍需要双客户端游戏内测试，代码存在不等同于当前构建已经通过隔离验收。

### 8.2 关闭流程

关闭界面时：

1. 找到被映射为 CP17 的服务器槽；
2. 写入 `CP17=(-1, 0, 0)` 并标记控制点更新；
3. 保留实体约 0.05 秒，使终止状态有机会复制；
4. Stop 并把 Active 设为 false；
5. 约 0.35 秒后通过保存的实体 handle 再次校验并 Despawn。

插件卸载时取消事件订阅、关闭各类会话、处理待回收 handle。断线、换图、热重载和延迟回调仍应作为独立的游戏内生命周期测试项目。

## 9. 动态文字

Particle Text Runtime 把构建期字符集划分为多个物理字形 bank。当前默认字符集由常用汉字、英文、数字、标点和补充字符组成：

- 每个物理 bank 最多 64 个 sequence；
- 每个文字段包含 7 个字形槽；
- 一行最多 21 个 Unicode 标量，拆为 1–3 段；
- Unicode 标量映射为全局序列号，再分解为 bank 编号和 bank 内 sequence；
- 运行时只为当前文字实际使用的 `(segment, bank)` 创建或复用根粒子；
- 已不再使用的 bank 根会被回收；
- 字符串未变化时跳过控制点更新。

这种设计避免生成单张超大字形纹理，也避免实体数量随历史出现过的字符库无限增长。它仍是构建期字符集方案，不支持未打包字符的运行时纹理生成。

## 10. Sequence Atlas 实验

`!patlas` 用一张包含 `0–9` 和空白帧的 VTEX 验证存活粒子是否能从控制点持续更新 `PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`。

理论拓扑由传统的：

```text
1 个根 + 4 个槽 × 10 个数字选择粒子 = 41 个粒子系统
```

缩减为：

```text
1 个根 + 4 个 sequence 槽粒子 = 5 个粒子系统
```

“41 到 5”是资源拓扑计数，不是网络字节、GPU 时间或 FPS 的实测结论。当前审计未重新执行 `!patlas` 游戏内切换测试，详见验证状态报告。

## 11. 21 点单机模块

21 点用于验证多组 sequence atlas、服务端状态机和复合粒子 HUD 的组合。代码把：

- `BlackjackGame`：牌堆、手牌、点数和结算；
- `BlackjackSession`：玩家、光标、粒子句柄和 transmit；

分成不同对象。牌面、分数和状态通过既有实体的控制点更新。

截至 2026-07-27：

- C# 插件构建为 0 警告、0 错误；
- 资源生成和 Source 2 契约验证通过，包含 7 VTEX、29 VPCF、9 VSND；
- 本地 override VPK、默认专服 VPK 和插件 DLL 已完成部署与哈希校验；
- 用户已在实际 CS2 环境确认画面、虚拟光标、HIT/STAND、发牌与结算动画、
  事件音效和新一局/关闭流程满足预期；
- 单个玩家会话使用 7 个私有持久粒子实体；独立结算根使胜利弹跳和失败震动
  不会带动点数与牌面；
- 双客户端隔离、所有规则边界、生命周期压力与性能仍属于待验证范围。

## 12. 资源可重复生成

建议把源和生成物理解为：

```text
JSON / 字符集 / 模板 / 原始图片
        ↓
PowerShell 生成器
        ↓
PNG / MKS / VTEX / VPCF 源
        ↓
Valve ResourceCompiler
        ↓
客户端和服务器同版编译资源
```

`tools/templates` 是粒子文本结构的源模板，`resources_src` 是可再生成输出。普通内容修改应从 `menu_definition.json`、`particle_text_ui.json` 或 Menu Studio 开始，不应直接手改批量生成的粒子文件。

自定义 VPCF 必须在 `OnPrecacheResource` 生命周期注册。发布时客户端和服务器需要安装同一版已编译资源，否则可能出现资源缺失、旧资源覆盖或控制点语义不一致。

## 13. 代码导航

| 主题 | 文件 |
| --- | --- |
| 主菜单会话、输入、控制点和清理 | `src/SwiftParticleMenuDemoPlugin.cs` |
| 菜单动作注册 | `src/MenuActions.cs` |
| 动态数值 HUD | `src/DynamicTextDemo.cs` |
| Sequence Atlas PoC | `src/ParticleAtlasPoc.cs` |
| Particle Text 会话和 bank 管理 | `src/ParticleTextDemo.cs` |
| Unicode 字形映射 | `src/ParticleGlyphAtlas.cs` |
| 七字形控制点打包 | `src/ParticleTextControlPointCodec.cs` |
| 21 点实验模块 | `src/BlackjackDemo.cs` |
| 菜单生成入口 | `tools/build_menu.ps1` |
| 资源生成编排 | `tools/generate_menu_assets.ps1` |
| 项目自动验证 | `tools/verify_menu.ps1` |

## 14. 验证与可复现性

快速验证：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\verify_menu.ps1
```

该命令验证菜单生成、嵌套菜单、当前配置更新、菜单/Blackjack 资源源文件生成
和 C# 插件构建。默认跳过完整 Particle Text 字形生成。

包含菜单资源源文件生成：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\verify_menu.ps1 -IncludeParticleTextAssetGeneration
```

这些命令仍不等同于：

- Valve ResourceCompiler 全量编译；
- 客户端和专用服务器部署；
- 双客户端 owner-only 隔离；
- 断线、换图、卸载和热重载；
- 不同分辨率、HUD 缩放和地图亮度；
- 性能和网络带宽基准；
- 系统化穷举 21 点规则边界。

自动化、资源契约和人工验收的证据边界在本节与“当前限制”中分别记录。

## 15. 发布时如何保留明确日期

单独写在 README 中的日期容易与代码版本脱节。公开发布时建议同时保留：

1. 一个干净 Git 提交；
2. 带版本号的 Git tag，例如 `v0.1.0`;
3. 托管平台 Release 页面及 UTC 发布时间；
4. Release 附件的 SHA-256；
5. 自动化、资源契约和人工验收记录；
6. 游戏内截图或视频原文件及对应提交号；
7. `CHANGELOG` 或 Release notes 中的功能状态和已知限制。

如选择开源，还需要在公开前明确许可证。当前仓库没有根目录 `LICENSE`，第三方素材说明不能替代项目代码许可证。

## 16. 当前限制

- SwiftlyS2 NuGet 依赖目前使用浮动版本 `*`；当前本地解析为 1.4.3，但重新 restore 可能得到不同版本。正式 Release 应固定版本或提交依赖锁文件。
- 缺少持续集成配置，验证目前依赖本地执行。
- 现有游戏截图证明部分界面曾在游戏中运行，但尚未绑定到正式 tag、环境版本和测试记录。
- owner-only、清理、资源一致性等关键性质主要由实现和历史运行支持，缺少可重复的多客户端验收报告。
- 还没有网络字节、服务器帧时间、客户端 FPS、实体峰值和并发规模基准。
- 21 点当前只完成单机庄家 Demo 的画面与基本玩法验收，尚未实现联机对战。

## 17. 相关文档

- [菜单交互实现原理](menu-interaction-internals_CN.md)
- [Particle Text Runtime](particle-text-runtime_CN.md)
- [粒子实验与验证](particle-experiments_CN.md)
- [菜单资源生成器](menu-resource-generator_CN.md)
- [Workshop 正式部署](workshop-deployment_CN.md)
- [第三方素材说明](../THIRD_PARTY_ASSETS.md)
