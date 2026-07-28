# 私有 SMB 粒子版开发与复现

整体功能、地图状态、已实现/未实现矩阵及实机验收清单见
[CS2 粒子版 SMB：功能实现与验收状态](smb-implementation-status_CN.md)。

## 当前状态

项目已接入用户自备的 `Super Mario Bros.` iNES ROM，并按
[`aydenspringer/super-mario-bros-in-godot`](https://github.com/aydenspringer/super-mario-bros-in-godot)
提交 `97295a82de334b118ce88781b490c6afcc4cdd3c` 的布局表在本机抽取资源。
ROM、PNG、用户提供的原版 WAV、Source 2 派生资源、运行时清单与原版关卡数据都被
Git 忽略，不会进入发布包。

目前可玩的私有关卡是原版 WORLD 1-1：

- 15×223 运行时图块（原版 13 行，顶部补两行 HUD）；
- 原版主题 metatile 编号和逐格渲染帧；
- 原版旗杆位置、400 秒计时和 17 个展开后的 Goomba/Koopa 实例；
- 不可见 1UP 砖块的碰撞、显现和 1UP 道具；
- 原版 CHR 字体 HUD、Mario/Goomba/Koopa/道具动画帧；
- 19 类原版事件音效，包括跳跃、金币、方块、道具、受伤、死亡、暂停、
  过关、时间换分提示和烟花；
- 60 Hz 固定时间步、1/256 像素整数物理；
- 行走、跑步、滑步、可变高度跳跃、砖块/问号块、成长、火球、踩踏、
  分数、金币、生命、死亡、Game Over，以及旗杆下滑、转身、自动走入城堡、
  时间换分、城堡升旗和按原版时间尾数触发的烟花；
- 16×15 可见窗口，并额外提交 1 列右侧滚动缓冲；12 个活动对象槽、每位玩家独立的粒子会话与传输过滤；
- 32 个根粒子拆为 26 个地图组、3 个角色组、1 个动态 HUD 组、1 个结算组和
  1 个背景，
  在降低 overlay 实体开销的同时保证任一实体最多写 4 个服务端控制点槽；
- 背景以 256×256 逻辑载体保持 256×240 NES 画面比例；tile、角色和 HUD 数字分别
  使用 16×16、32×32、8×8 局部载体，所有帧在生成阶段 nearest-neighbor 预放大
  4 倍，1080p 下以 1:1 屏幕像素显示；VTEX 使用无损 `RGBA8888`，从源头避免
  透明大画布采样造成的 tile 拼缝和 DXT/双线性模糊；
- 每个 SMB VPCF 包含 50 ms End Cap 衰减；关闭时调用 `StopPlayEndCap`，
  随后 `DestroyImmediately`，避免长寿命 Overlay sprite 残留。
- 抽取流程额外生成 3568×240 的 `generated/previews/1-1-full.png` 整关图，
  可与外部 1-1 地图拼图对照地形、旗杆和城堡位置。

原版在过关演出后会进入下一关；当前垂直切片只有 WORLD 1-1，因此在完成原版
旗杆/城堡演出后，会显示使用 ROM CHR 字体生成的本地结算卡，列出时间奖励和最终
分数，并提示按 `R` 重玩。这张卡是单关版本的流程收口，不冒充原版独立结算界面。

抽取器还会本地导出参考项目包含的 34 份关卡 JSON 和 132 个主题 metatile。
当前游戏流程只启用 WORLD 1-1；水下、城堡机关以及其余敌人类型尚未接入运行时，
因此不要把“已抽取”理解成“全部 8 个世界均已可玩”。

## 2026-07-28 实机复测结果

本轮单客户端实机复测已通过渲染与关闭生命周期专项验收：

- 云朵、山丘、地面等跨 tile 图案不再出现可见拼缝，局部载体的硬边像素效果正常；
- 再次输入 `!smb` 关闭后，长寿命 Overlay sprite 会立即结束，不再残留游戏画面；
- 用户对当前测试环境中的整体显示效果确认“非常好”。

随后完整跑到 1-1 终点的实测暴露了旧实现的问题：只冻结最后一帧并发送
`Course clear!`，没有旗杆/城堡演出或可继续操作的收口画面。现已补齐上述状态机、
69 帧角色/特效资源、19 类音效映射和结算粒子，并部署到客户端及测试服务器；这部分
仍需重启后再次实机通关验收。

结算修复版本通过 `verify_menu.ps1 -SkipAssetGeneration` 的 5/5 自动检查；Source 2
增量资源为 17 个编译成功、0 个失败、1010 个跳过。部署后的客户端/服务器 VPK 与
插件 DLL 哈希分别一致。自动化覆盖完整通关状态机，但不替代结算动画、双客户端传输
隔离、性能和长时间稳定性的实机验收。

## 私有目录与发布边界

默认输入：

```text
smb_asset_source/rom/smb.nes
.external/super-mario-bros-in-godot/
```

默认私有输出：

```text
smb_asset_source/generated/
smb_asset_source/source_manifest.json
smb_asset_source/extraction_report.json
smb_asset_source/sounds/*.wav
smb_campaign.local.json
smb_asset_manifest.local.json
resources_src/materials/swift_particle_menu/smb_private_*
resources_src/particles/swift_particle_menu/smb_*
resources_src/sounds/dagou/smb_private/*.wav
```

这些路径均在 `.gitignore` 中。`SwiftParticleMenuDemo.csproj` 只把两个
`.local.json` 复制到本地 build 输出，并明确设置 `CopyToPublishDirectory="Never"`。
仓库内的 `smb_campaign.json` 和 `smb_asset_manifest.json` 仍是不含原版
数据/素材的安全回退文件。

## 从 ROM 重新生成

要求：PowerShell 7、Python 3、Pillow、固定版本的参考仓库，以及用户本地提供的
`res_sound/NES - Super Mario Bros. - Miscellaneous - Sound Effects.zip`。

```powershell
pwsh -NoProfile -File .\tools\extract_smb_private_assets.ps1
pwsh -NoProfile -File .\tools\generate_smb_private_source2.ps1
pwsh -NoProfile -File .\tools\build_source2_assets.ps1
```

第一步验证 iNES 头、NROM mapper、PRG/CHR bank，记录 ROM SHA-256，并从 ZIP 安全
导入 19 个运行时事件 WAV；第二步生成 VTEX/MKS/VPCF、私有 WAV 源和本地运行时
清单；第三步增量同步、调用 Source 2 `resourcecompiler.exe`，把 WAV 编译为 VSND_C
并检查输出。

不要提交、发布、压缩或转发 ROM、抽取 PNG、`.local.json`、生成的
`smb_private_*`、私有 WAV 或对应编译资源。

通用 VPK 打包默认剔除这些私有资源。本地客户端/专用服务器联调时必须显式选择：

```powershell
pwsh -NoProfile -File .\build_and_deploy.ps1 -IncludePrivateSmb
```

该开关会把私有编译资源放进本地 override VPK，并把两个 `.local.json` 复制到配置的
本地测试服务器插件目录。不要在 Workshop、公开服务器或对外发布流程中使用它。

## 验证

```powershell
pwsh -NoProfile -File .\tools\verify_menu.ps1 -SkipAssetGeneration
dotnet run --project .\tests\SmbCoreSmoke\SmbCoreSmoke.csproj --no-restore
dotnet build .\SwiftParticleMenuDemo.csproj --no-restore
```

`SmbCoreSmoke` 只是由 `dotnet run` 调用的自动化测试程序集，配置为不生成
Windows EXE。实际 CS2 服务器只加载 `SwiftParticleMenuDemo.dll`，不要从资源管理器
直接启动任何测试输出。

私有文件存在时，验证器还会检查 WORLD 1-1 的 223 列、15 行、第一只 Goomba
位于 X=22、精确 metatile 序列、32 根粒子分组、256×240 有效画面、
`RGBA8888` 纹理、每实体最多 4 个网络槽、19 个事件音效映射和本地
`installed=true` 清单。游戏内先运行
`smb_core_test`，然后用 `!smb` 打开关卡。

验证器同时要求整关预览为 3568×240，并检查跨粒子实体的固定覆盖顺序：
背景 `m_flDepthSortBias=10`、图块 `6`、角色 `3`、HUD `0`、结算卡 `-2`。
Source 2 overlay 按较大值先画、较小值后画，因此结算卡位于最前，不能只依赖
renderer 内部的 `m_flDepthBias`。

按键：

- `A` / `D`：左右移动；
- `W` / `Space`：跳跃；
- `Shift`：跑步；
- `E` / `Mouse1`：火球；
- `Tab`：暂停；
- `R`：重开；在最终结算卡上重玩 WORLD 1-1；
- `Esc`：关闭。

## 数据契约

公开的 `smb_asset_source.schema.json` 只描述文件路径与尺寸契约，不包含任何
原版像素。语义关卡仍可使用字符行；私有精确关卡使用 `theme` +
`metatileRows`。运行时的 `SmbTileCell` 同时保存：

- `Kind`：碰撞、砖块内容与游戏逻辑；
- `FrameKey`：例如 `overworld:84`，用于从私有 atlas 选择精确原版帧。

这样装饰云、山丘、城堡和旗杆可以正常显示而不变成碰撞墙；图块被顶出或破坏后，
则切换回语义帧继续渲染。

当前渲染层提交 16 个可见列和 1 个右侧滚动缓冲列，摄像机偏移按源画面 1 像素量化，
不再每 16 像素整格跳动。角色载体以碰撞盒底边为锚点，并与摄像机使用同一像素网格，
避免 Mario、Goomba 和 Koopa 的 32×32 透明载体被误当成实体碰撞盒而陷入地面。
ScreenLocked 粒子没有真正的矩形裁剪，因此运行时会按每个 1 像素子格偏移，为最左
离场列和最右入场列选择预裁切 sequence。生成器对裁切后的 RGBA 帧去重，WORLD 1-1
当前得到 865 个 atlas sequence，低于 Source 2 MKS 的 1024 序列上限；画面两侧不再
依赖父粒子裁剪，也不会把云、方块或地面画到游戏框外。

用户提供的 `bg-1-1-a.png` 是很有价值的人工对照资料：上半部分约 212 格宽，与
WORLD 1-1 的主要可见段一致。但该文件还包含地下区、署名、隐藏 1UP 标记，且不能
反映砖块被顶、问号块耗尽等动态状态，所以不会直接打包成运行时底图。运行时仍以
ROM 抽取的 metatile 数据为准。
