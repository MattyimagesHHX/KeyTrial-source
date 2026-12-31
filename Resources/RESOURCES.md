# KeyTrial — 开发资源与素材来源

软件名称为 KeyTrial。品牌 Logo 只用于“关于与致谢”和本清单，不作为启动页、主页标志或 App 图标。

## App 图标

- 图形：由本项目使用几何形状绘制的键盘图形，白色图案与灰蓝色底。
- 生成源：`scripts/make-icon.swift`。
- 输出：`Resources/KeyTrial.png` 与应用内 `KeyTrial.icns`。
- 主页与菜单栏键盘符号：Apple SF Symbols。

## 品牌 Logo

- 素材：用户提供的 TSS 原始透明 PNG。
- 应用内文件：`TSSWatermark.png`。
- 原始素材 SHA-256：`f181d4c25052e7ab4115ef0964398d5df46c4ee3d508f1368fb0bbb46c94d0a8`。
- 保留比例和原始图形，未将其绘制进 App 图标。
- 品牌素材沿用其原始权利和授权；其他开源组件的许可证不自动授予品牌素材的使用权。

## KeyStats

- https://github.com/debugtheworldbot/keyStats
- 源码版本：`9bf60b26f0a13a339dffec024c970c93d4c5d203`。
- 复用：`InputEventDeduplicator` 与 `formatMenuBarCompactNumber`。
- Copyright (c) 2026 pipizhu，MIT 许可，完整文本随应用附带于 `KeyStats-LICENSE.txt`。

## TypingCounter

- https://github.com/Joe4NYC/TypingCounter
- 参考：今日 / 累计显示、今日分时，以及 history.json 文件格式。
- 项目 README 标注 MIT © Joe NG。
- KeyTrial 的文件导入由本项目独立实现，未把该项目源码编译进应用。

## Mechvibes 与音效

- https://github.com/hainguyents13/mechvibes
- 参考：V1 / V2 音效包格式。
- 音频引擎由本项目原生实现，不附带 Mechvibes 应用。
- “轻触”音效由本项目合成。
- 内置 Cherry MX Black / Brown / Blue / Red ABS 四套录音由 Hải Nguyễn 录制，MIT 许可。固定版本 dca17c1ced7764e3d8d940057c3f52984aaf1dc3；授权确认见 https://github.com/hainguyents13/mechvibes/issues/120 。
- 音效准备脚本 scripts/prepare-sounds.py，来源与 SHA-256 见 Sounds/catalog.json；原始许可见 Sounds/LICENSE.txt。构建时转换 WAV，用户无需 FFmpeg 或其他音效软件。
- 用户自行导入的其他录音归各原作者；未额外分发这些音效。
- FFmpeg 为本机可选工具，仅在 OGG 导入 / 加载阶段使用，不附带 FFmpeg 二进制。

## 系统框架与开发工具

Swift、Swift Package Manager、AppKit、SwiftUI、Combine、Charts、Core Graphics、AVFoundation、ServiceManagement 和 SF Symbols。

构建脚本使用 macOS Command Line Tools、SDK、sips、iconutil、codesign 与 ditto。没有第三方云服务、遥测或网络同步依赖。完整开源许可说明见同目录 `THIRD_PARTY_NOTICES.md`。

## 致谢名单

实际复用或参考的项目、作者、使用范围与许可汇总见同目录 `ACKNOWLEDGEMENTS.md`，也可以在软件「关于与致谢」页直接查看。
