# 粒子 21 点 Demo

> **状态：私有玩家对庄家模式已通过当前版本游戏内验收**
> 2026-07-27：用户在实际 CS2 环境中确认当前画面、输入、发牌/结算动画、
> 音效及单局交互满足预期。自动化、Source 2 资源契约和本机/默认专服部署
> 同时通过。该结论不覆盖联机对战、双客户端隔离、生命周期
> 压力测试或性能基准。
>
> 2026-07-31：`HIT` 改为独立单牌从右上方牌靴沿弧线飞入目标手牌槽，落位
> 后才更新固定手牌和点数；新增确定性规则测试，覆盖天然 21、Push、爆牌、
> A 的软硬转换、庄家补牌和 S17。

## 设计可行性

从代码结构和已有粒子菜单能力看，该方案具有实现基础：

- ScreenLocked 粒子 HUD 和按玩家传输过滤；
- 由视角增量驱动的虚拟光标；
- `E` / `Mouse1` 确认以及 `R` / `Esc` 关闭；
- 持久粒子的控制点更新、预缓存、断线和卸载清理；
- sequence atlas 在不重建实体的前提下切换图片帧。

21 点规则本身由服务端 C# 状态机计算，客户端只接收牌面和光标对应的
粒子网络状态，因此不会信任客户端提交的牌、点数或胜负结果。

## 当前实现

玩家存活时输入：

```text
!bj
```

也兼容 `!blackjack`、`.bj`、`.blackjack`、`bj` 和 `blackjack`。

玩法：

1. 移动鼠标，把粒子光标放到下方 `HIT` 或 `STAND`。
2. 按 `E` 或 `Mouse1` 确认。
3. 结算后，左侧按钮开始新一局，右侧按钮关闭。
4. `R` 或 `Esc` 随时关闭。

当前模式是“每位玩家一张私有桌，各自对抗系统庄家”。规则是一副牌、每局
重新洗牌、庄家所有 17 点停牌（S17，包括软 17）。支持 A 的 1/11 自动换算、
首发天然 Blackjack 立即结算、玩家爆牌、庄家补牌、同点 Push。当前不包含
下注、筹码、分牌、加倍、保险和投降，因此天然 21 只按胜局显示，不计算
3:2 赔付。

所有牌序、点数、庄家行为和结算均在服务端完成；客户端只提交 `HIT` / `STAND`
意图并接收粒子状态。玩家之间不共享牌靴，不会因加入顺序、他人操作速度或
掉线得到不同规则待遇。

## 渲染结构

牌组使用 OpenGameArt 的 CC0 扑克牌精灵图。生成器把它转换为：

- `blackjack_cards.vtex`：52 张牌、1 张牌背、1 个空白 sequence；
- `blackjack_scores.vtex`：0–31 点和 7 个状态文字 sequence；
- `blackjack_outcomes.vtex`：游戏中胜负横幅 sequence；
- 1 个静态面板根；
- 庄家和玩家各 2 个牌组根，每个根由 CP16.xyz 和 CP33.z 控制 4 张牌；
- 1 个独立单牌过渡根，用 CP16.x 选择牌面、CP33.xy 驱动发牌路径；
- 1 个分数/状态根和 1 个独立胜负徽章根；
- 2 个按钮高亮和复用的菜单光标。

每个打开的私有桌使用 8 个私有 `info_particle_system` 实体，最多显示
庄家和玩家各 8 张牌。牌面、分数和状态只更新控制点，不在每次要牌时重建
粒子实体。`HIT` 时正式手牌槽先保持空白，过渡根从桌面右上方飞入对应槽位，
轻微上拱并回弹落位；动画完成后才显露固定牌面和新点数。飞行期间服务端会
暂时锁住下一次操作，避免连续输入让两张过渡牌重叠。独立结算根让胜利徽章
能够上扬弹跳、失败徽章能够短促左右震动，
而不带动点数和牌面。所有根和子 VPCF 都在 `OnPrecacheResource` 中注册。

资源生成：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_blackjack_assets.ps1
```

独立项目的 `tools/build_source2_assets.ps1` 与一键部署脚本会自动调用该生成器。离线效果图输出到
`build/previews/blackjack_demo.png`、`blackjack_result_demo.png` 和
`blackjack_loss_demo.png`。

胜利结算使用折角徽章、星芒和纸屑，并由独立结算根执行两段上扬弹跳；
失败结算使用冷红色徽章、下落入场和短促左右震动。结算提示显示
`PLAY AGAIN?`，不会重复显示胜负文字，也不会带动牌面和点数一起晃动。

## 独立编译与部署

完整开发部署命令：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -ForceAssetRebuild
```

