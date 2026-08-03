# 私有 SMB 粒子版开发与复现

功能范围和实机验收清单见
[CS2 粒子版 SMB：功能实现与验收状态](smb-implementation-status_CN.md)。

## 输入与隐私边界

默认输入：

```text
smb_asset_source/rom/smb.nes
.external/super-mario-bros-in-godot/
..\res_sound\super-mario-bros\
```

声音目录应包含 16 个编号 MP3 和
`NES - Super Mario Bros. - Miscellaneous - Sound Effects` WAV 子目录。
导入器保留 MP3 压缩编码并读取实际时长，事件短音效则保留 WAV；两者共同生成
循环/非循环音乐与事件音效契约。背景音乐直接交给 ResourceCompiler，避免先展开为
44.1 kHz 双声道 PCM 后把 VPK 放大约 100 MiB。

默认私有输出：

```text
smb_asset_source/generated/
smb_asset_source/source_manifest.json
smb_asset_source/extraction_report.json
smb_asset_source/sounds/*.wav
smb_asset_source/sounds/music_*.mp3
smb_campaign.local.json
smb_asset_manifest.local.json
resources_src/materials/swift_particle_menu/smb_private_*
resources_src/particles/swift_particle_menu/smb_*
resources_src/sounds/dagou/smb_private/*.wav
resources_src/sounds/dagou/smb_private/music_*.mp3
resources_src/soundevents/soundevents_swift_particle_menu_smb.vsndevts
```

这些路径均由 Git 忽略，也不会进入普通 publish。不要提交、发布或转发 ROM、
抽取像素、私有音频、`.local.json` 或对应编译资源。

## 重新生成

要求 PowerShell 7、Python 3、Pillow、FFprobe、固定提交
`97295a82de334b118ce88781b490c6afcc4cdd3c` 的参考工程，以及用户本地 ROM/声音。

```powershell
pwsh -NoProfile -File .\tools\extract_smb_private_assets.ps1
pwsh -NoProfile -File .\tools\generate_smb_private_source2.ps1
pwsh -NoProfile -File .\tools\build_source2_assets.ps1
```

流程结果：

1. 验证 iNES/NROM 与 ROM 哈希；
2. 导出 45 份关卡源、137 个主题元块和 147 个角色帧；
3. 从 ROM 元块表补全参考工程遗漏的桥、弹簧底座和水下横管；
4. 生成按 1-1 至 8-4 排列的 32 个正式关卡，并按反汇编区域指针接入 13 个附属区域；
5. 导入 20 类事件音效映射和 16 首音乐；
6. 为每组关卡生成“全局地块编号 → 局部 atlas 编号”映射，只保留实际引用帧；
7. 自动聚类关卡元块，将每个边缘裁切 atlas 控制在
   ResourceCompiler 安全阈值 920 sequence 以内；
8. 生成 VTEX/MKS/VPCF、VSND、逐玩家音乐 VSNDEVTS 和本地运行时清单。

当前一次完整生成得到 9 个图块集、6849 个边缘裁切序列，最大单集为 905。
该数字由素材内容自动决定，代码不能假定固定图块集数量。920 不是 MKS 的理论
1024 上限，而是为 ResourceCompiler 的 128 KiB 非流式序列元数据限制预留余量。

HUD 字形不使用关卡背景调色板。抽取器将所有可见字形像素固定映射到 NES `$30`
白色，即 `RGB(236,238,236)`；验证脚本会逐像素拒绝粉色或其他错误颜色。

## 运行时数据契约

`SmbCampaign` 读取：

- `id`、`theme`、`goalKind`；
- `spawnX`、`spawnY`、`goalX`、400 秒限制；
- `startArea` 与管道、侧管、藤蔓、返回页、世界传送路线；
- 15 行 metatile（原版 13 行加 2 行 HUD）；
- 展开后的敌人、平台、弹簧、炮弹、火棒、Bowser 和结尾角色。

`SmbAssetManifest` 读取：

- `tileEdgeClips` 与 `levelTileSets`；
- `backgroundSequences`；
- 147 个 `spriteSequences`；
- 20 类 `eventSounds` 与 16 个带路径、SoundEvent 名称、时长和循环标记的
  `musicTracks`；
- background、tile、actor、HUD、WORLD HUD 和 settlement 粒子路径。

公开的 `smb_campaign.json` 与 `smb_asset_manifest.json` 只是无版权素材的安全回退
契约。私有文件存在时优先加载 `.local.json`。

以下内容都是私有素材的可复现生成物，不纳入 Git：

- `smb_asset_manifest.local.json`、`smb_campaign.local.json`；
- `resources_src/materials/swift_particle_menu/smb_private_*`；
- `resources_src/particles/swift_particle_menu/smb_*`；
- `resources_src/sounds/dagou/smb_private/`；
- `resources_src/soundevents/soundevents_swift_particle_menu_smb.vsndevts`。

版本库只保存抽取器、生成器、schema、公共占位清单和验证脚本。这样既避免提交
ROM/音频衍生内容，也避免数千个 PNG、MKS、VTEX、VPCF、WAV 和 MP3
重复占用历史。

