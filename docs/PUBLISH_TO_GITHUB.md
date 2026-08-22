# 发布到 GitHub

这份教程写给项目维护者。目标是让普通用户可以从 GitHub Releases 下载 `.dmg`，不用安装 Xcode，也不用敲命令。

## 方法一：GitHub Desktop

适合不熟悉命令行的人。

1. 安装 GitHub Desktop。
2. 打开 GitHub Desktop，选择 `File -> Add Local Repository`。
3. 选择这个项目文件夹。
4. 点击 `Publish repository`。
5. 在网页端打开仓库，进入 `Actions`。
6. 选择 `Publish Release`。
7. 点击 `Run workflow`。
8. 输入版本号，例如 `1.0.0`。
9. 等待工作流完成。
10. 进入仓库的 `Releases` 页面，确认已经生成 `.dmg` 和 `.zip`。

之后普通用户只需要打开 Releases 页面下载 `.dmg`。

## 方法二：命令行

```bash
git add .
git commit -m "Prepare public GitHub release"
git branch -M main
git remote add origin https://github.com/你的用户名/你的仓库名.git
git push -u origin main
```

发布新版本：

```bash
git tag v1.0.0
git push origin v1.0.0
```

推送 `v*` 标签后，GitHub Actions 会自动创建 Release。

## 本地生成发布包

如果你只想在本机生成 `.dmg` 和 `.zip`：

```bash
scripts/package_release.sh 1.0.0
```

生成的文件在 `dist/` 目录。

## 关于 Apple 安全提示

当前项目使用 ad-hoc 签名，适合开源分发和测试，但没有 Apple Developer ID 公证。因此用户第一次打开时可能需要右键选择「打开」。

如果本机已有可用的代码签名身份，可在打包时通过 `CODE_SIGN_IDENTITY="身份名或 SHA-1"` 显式指定。构建脚本不会创建证书、修改钥匙串或自动信任证书。

如果希望用户双击后完全没有安全提示，需要 Apple Developer Program 账号，并接入 Developer ID 签名和 notarization。
