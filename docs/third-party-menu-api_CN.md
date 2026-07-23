# 第三方菜单 API：最短接入路径

本项目将粒子限制（固定 6 槽、最多 64 页）隐藏在生成器之后。开发者只需定义菜单树并注册叶子回调；`children` 节点自动成为子菜单，绝不会调用业务回调或关闭菜单。

## 1. 定义菜单树

从 [`examples/submenu_menu_definition.json`](../examples/submenu_menu_definition.json) 复制到 `menu_definition.json`。任意选项都可加入 `children`：有 `children` 的节点是子菜单；没有 `children` 的节点是动作叶子。每个 `id` 在整棵树中必须唯一且稳定。

```json
{
  "id": "loadout",
  "title": "Loadout",
  "children": [
    { "id": "loadout.rifle", "title": "Rifle preset" }
  ]
}
```

运行以下命令。它会生成 `menu_config.json`、分页资源输入和只包含叶子节点的回调模板；不要手改生成的 `menu_config.json`。

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\build_menu.ps1 -NoOpen
pwsh -NoProfile -ExecutionPolicy Bypass -File .\tools\generate_menu_assets.ps1
```

## 2. 注册叶子回调

把 `build/menu-authoring/MenuActions.generated.cs.txt` 中需要的行复制到 `src/MenuActions.cs` 的 `RegisterMenuHandlers()`。回调获得玩家和稳定 ID；`Label`、页码、槽位和输入来源也在 `MenuActionContext` 中。

```csharp
RegisterMenuAction("loadout.rifle", (player, action) =>
{
    EquipRiflePreset(player);
    player.SendChat("Rifle preset equipped.");
});
```

同一个 ID 再次注册会覆盖旧 handler，便于在 `Load()` 时由组合插件替换默认行为。未注册叶子只会向该玩家发送明确提示，不会抛出异常。

## 3. 从业务代码打开或关闭（可选）

无需伪造聊天命令；持有此插件实例的业务代码可在游戏主线程调用：

```csharp
plugin.TryOpenParticleMenu(player);
plugin.TryCloseParticleMenu(player.Slot);
```

打开时会安全替换该玩家已有的菜单会话。两种方法都会以 `bool` 返回结果处理无效玩家、
死亡玩家或没有活动菜单的情况，不需要捕获异常。

## 4. 构建、发布、验证

```powershell
dotnet build .\SwiftParticleMenuDemo.csproj
pwsh -NoProfile -ExecutionPolicy Bypass -File .\build_and_deploy.ps1 -SkipLocalVpk -SkipGameInfo -SkipServerVpk -SkipServerGameInfo
```

进入服务器输入 `!pmenu`。选择 `Loadout` 会留在同一个粒子会话中并打开其子页；底部 Previous 在子菜单首页会回到父页，子菜单有多页时会先回到该子菜单的上一页。叶子项才会执行 `RegisterMenuAction` 的回调并关闭会话。

## 约定与边界

- 只把业务代码放在 `RegisterMenuHandlers()`；菜单结构、文案和视觉样式留在 JSON。
- `title` 是显示文案，`id` 是永不随文案改动的程序契约。生产菜单应总是显式填写 `id`。
- 当前粒子资源最多承载 64 页；生成器会在超限时停止，而不是部署截断菜单。
- 菜单跳转、玩家专属传输、粒子回收、断线、换图和插件卸载仍由框架负责。回调不应保存 `CParticleSystem` 包装对象。

## 同一套思路用于 `!ptext`

`!ptext` 不再只能由命令驱动。持有插件实例的代码可在游戏主线程调用：

```csharp
plugin.TryOpenParticleTextPanel(player);
plugin.TryPushParticleTextRowValue(player.Slot, "rank", "Diamond");
plugin.TrySetParticleTextRowValue(player.Slot, "notice", "Maintenance at 23:00");
plugin.TryCloseParticleTextPanel(player.Slot);
```

`TryPushParticleTextRowValue` 适合外部数据源持续写入，不切换成手工覆盖；`TrySetParticleTextRowValue` 等价于 `ptext_set`，会保持手工值，直到玩家使用 `ptext_auto` 恢复 provider。所有方法对“面板未打开、行不存在、玩家无效”返回 `false`，无需异常控制流。
