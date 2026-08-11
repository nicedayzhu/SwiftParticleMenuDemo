# Swift Particle Menu Studio

## 它解决什么问题

Menu Studio 是项目的统一可视化设计入口，覆盖两类已经验证的 Particle UI：

- **交互菜单**：鼠标瞄准、hover、高亮、选择、分页和关闭。
- **信息面板**：显示速度、名称、等级、SteamID 或自定义短文字，不需要鼠标。

开发者只编辑界面内容、操作 ID、动态字段类型和少量主题选择。以下内容由工具和现有生成器负责：

- 菜单布局、六项分页和禁用补位；
- 透明静态文字层、动态行、按钮、高亮和 cursor 的 PNG；
- MKS、VTEX、VPCF 及粒子层级；
- 中文、英文、数字和符号的动态字形收集；
- sequence 数量、七槽长度和 Handle ID 校验；
- `config/authoring/menu_definition.json`、`config/authoring/particle_text_ui.json` 和运行时 manifest；
- 交互 action 与动态文字的 C# handle stub。

它不会生成业务逻辑。开发者仍然在插件端决定点击某个 action 后做什么，以及速度、等级、名称等数据从哪里读取。

![Menu Studio 交互菜单工作区，中央显示真实生成图层预览](images/menu-studio-web-preview.png)

工作区把当前任务集中在一个页面：顶部负责项目导入、导出、保存和生成；左侧编辑整体设计；中央使用真实生成图层进行 Live Preview；右侧管理菜单树和当前选中项；底部显示预览同步状态以及 Source 2 生成、编译和部署的边界。

## 启动

在项目根目录双击：

```text
menu-studio.cmd
```

或执行：

```powershell
.\menu-studio.cmd
```

设计器只监听本机 `127.0.0.1:41737`。仓库内的 `dist` 可直接运行；如果 Vue 源码比
生产包更新，启动器会先自动执行一次前端构建并重启本地服务。首次参与 Studio 前端开发时执行：

```powershell
cd tools\menu_designer
corepack pnpm install
corepack pnpm dev
```

前端采用 Vue 3、TypeScript、Pinia、Vite 与 Element Plus；正式资源生成仍使用原有
Node API 和 PowerShell 链路，不会在浏览器中复制分页或导出规则。

