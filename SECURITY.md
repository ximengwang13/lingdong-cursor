# 安全说明

## 权限与本机数据

灵动光标需要 macOS「辅助功能」和「输入监控」权限，用于监听和调整鼠标移动、拖动、点击与滚轮事件。当前实现没有订阅键盘事件，不会保存或上传输入事件，也没有网络客户端代码。

应用会修改当前用户的以下 macOS 全局偏好，并重启 `cfprefsd` 以使设置生效：

- `com.apple.mouse.scaling`
- `com.apple.scrollwheel.scaling`
- `com.apple.swipescrolldirection`

可在应用中点击「恢复默认」撤销这些修改。自定义光标和尾焰图片会以 PNG 数据保存在本机 `~/Library/Application Support/MacMouseOptimizer/settings.json` 中，文件不加密，请不要选择含敏感信息的图片。

## 已知风险与限制

- 光标替换使用了 macOS 未公开的 CoreGraphics/AppKit 符号，并在运行期间临时注册常用系统光标。它们仅从固定的系统框架路径加载，但可能在系统升级后失效或导致稳定性问题，也不适合 Mac App Store 上架。应用会在关闭皮肤和正常退出时恢复光标；异常终止后可能需要重启应用或重新登录 macOS 才能完全恢复。
- GitHub Actions 默认生成 ad-hoc 签名且未经 Apple 公证的安装包。首次打开可能出现 macOS 安全提示；建议核对 Release 中的 `SHA256SUMS.txt`，或从源码自行构建。
- 「辅助功能」和「输入监控」是高权限授权。只应向信任的构建授权；如果不再使用，可在「系统设置 > 隐私与安全性」中撤销。

## 构建安全

`scripts/build_app.sh` 默认使用 ad-hoc 签名，不会创建证书、修改钥匙串或信任新的根证书。维护者可通过 `CODE_SIGN_IDENTITY` 显式指定已存在的签名身份。

发现漏洞时，请通过 GitHub 提交不含敏感细节的 Issue；如需附加秘密信息，请先联系维护者确认私密报告方式。
