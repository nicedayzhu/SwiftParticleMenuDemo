# 快速开始：十分钟做出并测试一套 CS2 粒子菜单

本页是新开发者的唯一入口。完成后你会拥有一套带子菜单的 `!pmenu`、一个可推送
短文字的 `!ptext`，以及可部署到本地或正式服务器的资源。

不需要手改 PNG、MKS、VTEX、VPCF 或 `config/runtime/menu_config.json`。它们全是生成产物。

## 先选一种制作方式

| 你的目标 | 推荐入口 | 后续只需改的内容 |
| --- | --- | --- |
| 可视化设计菜单和信息面板 | `menu-studio.cmd` | Studio 中的内容、再填写生成的 C# stub |
| 在 Git / 编辑器中维护菜单 | `config/authoring/menu_definition.json` | 菜单树和 `src/MenuActions.cs` |
| 只想在已有插件逻辑中调用 | [菜单客制化教程：代码集成 API](menu-customization-guide_CN.md#代码集成-api) | 注册 handler，调用公开 API |

三种方式共用同一生成器和运行时。不要交替手改生成文件；下一次生成会覆盖它们。

## 路径 A：最省事的 Studio 工作流

1. 在项目根目录运行：

   ```powershell
   .\menu-studio.cmd
   ```

   Studio 会在后台监听 `127.0.0.1:41737`，关闭浏览器标签不会停止它。需要重启或结束时，在项目根目录运行 `./menu-studio-stop.cmd`；它会先核验进程属于本项目再关闭。

2. 在“交互菜单”中编辑标题和 action。点击任意 action 的“添加子菜单项”创建树；
   含子项的节点只负责导航，只有叶子节点才会执行 C# 回调。
3. 在“信息面板”中按需增删行。`Source=custom` 的行由你的插件提供值；常规姓名、
   速度、SteamID 和固定值无需自己写 provider。
4. 编辑时的 Live Preview 只写入 `build/menu-studio/preview` 临时目录；不会修改正式 JSON 或 `resources_src`。需要保留设计时点击“保存设计”，它只写入 `config/authoring/menu_studio_project.json`。
5. 确认后点击“生成工程”，才会更新正式 JSON、资源源文件和下面两个生成 stub。Studio 会自动按差异生成：只改菜单时复用动态字库；只改信息面板时不重建菜单；没有资源变化时跳过渲染。

   ```text
   build/menu-authoring/MenuActions.generated.cs.txt
   build/menu-authoring/ParticleTextBinding.generated.cs.txt
   ```

6. 继续执行“验证与部署”。Studio 的树形预览、最终生成的 JSON、资源页序和游戏运行时
   使用同一套菜单模型。

完整的 Studio 字段说明见 [Menu Studio](menu-studio_CN.md)。

## 路径 B：JSON + C# 工作流

在 `config/authoring/menu_definition.json` 中定义标题、叶子动作和子菜单。为生产菜单显式填写稳定 `id`：

```json
{
  "title": "My Server",
  "options": [
    {
      "id": "loadout",
      "title": "Loadout",
      "children": [
        { "id": "loadout.rifle", "title": "Rifle preset" }
      ]
    },
    { "id": "profile.open", "title": "Profile" }
  ]
}
```

然后生成并实现叶子回调：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1 -NoOpen
```

```csharp
RegisterMenuAction("loadout.rifle", (player, action) =>
{
    EquipRiflePreset(player);
    player.SendChat("Rifle preset equipped.");
});
```

`children` 节点自动跳转；第一页的 Previous 自动回到父菜单。每页 6 项、透明补位、
分页、返回链和最多 64 页限制由工具处理。更多字段与样式见
[菜单客制化教程](menu-customization-guide_CN.md)。

## 动态信息：`!ptext`

将信息行设计在 Studio 或 `config/authoring/particle_text_ui.json` 中。推荐完整常用字符包；运行时文本
包含生僻字或特殊符号时，才把它们加入行的 `ExtraGlyphs`。已有字库顺序是稳定契约，
新字只会追加，未知字显示为 `?`。

插件业务代码可直接调用：

```csharp
plugin.TryOpenParticleTextPanel(player);
plugin.TryPushParticleTextRowValue(player.Slot, "notice", "Round starts soon");
plugin.TrySetParticleTextRowValue(player.Slot, "notice", "Maintenance");
plugin.TryCloseParticleTextPanel(player.Slot);
```

`TryPush...` 适合外部数据源持续推送；`TrySet...` 等价于 `ptext_set`，会保持手工覆盖，
直到 `ptext_auto` 恢复 provider。`notice` 是默认 `custom_4` 行的兼容别名；若你自行
改行 ID，请使用自己的稳定 ID。

详细的行、字符包和刷新策略见 [Particle Text Runtime](particle-text-runtime_CN.md)。

## 验证与部署

提交前先运行不部署的一键验证：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\verify_menu.ps1
```

它验证当前菜单、深层子菜单返回链、生成资源和 C# 插件构建。默认不会重绘 3,000+
Particle Text 字形；只有修改 `config/authoring/particle_text_ui.json` 后才使用：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\verify_menu.ps1 -IncludeParticleTextAssetGeneration
```

### 本地 / 专服 Override 测试

这是最快的进服测试路径，会构建 DLL、编译 Source 2 资源、打包 VPK，并改写指定客户端
与服务器的 `gameinfo.gi` 挂载本项目 VPK：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

部署后重启服务器或重载插件，并测试：

```text
!pmenu → 子菜单 → Previous → 叶子动作
!ptext
!ptext_set notice 维护测试
```

### 正式 Workshop 分发

正式服不要使用本项目的 override VPK。使用 Workshop Manager 发布编译后的 addon，并由
SwiftlyS2 AddonsManager 分发；构建插件时跳过 override 步骤：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 `
  -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
```

完整的 Workshop、AddonsManager 和更新流程见 [Workshop 正式部署](workshop-deployment_CN.md)。

## 只在需要时阅读的技术文档

- [菜单客制化教程](menu-customization-guide_CN.md#代码集成-api)：代码注册、菜单打开/关闭和 `!ptext` API。
- [菜单资源生成器](menu-resource-generator_CN.md)：PNG/MKS/VTEX/VPCF 生成与 CP 拓扑。
- [Particle Text Runtime](particle-text-runtime_CN.md#维护契约)：稳定字形序列、bank 与实体生命周期。
- [独立离线菜单预览](menu-preview_CN.md)：无需启动 CS2 或持续运行 Studio 服务，独立检查生成后的真实图层。

除非你要新增粒子行为或修改资源模板，否则不必阅读 `tools/templates` 或手工编辑
`resources_src`。
