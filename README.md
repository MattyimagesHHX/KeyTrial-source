# KeyTrial

一款 macOS 键盘小工具：记录每天的敲击次数，让打字时听见喜欢的按键音。

KeyTrial is a macOS utility for tracking keystroke counts and playing keyboard sounds. Its source is available for noncommercial use; see [LICENSE](LICENSE).

**[下载 macOS 安装包 · Download for macOS](https://github.com/MattyimagesHHX/KeyTrial-source/releases/tag/v1.5.0)**

[AI-readable project overview / AI 阅读说明](llms.txt)

**想先看功能？** [键盘统计](#键盘统计) · [按键音](#按键音) · [使用与权限](#使用与权限)  
**有想法或遇到问题？** [提出建议](https://github.com/MattyimagesHHX/KeyTrial-source/issues/new?template=feature_request.md) · [反馈问题](https://github.com/MattyimagesHHX/KeyTrial-source/issues/new?template=bug_report.md) · [查看已有反馈](https://github.com/MattyimagesHHX/KeyTrial-source/issues)

## 键盘统计

- 查看今天与累计敲击次数；回看今日分时、近 7 天、近 30 天、近一年、去年和全部历史。
- 关闭窗口后继续在后台运行，退出应用后停止；可从 Dock 或菜单栏返回。
- 统计只保存在本机，记录次数和时间分布，不记录输入文字，也不上传数据；支持 CSV 导出。

## 按键音

内置黑轴、茶轴、青轴和红轴四套声音，可试听、切换并调节音量，也支持导入音效包。授予输入监控权限后，在其他 App 中敲击也能播放声音。

<img src="docs/images/sound-settings.jpg" width="360" alt="KeyTrial 按键音设置界面：选择四套音色，调整音量并试听">

*按键音设置界面实机截图；音色与音量可自行调整。*

## 使用与权限

需要 **macOS 14 或以上**。在其他 App 中计数和播放声音，需要在系统设置中授予 KeyTrial「输入监控」权限。密码框等系统安全输入期间，系统可能暂时阻止监听。

当前源码基于 **1.5.0（build 8）**。此前提供的安装包使用临时签名，尚未完成 Apple 公证；Intel 版本曾交叉编译，仍需 Intel 真机验证。[下载 KeyTrial 1.5.0 安装包](https://github.com/MattyimagesHHX/KeyTrial-source/releases/tag/v1.5.0)：打开 DMG，将 KeyTrial 拖入 Applications（应用程序）后启动。

## 构建与测试

需要 macOS、Swift 6 和 Xcode 或 Command Line Tools。克隆仓库后，在项目根目录运行：

```sh
./scripts/test.sh
./scripts/package.sh
```

构建后的 App 位于 `dist/KeyTrial.app`。脚本支持用 `KEYTRAIL_SDK` 指定 macOS SDK；`scripts/make-dmg.py` 提供通用 DMG 打包流程。输入监控和扬声器输出需要在真实 Mac 上进行人工验证。

## 反馈与贡献

很欢迎你告诉我：界面哪里不直观、你希望有什么音效，或在自己的 Mac 上遇到了什么问题。可以用中文或英文提交：

- [提出功能建议](https://github.com/MattyimagesHHX/KeyTrial-source/issues/new?template=feature_request.md)
- [报告问题](https://github.com/MattyimagesHHX/KeyTrial-source/issues/new?template=bug_report.md)
- 也欢迎通过 Pull Request 提交改进；较大的变更建议先开 Issue 讨论。

提交截图或日志前，请先移除个人信息和输入内容。

## 欢迎打赏

如果你喜欢 KeyTrial，欢迎自愿打赏，支持项目继续完善；提出建议、分享使用体验同样很有帮助。

<img src="https://raw.githubusercontent.com/MattyimagesHHX/contact-and-support/main/images/wechat-support.png" width="240" alt="微信自愿打赏收款码">

[联系与支持页面：微信好友二维码及其他联系方式](https://github.com/MattyimagesHHX/contact-and-support)

你也可以通过以下方式联系我：

- 微信：`mattyimages`
- 邮箱：[mattyimagesmic@gmail.com](mailto:mattyimagesmic@gmail.com)

## 源码使用条件与致谢

本项目公开源代码供学习和**非商业使用**。KeyTrial 原创代码的使用条件见 [LICENSE](LICENSE)；商用需要事先取得版权所有者许可。这是源码公开项目，不是符合开源定义的许可证。商业授权可通过上面的联系方式咨询。

项目使用的第三方代码和声音遵循各自许可；来源与完整署名见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 和 [致谢](Resources/ACKNOWLEDGEMENTS.md)。TSS 品牌素材保留原有权利。
