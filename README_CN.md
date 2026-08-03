# Swift 粒子 21 点 Demo

这是从 `SwiftParticleMenuDemo` 拆出的独立 SwiftlyS2 插件：服务端权威 21 点逻辑、牌面/点数/结算粒子、音效、资源生成脚本和确定性核心测试全部在本项目内维护。

## 使用

- `!bj`、`!blackjack`、`bj`、`blackjack`：打开或关闭牌桌。
- 视角指向 **HIT** 或 **STAND**，按 `E` 或 Mouse1。
- `R` 或 `Esc` 关闭。

## 构建与验证

```powershell
dotnet build .\SwiftParticleBlackjackDemo.csproj
pwsh -NoProfile -File .\tools\verify_blackjack.ps1
pwsh -NoProfile -File .\tools\generate_blackjack_assets.ps1
pwsh -NoProfile -File .\tools\build_source2_assets.ps1
```

`resources_src/` 是生成结果；需要修改资源结构时请改 `tools/generate_blackjack_assets.ps1` 与 `tools/templates/` 后重新生成。默认 addon/VPK 名为 `swift_particle_blackjack_demo`。

实现细节见 [21 点说明](docs/blackjack-demo_CN.md)，素材许可见 [THIRD_PARTY_ASSETS.md](THIRD_PARTY_ASSETS.md)。
