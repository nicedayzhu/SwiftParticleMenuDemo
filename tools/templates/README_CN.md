# Source 2 菜单资源模板

[English](README.md)

PowerShell 负责读取配置、绘制 PNG、编排和验证；静态 Source 2 文本语法放在这里，避免把数百行 MKS、VTEX、VPCF hardcode 回生成脚本。

一般的标题、选项、样式和页面修改不需要进入此目录。请修改 `config/authoring/menu_definition.json`、运行 `tools/build_menu.ps1`，并参考[菜单客制化教程](../../docs/menu-customization-guide_CN.md)。只有新增粒子行为或改变底层 renderer 拓扑时才修改模板。

## 文件

- `materials/texture.vtex.tmpl`：每张生成纹理使用的一份 VTEX 定义。
- `materials/sequence_single.mks.tmpl`：标准单帧 sequence。
- `materials/sequence_legacy_item.mks.tmpl`：legacy item particle 所需的重复末帧。
- `particles/sprite.vpcf.tmpl`：item、status、shell、highlight、cursor 共用的最小 sprite-particle 骨架。
- `particles/dynamic_text_demo_sprite.vpcf.tmpl`：独立动态文字面板和数字选择器使用的 overlay sprite 骨架；与普通菜单 sprite 不同，CP16 保留给数字值。
- `particles/*_visibility.vpcf.fragment`：页面、hover 和 highlight 可见性 operator。
- `particles/dynamic_text_demo_digit_visibility.vpcf.fragment`：独立 Demo 根粒子使用的精确“数字位/数字值”alpha 选择器。
- `particles/particle_ui_atlas_sprite.vpcf.tmpl`：sequence-atlas PoC 的共享字形槽 sprite；使用较小 glyph 尺寸并保留 overlay 定位 CP。
- `particles/particle_ui_atlas_sequence.vpcf.fragment`：将指定 CP 分量持续写入粒子属性 9（`PARTICLE_ATTRIBUTE_SEQUENCE_NUMBER`）。
- `particles/child_ref.vpcf.fragment` 和 `children.vpcf.fragment`：动态 root 子粒子列表。

占位符使用 `{{UPPER_SNAKE_CASE}}`。模板缺失、renderer override 未知或生成后仍有占位符时，`generate_menu_assets.ps1` 会立即失败。

## 为什么 VPCF 模板很短

Particle Editor 会导出每个嵌套 schema 的默认值，旧 sprite 源文件因此接近 1,600 行。Source 2 resource compiler 接受省略的可选字段，运行时会从反射 schema 补默认值。因此 `sprite.vpcf.tmpl` 只保留本菜单实际使用的 operator 和值。

普通生成 sprite 一般为 149–172 行；动态 root 因为包含子资源引用会稍长。这不是功能缺失，而是删除了不改变行为的默认值序列化。

不要把完整 Particle Editor 导出粘回模板。若需要新增粒子行为：

1. 找出真正改变行为的最小 operator 或 child fragment。
2. 在 `New-MenuParticleDefinition` 的对应分支中只传入不同的 renderer 值。
3. 运行生成器。
4. 使用 Valve `resourcecompiler` 编译全部生成 VPCF。
5. 使用 `resourceinfo` 核对 operator/feature 列表。

`Expand-MenuSpriteParticle` 提供共享字段，highlight/cursor 只覆盖差异，可见性逻辑则保留在短 fragment 中。增加 item 或页面不需要修改 VPCF 模板。