## 音乐状态机

正常游戏按主题选择 Overworld、Underground、Underwater 或 Castle；100 秒警告后
切换对应 Hurry 版本。无敌星覆盖主题音乐；死亡、Game Over、普通过关、世界完成和
8-4 结尾使用各自非循环音乐。循环由清单中的 FFprobe 时长调度，切换或关闭时向该
玩家发送对应音乐 GUID 的 `CMsgSosStopSoundEvent`。

音乐不能用客户端控制台 `play`/`stopsound` 作为成对生命周期接口：CS2 允许服务端
执行 `play`，但 `stopsound` 是作弊受限命令。生成器因此为 16 首音乐创建
`csgo_mega` SoundEvent，并严格使用该类型要求的 `vsnd_files_track_01` 字段。事件
沿用 CS2 自带 UI 声音的 `UI` mixgroup、无距离衰减和未过滤立体声曲线；SwiftlyS2
以 `SourceEntityIndex = -1` 在接收者位置发声，因此只对所属玩家居中播放，同时不受
`snd_musicvolume = 0` 影响。运行时保存 Emit 返回的 GUID，并在 `F` 退出、暂停、切换
曲目和循环重播前精确停止该 GUID。事件短音效仍使用原有一次性播放路径，不会被退出
音乐清理误伤。

自定义事件生成到插件唯一命名的根资源
`soundevents/soundevents_swift_particle_menu_smb.vsndevts`，并在地图 precache 阶段
显式加入资源清单。这与 Quake Sounds 的“唯一事件文件 + 显式 precache + 命名事件
Emit”链路一致，也与 SwiftlyS2 AdminSounds 的 `SoundEvent(eventName, volume, pitch)` +
玩家 slot 接收者用法一致，可避免多个 addon 共用 `soundevents_addon.vsndevts` 时的
资源覆盖。16 个曲目事件继承同一个 `SwiftParticleMenu.SMB.Base`，只覆盖音频路径和
时长。

参考依据：

- [Valve：CS2 Workshop Tools / Addon Sounds](https://developer.valvesoftware.com/wiki/Counter-Strike_2_Workshop_Tools/Addon_Sounds)；
- [Valve：Soundevents](https://developer.valvesoftware.com/wiki/Zh/Destinations/Adding_Sound/Soundevents)；
- [CS2 音频自定义编写与编译](https://buyi.dev/2024/cs2-snd/)；
- [Kandru/cs2-quake-sounds](https://github.com/Kandru/cs2-quake-sounds) 及其
  [事件资源](https://github.com/Kandru/cs2-quake-sounds-resources)；
- [SyntX34/swiftlys2-AdminSounds](https://github.com/SyntX34/swiftlys2-AdminSounds)；
- [GianniKoch/EndRoundSounds](https://github.com/GianniKoch/EndRoundSounds)，仅作为
  直接 `play` 路径对照，不用于需要 GUID 停止的背景音乐。

`1.38.0-smb-ui-audio` 已于 2026-07-28 通过单客户端实测：背景音乐可听见，`F`
退出后音乐停止。完整 32 关逐关和双客户端隔离仍应单独回归。

死亡状态维持 240 帧，确保约 3.85 秒的 Lost A Life 音乐不会被关卡主题提前截断。

## 渲染同步与性能

游戏逻辑仍以固定 60 Hz 模拟。`SmbRenderSyncIntervalMs = 15` 允许粒子网络呈现在
64 tick 服务器上基本每个 tick 同步一次，观感比此前约 30 Hz 的限频更连贯；这个值
控制的是服务端向粒子控制点提交画面状态的频率，不会直接改变 CS2 引擎自身的渲染
FPS。空白图块根和角色根按需创建，控制点编号只在根创建时分配，角色状态仅在实际
变化时发送，因此 15 ms 同步频率下仍能控制实体和网络更新开销。

2026-08-03，在私有素材已经安装的本机环境中，用户执行以下默认部署命令后进服
验证，确认当前画面效果良好、帧率观感舒适：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

## 验证与部署

```powershell
pwsh -NoProfile -File .\tools\extract_smb_private_assets.ps1
pwsh -NoProfile -File .\tools\generate_smb_private_source2.ps1
pwsh -NoProfile -File .\tools\validate_smb_asset_source.ps1
```

上述 SMB 数据验证不启动 `.NET`、Godot 或游戏 EXE。插件的服务器部署属于独立流程，
不作为关卡数据生成的前置条件。

本地部署开关只用于素材所有者的客户端/专用服务器，不能用于 Workshop、公开服务器
或对外发布。

操作键为 `A/D`、`S`（进入管道）、`W/Space`、`Shift`、`E`、`Tab`、`R` 和 `F`。
SMB 不再绑定 `Mouse1`，避免与 CS2 主武器攻击、后坐力和粒子画面更新互相干扰。
`Esc` 在 CS2 实测中无法作为可靠退出键，因此 SMB 不注册也不提示 `Esc`。
