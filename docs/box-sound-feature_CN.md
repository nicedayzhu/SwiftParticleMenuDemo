# 娱乐音效箱

## 玩家流程

1. 玩家存活时在聊天框输入 `!box`。
2. 插件直接打开四宫格菜单，不创建或掉落武器箱实体。
3. 移动鼠标选择图片，按 `E` 或鼠标左键播放；菜单保持打开，按 `R` 或 `Esc` 关闭。

## 游戏内效果

![CS2 游戏内的娱乐音效箱菜单](images/box-sound-menu-in-game.png)

当前为便于开发的直接打开测试模式，`EnableBoxEntityDrop` 与“靠近并对准箱子按 `E` 打开菜单”的入口均暂时关闭；原有的武器箱创建、重力掉落、距离、准星射线与遮挡代码仍保留，可通过代码开关恢复。

菜单使用一个 1024×1024 的 HUD 根粒子：外框、四张图片和四个高亮框都是同尺寸的透明画布图层，并共享同一个面板缩放。四个图片区域由生成脚本中的精确矩形定义，不再通过多个独立粒子的缩放和偏移拼接。指针直接复用项目已有的 `menu_cursor.vpcf`，作为根粒子的子粒子继承相同缩放与控制点。

游戏内并不读取系统鼠标坐标；四宫格同样把玩家视角变化累加为服务端虚拟光标，
再用 CP33/CP34 驱动指针和高亮。输入、点击与粒子同步的完整原理见
[菜单交互实现原理](menu-interaction-internals_CN.md)。
如果要把四格改成三图或扩展其他图片菜单，见
[可复用虚拟光标粒子菜单开发指南](reusable-particle-menu-guide_CN.md)。

界面标题为“V 社神秘宝箱”。外壳与选项槽使用军火补给箱风格的切角硬边、黄黑警戒条、铆钉、设备编号和工业分隔线，不使用通用的大圆角卡片样式。

运行时模型路径是：

```text
models/props/crates/csgo_drop_crate_breakout.vmdl
```

它对应 `pak01_dir.vpk` 中的编译资源 `models/props/crates/csgo_drop_crate_breakout.vmdl_c`。SwiftlyS2 预缓存和实体 keyvalue 使用未编译后缀 `.vmdl`，无需抽取 VPK。

该展示模型没有 `prop_physics` 所需的 VPhysics 网格，因此不能直接作为物理实体使用。插件使用非实体物理的动态模型负责显示，并通过 hull trace 计算下落和落点，避免控制台出现 `Cannot create physics for prop_physics`。

## 图片素材

仓库根目录的用户素材映射如下：

| 原图 | 四宫格项目 | 生成资源 |
| --- | --- | --- |
| `assets/box-sounds/dagoujiao.png` | 大狗叫 | `box_sound_big_dog_bark.png` |
| `assets/box-sounds/hajimi.jpg` | 哈基米 | `box_sound_hakimi.png` |
| `assets/box-sounds/yuanshenqidong.jpg` | 原神启动 | `box_sound_genshin_start.png` |
| `assets/box-sounds/baonengqi.jpg` | 爆能器 | `box_sound_spike.png` |

执行以下命令会把原图等比例缩放到 1024×1024，非正方形区域用深色补齐；脚本不会裁剪或替换原图内容。随后它会生成相应的 MKS、VTEX 和 VPCF：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_box_sound_resources.ps1
```

`tools/build_source2_assets.ps1` 和总部署脚本已经自动调用这一步。

## 补充音频

四个 MP3 已放在 `resources_src/sounds/dagou/`，构建脚本会递归同步并直接交给 Resource Compiler。MP3 输入会生成同目录、同文件名的 `.vsnd_c` 输出；插件与 `config/runtime/box_sounds.json` 均使用不带 `_c` 的 `.vsnd` 资源路径。

当前映射为：

| 菜单项 | MP3 源文件 | 运行时资源路径 |
| --- | --- | --- |
| 大狗叫 | `dagoujiao.mp3` | `sounds/dagou/dagoujiao.vsnd` |
| 哈基米 | `hajimi.mp3` | `sounds/dagou/hajimi.vsnd` |
| 原神启动 | `yaunshen.mp3` | `sounds/dagou/yaunshen.vsnd` |
| 爆能器 | `baonengqi.mp3` | `sounds/dagou/baonengqi.vsnd` |

如需替换四个固定菜单项之一的音频，填写不带 `_c` 的资源路径，例如：

```json
{
  "id": "big_dog_bark",
  "label": "大狗叫",
  "sound": "sounds/dagou/big_dog_bark.vsnd"
}
```

`label` 仅用于服务端提示；四宫格上的可视名称由图片生成脚本烘焙进 PNG。修改可视名称时，请同时调整 `tools/prepare_box_sound_images.ps1` 并重新生成、编译资源。

路径必须满足：

- 以 `sounds/` 开头；
- 以 `.vsnd` 结尾，而不是 `.vsnd_c`；
- 只包含字母、数字、`/`、`_`、`-`、`.`。

插件会预缓存通过上述校验的音频路径，并只把通过校验的路径传给播放命令。

`config/runtime/box_sounds.json` 的其他配置：

- `interactionDistance`：箱子最大交互距离，限制为 80–400，默认 190。
- `dropLifetimeSeconds`：箱子自动清理时间，限制为 30–900 秒，默认 180 秒。
- `broadcastToAllPlayers`：`false` 时只有选择者播放；设为 `true` 时对当前所有有效玩家播放。

修改 `config/runtime/box_sounds.json` 后需要重新发布并重载或重启插件，预缓存清单会在下一次地图资源预缓存阶段生效。

运行时固定识别 `big_dog_bark`、`hakimi`、`genshin_start` 和 `spike` 四个 ID；额外 ID 不会自动新增菜单格。资源构建只镜像项目拥有的 `resources_src/sounds/dagou` 目录，不会触碰当前 addon 下的其他音频目录；删除或重命名 Box MP3 时，对应的旧内容源文件会在下次构建中清理。

## 构建

只验证 C#：

```powershell
dotnet build .\SwiftParticleMenuDemo.csproj --no-restore
```

生成并编译 Source 2 资源：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

完整构建与部署仍可使用仓库现有的 `build_and_deploy.ps1`。客户端与服务器必须安装相同的自定义 VTEX/VPCF 编译资源。
