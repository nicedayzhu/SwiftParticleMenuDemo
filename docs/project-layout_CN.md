# 仓库目录与配置生命周期

[English](project-layout.md)

项目根目录只保留工程元数据和常用入口。作者配置、生成后的运行时配置、原始图片、实现代码和文档分别放入职责明确的目录。

```text
assets/                 不由生成器产生的原始美术资源
config/
  authoring/            开发者或 Menu Studio 编辑的源配置
  runtime/              生成后或手动维护、随插件发布的运行时配置
  schemas/              作者格式使用的 JSON Schema
docs/                   专题文档与文档图片
examples/               独立作者配置示例
resources_src/          生成的 Source 2 源资源
src/                    SwiftlyS2 插件实现
tests/                  代码级冒烟测试
tools/                  生成器、Menu Studio、模板和构建工具
```

## 配置生命周期

| 文件 | 职责 | 是否直接编辑 |
| --- | --- | --- |
| `config/authoring/menu_studio_project.json` | 完整 Menu Studio 项目 | 是，推荐通过 Menu Studio |
| `config/authoring/menu_definition.json` | 交互菜单树和视觉预设 | 是；Menu Studio 也可能重新生成 |
| `config/authoring/particle_text_ui.json` | 信息面板行和字符包 | 是；Menu Studio 也可能重新生成 |
| `config/schemas/*.schema.json` | 作者配置的编辑器校验 | 只在修改格式时编辑 |
| `config/runtime/menu_config.json` | 自动分页后的菜单运行时配置 | 否，由 `tools/build_menu.ps1` 生成 |
| `config/runtime/particle_text_ui_manifest.json` | 字形和行定义 manifest | 否，随 Particle Text 资源生成 |
| `config/runtime/box_sounds.json` | Box Sound 路径和运行行为 | 是 |
| `config/runtime/dynamic_text_demo.json` | `!pspeed` 示例布局和更新限制 | 是 |
| `config/runtime/particle_atlas_poc.json` | `!patlas` 示例布局 | 是 |

源码仓库把运行时文件整理在 `config/runtime`，但项目发布时仍会把它们平铺到 `SwiftParticleMenuDemo` 插件目录根部。这保留了既有运行时约定：插件继续从 `Core.PluginPath` 直接读取 `menu_config.json`、`box_sounds.json` 等文件。

## 图片与生成资源

`assets/box-sounds` 保存四张 Box Sound 原图。`tools/prepare_box_sound_images.ps1` 会把它们转换成 `resources_src/materials/swift_particle_menu` 下的生成图层。

`resources_src` 中的文件都可重复生成。日常修改菜单或信息面板时，应编辑 `config/authoring` 或使用 Menu Studio，不要直接修改生成的 PNG、MKS、VTEX 或 VPCF。

## 根目录入口

| 入口 | 用途 |
| --- | --- |
| `menu-studio.cmd` | 启动可视化设计环境 |
| `menu-studio-stop.cmd` | 停止本地服务 |
| `build_and_deploy.ps1` | 构建并部署插件与 Source 2 资源 |
| `SwiftParticleMenuDemo.sln` / `.csproj` | IDE 和 .NET 构建入口 |
| `LICENSE` | 项目自行编写内容使用的 MIT 协议 |
| `THIRD_PARTY_LICENSES.md` | 第三方归属、许可条款和例外说明 |

作者工作流见 [Menu Studio](menu-studio_CN.md) 和[菜单客制化教程](menu-customization-guide_CN.md)；正式打包与分发见 [Workshop 正式部署](workshop-deployment_CN.md)。
