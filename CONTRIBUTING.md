# Contributing

欢迎提交问题和改进建议。

## 本地开发

```bash
swift build
swift run
```

生成本地 `.app`：

```bash
scripts/build_app.sh
open ".build/Mac Mouse Optimizer.app"
```

生成发布包：

```bash
scripts/package_release.sh 1.0.0
```

## 提交前检查

```bash
swift build
scripts/package_release.sh 0.0.0-test
```

## 代码风格

- 尽量保持原生 AppKit 和系统 API，不引入不必要的第三方依赖。
- 面向普通用户写界面文案，避免技术术语堆叠。
- 涉及权限的改动要同步更新 `PRIVACY.md` 和安装文档。

