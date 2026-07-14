# Workshop 正式部署

[English](workshop-deployment.md)

本文把推荐的正式分发方式与仓库中的本地 override VPK 测试方式明确分开。

## 选择正确流程

| 目标 | 资源分发方式 | 是否为本菜单修改 `gameinfo.gi` |
| --- | --- | --- |
| 正式服/社区服 | 使用 CS2 Workshop Tools 发布，并通过 [SwiftlyS2 AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager) 挂载 | 否 |
| 本地或直连 override 测试 | 构建 `swift_particle_menu_demo.vpk`，从 `csgo/overrides` 挂载 | 是，仅限测试环境 |
| 只在浏览器检查外观 | 运行 `tools/build_menu.ps1` 或 `tools/preview_menu.ps1` | 否 |

不要为了正式服部署而增加 override SearchPath。Workshop 分发能让客户端和专用服务器使用同一个 Workshop item，也不需要在两端长期维护本菜单的自定义资源行。

## 正式流程：Workshop + AddonsManager

### 1. 生成并编译资源

生成菜单并编译 Source 2 addon：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1 -NoOpen
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_source2_assets.ps1
```

构建脚本把源文件同步到：

```text
<CS2>\content\csgo_addons\swift_particle_menu_demo
```

编译文件输出到：

```text
<CS2>\game\csgo_addons\swift_particle_menu_demo
```

SwiftlyS2 插件和 Workshop 资源是两部分。发布插件后，把生成的 `SwiftParticleMenuDemo` 目录安装到服务器的 `game/csgo/addons/swiftlys2/plugins/`：

```powershell
dotnet publish -c Release /p:SkipZip=true
```

### 2. 上传资源 Addon

1. 从 Steam 启动 Counter-Strike 2 Workshop Tools。
2. 打开 `swift_particle_menu_demo` addon。
3. 从 Asset Browser 工具栏打开 **Workshop Manager**。
4. 首次发布时新建 addon；发布更新时编辑已有 addon。
5. 填写标题、说明、预览图、可见性和更新日志后发布。
6. 记录数字格式的 Workshop item ID。后续版本应更新同一个 item，以保持 ID 不变。

Valve Workshop Manager 用于创建、更新和管理 Source 2 Custom Game Workshop item。Workshop 包中放的是生成的粒子/材质资源，它不会替代服务器端 C# 插件。

### 3. 安装并配置 AddonsManager

把 [SwiftlyS2-Plugins/AddonsManager](https://github.com/SwiftlyS2-Plugins/AddonsManager) 安装到服务器 SwiftlyS2 plugins 目录。启动一次服务器生成配置后，编辑：

```text
game/csgo/addons/swiftlys2/configs/plugins/AddonsManager/config.jsonc
```

把 Workshop ID 作为字符串放入 `Main.Addons`：

```jsonc
{
  "Main": {
    "Addons": [
      "YOUR_WORKSHOP_ITEM_ID"
    ]
  }
}
```

按服务器发布流程重启或重载。AddonsManager 会在服务器端下载并挂载 Workshop addon，并把 addon 加入客户端连接下载流程。

常用 AddonsManager 服务器控制台命令：

```text
sw_downloadaddon <workshop_id>
sw_searchpath
```

`sw_downloadaddon` 强制下载 Workshop addon；`sw_searchpath` 输出当前 VPK SearchPath，适合排查菜单资源不可见问题。

### 4. 更新菜单

只有资源变化时：

1. 重新生成并编译 addon。
2. 在 Workshop Manager 中编辑并发布已有 Workshop item。
3. `Main.Addons` 保持相同 Workshop ID。
4. 根据服务器环境重启/重载或切图，让新版 addon 重新下载并挂载。

如果 `src/MenuActions.cs` 或其他 C# 代码也变化，还要同时部署新版 SwiftlyS2 插件。Workshop 只分发 Source 2 资源，不会分发插件 DLL，也不会替代插件运行时读取的 `menu_config.json`。

## `gameinfo.gi`：本地脚本具体修改什么

`tools/install_gameinfo_override.ps1` 修改：

```text
<CS2>\game\csgo\gameinfo.gi
```

用于专用服务器时还会修改：

```text
<SERVER>\game\csgo\gameinfo.gi
```

脚本会在现有 `Game csgo` 行之前插入：

```text
Game    csgo/overrides/swift_particle_menu_demo.vpk
```

同时创建带时间戳的 `gameinfo.gi.bak.*` 备份。这一行只用于仓库的本地/直连 override VPK 流程。使用 Workshop + AddonsManager 时：

- 不要执行 `tools/install_gameinfo_override.ps1`。
- 不要在客户端或服务器 `gameinfo.gi` 中添加 `csgo/overrides/swift_particle_menu_demo.vpk`。
- 不要手工把 override VPK 复制到正式客户端/服务器。
- 如果此前本地测试遗留了该行，应在验证 Workshop 分发前删除，避免旧本地 VPK 覆盖 Workshop 版本。

它与 SwiftlyS2 loader 使用的下面这条 SearchPath 不同：

```text
Game    csgo/addons/swiftlys2
```

服务器仍需按照 SwiftlyS2 正常安装流程保留 loader 行。把本菜单资源切换到 Workshop 时，不要删除 SwiftlyS2 自身的 SearchPath。

## 安全使用 `build_and_deploy.ps1`

不带参数运行 `build_and_deploy.ps1` 属于本地 override 流程：它会制作/复制 override VPK，并调用客户端和服务器的 `gameinfo.gi` 安装脚本。

面向 Workshop 开发时，应跳过所有 override VPK 和本菜单专用 `gameinfo.gi` 步骤：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 `
  -SkipLocalVpk `
  -SkipGameInfo `
  -SkipServerVpk `
  -SkipServerGameInfo
```

该命令仍会发布插件、把插件复制到配置的服务器根目录，并编译供 Workshop 上传的 addon。如果正式服务器不在本机，请使用 `dotnet publish`，再通过服务器原有发布流程传输 plugin publish 目录。

## 仅本地 Override 测试

只有明确需要在上传 Workshop 前进游戏测试时，才运行默认部署：

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1
```

该流程会在配置的客户端和服务器安装 `game/csgo/overrides/swift_particle_menu_demo.vpk`，并把 override SearchPath 加入两端 `gameinfo.gi`。修改后需要重启两端进程。恢复 Workshop 验证时，应删除本菜单专用 override 行和 VPK。

## 正式部署检查清单

- 当前资源通过编辑已有 Workshop item 发布。
- `Main.Addons` 中以字符串形式保存了正确的 Workshop ID。
- addon 挂载后，`sw_searchpath` 能看到对应 Workshop 资源。
- 服务器已安装匹配版本的 `SwiftParticleMenuDemo` 插件和 `menu_config.json`。
- 正式环境 `gameinfo.gi` 中没有本菜单的 `Game csgo/overrides/swift_particle_menu_demo.vpk` 行。
- 服务器仍保留 SwiftlyS2 所需的 `Game csgo/addons/swiftlys2` loader 行。
- 全新客户端能加入、下载 addon，并通过 `!pmenu` 看到与服务器一致的资源。
