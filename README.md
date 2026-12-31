# KeyTrial

一个 macOS 键盘小工具，记录敲击次数，也能在打字时播放按键音。

## 可以做什么

- 查看今天与累计次数，以及分时、近 7 天、30 天、近一年、去年和全部历史。
- 内置黑轴、茶轴、青轴、红轴四套声音，可试听、调节音量，也支持导入音效包。
- 关闭窗口后继续在后台运行；退出应用后停止。
- 数据仅保存在本机，记录次数和时间分布，不记录输入文字，也不上传数据。可导出 CSV。

## 系统与权限

需要 macOS 14 或以上。要在其他 App 中计数和播放声音，需要在系统设置中授予输入监控权限。密码框等安全输入期间，系统可能暂时阻止监听。

当前源码基于 1.5.0（build 8）。此前提供的安装包使用临时签名，尚未完成 Apple 公证；Intel 版本曾交叉编译，仍需 Intel 真机验证。

## 构建与测试

需要 macOS、Swift 6 和 Xcode 或 Command Line Tools。克隆仓库后，在项目根目录运行：

```sh
./scripts/test.sh
./scripts/package.sh
```

构建后的 App 位于 `dist/KeyTrial.app`。构建脚本支持用 `KEYTRAIL_SDK` 指定 macOS SDK；`scripts/make-dmg.py` 提供通用 DMG 打包流程。输入监控和扬声器输出需要在真实 Mac 上进行人工验证。

## 反馈与贡献

欢迎通过 GitHub Issues 提出问题、建议和改进想法。反馈时请注明 macOS 版本、Mac 芯片、操作步骤和实际结果。提交截图或日志前，请先移除个人信息。

## 源码使用条件

本项目公开源代码供学习和非商业使用。KeyTrial 原创代码的使用条件见 [LICENSE](LICENSE)；商用需要事先取得版权所有者许可。这是源码公开项目，不是符合开源定义的许可证。

项目使用的第三方代码和声音遵循各自许可；来源与完整署名见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 和 [致谢](Resources/ACKNOWLEDGEMENTS.md)。TSS 品牌素材保留原有权利。

## 支持项目

如果你觉得 KeyTrial 有帮助，欢迎分享使用体验、提出建议，或协助改进。

- 微信：`mattyimages`
- 邮箱：[mattyimagesmic@gmail.com](mailto:mattyimagesmic@gmail.com)

如希望支持项目或咨询商业授权，也可以通过以上方式联系。
