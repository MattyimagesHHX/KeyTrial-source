# KeyTrial 致谢名单

感谢以下项目、作者及贡献者。KeyTrial 对实际使用或参考的成果作出明确署名；原作者继续拥有各自的版权，具体许可见随应用附带的 THIRD_PARTY_NOTICES.md 与 KeyStats-LICENSE.txt。

| 项目 / 作者 | 在 KeyTrial 中的使用 | 来源 / 许可 |
| --- | --- | --- |
| KeyStats · pipizhu（debugtheworldbot） | 复用并适配重复事件过滤与菜单栏短数字格式两个模块 | https://github.com/debugtheworldbot/keyStats · MIT，© 2026 pipizhu |
| TypingCounter · Joe NG（Joe4NYC） | 参考今日 / 累计交互、今日分时与历史文件格式；兼容导入由 KeyTrial 独立实现 | https://github.com/Joe4NYC/TypingCounter · 项目 README 标注 MIT © Joe NG |
| Mechvibes · Hải Nguyễn（hainguyents13）及贡献者 | 随 App 内置由 Hải Nguyễn 录制的 Cherry MX Black / Brown / Blue / Red ABS 四套声音；参考 V1 / V2 音效包格式 | https://github.com/hainguyents13/mechvibes · MIT，© 2026 Hải Nguyễn |
| 各音效包原作者 | 用户明确选择后导入本机使用，作者信息以音效包提供的元数据为准 | 用户自行导入的其他声音归各自作者；仅上述四套 MIT 授权录音随 App 分发 |
| FFmpeg 项目贡献者 | 用户本机已有 FFmpeg 时，在 OGG 导入 / 加载阶段使用其解码能力 | https://ffmpeg.org/ · 独立安装工具，KeyTrial 未附带其二进制 |
| Apple | macOS 系统框架、开发工具与 SF Symbols | 系统框架与素材依照各自授权使用 |

## KeyTrial 自身素材

- App 图标由本项目使用几何形状绘制。“轻触”由本项目合成。
- TSS 品牌 Logo 为用户提供的原始品牌素材，仅在关于页署名展示。

致谢名单用于承认他人成果，不代表这些作者为 KeyTrial 背书。完整资源来源可查看同目录 RESOURCES.md。

## 内置录音授权与处理

原始版本：dca17c1ced7764e3d8d940057c3f52984aaf1dc3。原作者明确确认 MIT 覆盖这些录音及修改片段：https://github.com/hainguyents13/mechvibes/issues/120 。

本项目按原配置切分按下 / 松开录音，转换为 48 kHz 单声道 WAV 并调整电平，运行时转换为立体声 PCM、添加微小边缘淡化。来源与文件校验记录在 Sounds/catalog.json；完整原始 MIT 文本在 Sounds/LICENSE.txt。内置声音无需另装软件、解码工具或联网下载。
