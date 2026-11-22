# 参与贡献

感谢关注掌中账！这是一个个人发起的开源项目，欢迎以下几类贡献：

## 环境

- Flutter 3.50 stable（Dart ^3.14）
- 克隆后 `flutter pub get` 即可

```bash
flutter analyze   # 提交前必须无告警
flutter test      # 提交前必须全绿
npm --prefix cloud test   # 改动 cloud/ 时跑
```

## 贡献类型

### 翻译 / 多语言

最受欢迎的贡献。完整流程见 [docs/i18n-guide.md](docs/i18n-guide.md)——新增一门语言约 1-2 小时，改进现有翻译则更快。改动必须通过 `flutter test test/l10n_test.dart`。

### Bug 修复

- 先开 Issue 描述复现步骤、平台与版本，附截图/日志更佳
- 修复请附带能证明问题被解决的测试（`test/` 下已有 80+ 用例可参考）

### 功能

- 大功能请先开 Issue 讨论，避免做完后与项目方向不符
- 保持现有代码风格：状态集中在 `lib/core/app_store.dart`、文案一律走 `L10n.t()`、不新增重量级依赖

### 自托管云端（cloud/）

- Node 零框架风格，改动请同步更新 `cloud/test/api.test.js` 与 `cloud/README.md`

## 提交规范

- PR 标题格式：`类型: 摘要`，类型取 `feat` / `fix` / `i18n` / `docs` / `refactor` / `chore`
- 一个 PR 只做一件事
- 不要提交：`build/`、`.idea/`、签名密钥（keystore / key.properties）等

## 行为准则

保持友善、就事论事。任何形式的骚扰不可接受。

## 权利说明

本项目未附带开源许可证，保留所有权利。提交贡献即表示同意你的贡献内容随项目一同分发。如后续项目调整授权方式，会在此文件同步说明。