**环境要求**：[Node.js](https://nodejs.org) ≥ 20.19 以及 [PowerShell 7+](https://github.com/PowerShell/PowerShell)
（`pwsh`）。普通 Windows PowerShell 5.1 (`powershell.exe`) 无法运行资源生成器。
执行 `pwsh --version` 确认已安装。

## 交互菜单工作流

1. 选择“交互菜单”。
2. 修改菜单标题、顶部标签、底部品牌和操作提示。
3. 增加、删除或排序 action；点击“添加子菜单项”可在任意 action 下继续添加子层。
4. 为每个 action 填写显示标题、副标题和稳定的 Handle ID。含子项的 action 自动成为
   导航节点，不生成也不执行 C# 业务回调；只有叶子 action 才生成回调 stub。
5. 在中央 Live Preview 中测试 hover、点击、分页和子菜单返回。进入子菜单后，Previous
   会回到父项所在页面；这里直接组合生成器产出的
   `menu_shell`、item、highlight、分页、导航和 cursor PNG 图层，不使用 CSS 仿真菜单。
6. 点击“生成工程”。
7. 打开生成的 `MenuActions.generated.cs.txt`，把需要的 case 放入 `src/MenuActions.cs`。

每页固定六项，但开发者不需要处理分页、子菜单目标页或返回路径。工具按树形菜单自动
计算页面并生成透明补位；预览和最终 `config/runtime/menu_config.json` 使用相同的深度优先页序。
设计器会在生成前按同一规则校验展开后的总页数，超过粒子布局的 64 页上限时直接阻止生成。

## 信息面板工作流

1. 选择“信息面板”。
2. 填写固定标题、说明和底部文案；它们与固定标签一起烘焙为透明静态文字层，不占动态图集，也不会生成背景面板。
3. “动态文字字符包”默认选择“完整中英文常用字符包”。它包含 3500 常用汉字、
   大小写英文、数字、中英文标点和常用符号。
4. 在右侧自由新增、删除和排序信息行；默认的速度、名称、等级和 SteamID 只是示例。
5. 每行分别配置固定标签、标签字号/对齐、稳定字段 ID、插件数据来源、预览内容、
   数据类型、最大字符数、内容对齐和刷新周期。
6. 只有生僻字或特殊符号不在完整包中时，才填写“字符包外的补充字符（可选）”。
7. 观察预计字形数、行数和自动文字段数量。完整包通常为约 `3630/4096`；每个内部
   段支持 7 字，一行可按最大
   字符数自动拆成 1–3 段。
8. 点击“生成工程”，然后实现 `ParticleTextBinding.generated.cs.txt` 中
   `Source=custom` 行的 TODO 数据读取。

“预览内容”用于 Live Preview；固定值会直接使用它，自定义插件没有返回内容时也
会用它作为默认值。“字符包外的补充字符”只处理完整包没有覆盖的例外，未收录字符
显示为 `?`。

面板高度随开发者行数自动变化。预览内容中的 Unicode 字符会自动收集；数字类型也
会自动加入数字、负号或小数点。未知字符仍按 Particle Text Runtime 的 fallback
规则显示为 `?`。

## 保存和生成

“保存设计”只更新统一项目文件：

```text
config/authoring/menu_studio_project.json
```

“生成工程”会：

1. 校验项目模型；
2. 输出 `config/authoring/menu_definition.json`；
3. 输出 `config/authoring/particle_text_ui.json`；
4. 调用现有 `tools/build_menu.ps1 -NoOpen`；
5. 生成 PNG/MKS/VTEX/VPCF 源、manifest 和离线菜单预览；
6. 生成两个 C# stub：
   - `build/menu-authoring/MenuActions.generated.cs.txt`
   - `build/menu-authoring/ParticleTextBinding.generated.cs.txt`

设计器底部会显示完整构建输出和三个可直接打开的结果链接。
生成期间会显示阶段、实时计时和全屏工作锁；编辑、保存、导入导出均会暂时禁用，避免
生成中的项目模型与落盘资源不一致。

PNG、MKS、VTEX 和 VPCF 都是 Source 2 **源资源**。它们会随“生成工程”一起更新；
游戏实际加载的 `*_c` 编译资源仍由 `tools/build_source2_assets.ps1` 调用
ResourceCompiler 生成并部署。Studio 底部会明确显示这两个阶段。

交互菜单或信息面板内容变化后，Live Preview 会短暂防抖并自动调用同一套
`build_menu.ps1 -NoOpen` 生成链路。在新图层完成前，画布明确显示“正在刷新”，
不会用 HTML/CSS 文案冒充最终资源。完成后通过 cache-busting 重新加载真实 PNG，
因此交互预览使用真实 PNG 图层，信息面板直接显示生成器输出的整张最终预览。

### Studio Live Preview 与独立离线预览

Menu Studio 中央的 Live Preview 是日常设计的主要入口：项目变化后自动刷新，并把编辑、校验和生成放在同一页面。独立的 `tools/preview_menu.ps1` 流程仍然保留，适用于需要单文件本地 HTML 预览、自定义游戏背景截图，或希望关闭 Studio 服务后继续查看预览的情况。它输出 `build/menu-preview/index.html`；完整用法见 [独立离线菜单预览](menu-preview_CN.md)。

独立页面的实现位于 `tools/menu_preview`。这不是未使用的遗留目录：Menu Studio 仍会加载其中共享的 `preview_model.js`，Studio 测试也会执行对应的命中测试。共享同一模型可以避免两个浏览器界面在 item、底部按钮、分页和 cursor 命中规则上产生偏差。

## 主题和样式

当前提供四个安全预设：

- Carbon Gold
- Midnight Blue
- Signal Red
- Emerald

预设直接控制透明静态文字层的主色和固定标签色；动态文字保持中性白色，
因此仅切换主题不会重绘完整字库。Live Preview 加载生成结果。
开发者无需编辑颜色值、PNG 或粒子模板。

## 当前边界

- v1 直接管理当前项目的一套 `!pmenu` 和一套 `!ptext` 资源命名空间。
- 同时部署多套完全独立的交互菜单仍需要生成多个资源命名空间、命令路由和会话字典；这适合作为下一阶段的“多界面项目”功能。
- 信息面板最多 8 个开发者行；每行最多 21 个 Unicode 字形并自动拆成 1–3 个
  七槽文字段。它不提供段落、自动换行或任意运行时字体。
- 每个字形 bank 固定 64 个 sequence。当前 3630 字形的完整字符包会自动拆为
  57 个 bank（全局预算最多 4096 字形），插件调用方不需要处理 bank；运行时只为实际
  使用的“动态文字段 + bank”创建 root。标题、标签和页脚使用一个透明静态文字层，避免固定中文跨 bank 产生大量子粒子；没有不透明背景或每段 backdrop。
- 字形、字体或固定面板变化后仍需编译并部署 Source 2 `*_c` 资源。
- 交互菜单中央 Live Preview 和独立预览都使用真实生成 PNG layer；二者不是游戏
  ResourceCompiler 的像素级渲染器，但资源内容、层级位置和鼠标命中模型一致。

## 工具实现

Studio 前端采用可维护的 Vue 3 模块结构：

- `tools/menu_designer/index.html`
- `tools/menu_designer/src/components/`
- `tools/menu_designer/src/stores/`
- `tools/menu_designer/src/api/`
- `tools/menu_designer/src/styles/`
- `tools/menu_designer/server.mjs`
- `tools/menu_designer/designer-core.mjs`

Pinia 只管理项目、预览与构建状态；规范化、校验和两种正式定义仍统一复用
`designer-core.mjs`。Element Plus 负责表单、树、反馈、步骤和抽屉等高密度 Studio
控件，Vite 构建产物由原有 Node 本地服务托管。

本地服务只允许写入项目固定的 authoring 输出文件，构建命令也固定为现有 `build_menu.ps1`，不会执行浏览器传入的任意命令或路径。