该命令形成独立交付链：

1. 发布 `SwiftParticleBlackjackDemo.dll`，安装到专用服务器的
   `game/csgo/addons/swiftlys2/plugins/SwiftParticleBlackjackDemo/`；
2. 生成并编译 Blackjack 的 VTEX、VPCF 与音频源；
3. 把当前编译结果写入 `build/source2_compiled_manifest.txt`，打包时只读取这份精确清单；
4. 生成客户端 `game/csgo/overrides/swift_particle_blackjack_demo.vpk`，再复制同名 VPK 到服务器；
5. 为客户端和服务器的 `gameinfo.gi` 安装对应 SearchPath；
6. 校验发布 DLL/服务器 DLL以及客户端/服务器 VPK 的 SHA-256。

2026-08-04 的独立项目实测编译了 47 个资源（7 VTEX、31 VPCF、9 VSND），
客户端与服务器 VPK 哈希一致，SMB 条目为 0，DLL 哈希一致。资源变化后必须重启
CS2 客户端和专用服务器；只热重载插件 DLL 不会刷新客户端已经缓存的粒子资源。

## 音效反馈

单机 Demo 使用 Freesound 作者 `milton.` 的 Blackjack 音效包，并把声音
排在现有视觉动画的时间线上：

- 开局：洗牌声，随后四次短发牌声；
- `HIT`：新牌落下时播放发牌声；
- `STAND`：先提示庄家回合，再按庄家实际牌数播放翻牌/补牌声；
- 按钮悬停：仅播放 0.14 秒的短木质反馈；
- 结算：胜、负、Push、玩家天然 21、庄家天然 21 分别提示。

声音资源位于 `resources_src/sounds/dagou/blackjack/`，会和粒子资源一起
预缓存、编译为 VSND 并打入 VPK。素材为 CC BY-NC 3.0，仅适用于非商业
Demo；完整署名和商业使用限制见 `THIRD_PARTY_ASSETS.md`。

## 为什么不采用玩家对战

Blackjack 的标准对局关系是玩家对庄家。若让玩家轮流坐庄，坐庄权、轮换顺序、
超时和中途退出都会影响胜负；若让多名玩家共用一个系统庄家，又会增加等待回合、
房间容量和掉线恢复问题。对可随时打开、关闭的 CS2 娱乐模式，私有桌更公平也更
流畅：每个人获得同样的 S17 规则，不被其他玩家拖延或干扰。

未来若要做排行榜式多人活动，更合适的扩展是“同一局种子、各自独立完成、比较
连胜或限定局数得分”，而不是让玩家互相当庄家。

## 为可选多人活动预留的边界

当前代码已经把 `BlackjackGame`（牌堆、手牌、计分、庄家和结算）与
`BlackjackSession`（玩家、光标、粒子句柄和传输刷新）分开。升级双人模式时
建议保留这条边界：

1. 新增服务器权威 `BlackjackMatch`，用 match ID 关联两名玩家和一个
   `BlackjackGame`。
2. 把动作改成 `Join / Ready / Hit / Stand / Leave`，并在服务端校验
   match、座位、阶段和当前行动方。
3. 每名观看者继续拥有自己的渲染会话；共享 Match 只推送状态变化，不共享
   光标。
4. 增加 `Lobby -> Dealing -> PlayerTurn -> DealerTurn -> Settled` 阶段、
   操作超时、掉线重连和中途退出结算。
5. 若涉及积分或经济系统，持久化只记录服务端结算结果，并采用可审计随机源、
   日志和幂等结算 ID。

多人活动应优先让所有参与者仍然面对系统庄家，只共享活动阶段和排行榜；粒子层
不需要共享光标或客户端输入。

## 已知边界

- 确定性核心测试已覆盖主要结算与 A 软硬转换边界，但尚未穷举一副牌的全部可达手牌组合。
- owner-only transmit 尚缺双客户端并行证据；断线、换图、热重载和插件卸载仍需单独做生命周期压力测试。
- 这是粒子 HUD，不是 Panorama DOM；所有布局和 sequence 都需构建期生成。
- 每位观看者约 8 个持久粒子实体，适合小规模娱乐局，不应默认让全服玩家同时打开。
- 当前实测分辨率和场景已通过，但不同分辨率、HUD 缩放和地图亮度仍需回归。
- 客户端和服务器必须安装同一版编译后的 VTEX/VPCF/VSND 资源。
