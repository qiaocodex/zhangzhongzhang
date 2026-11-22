# 发布到 GitHub（zhangzhongzhang 仓库）

1.1 验收通过（真机清单跑完、CI 全绿）后，按以下步骤建仓并推送。

## 0. 前置

- 安装并登录 GitHub CLI：`winget install GitHub.cli` → `gh auth login`
- 确认 `git config --global user.name / user.email` 已配置
- 确认 `.gitignore` 已排除：`build/`、`android/key.properties`、`*.jks`、`.idea/`、`.dart_tool/`

## 1. 检查提交内容

```bash
git status
git log --oneline        # 本地已有 init 提交与 1.1 提交
```

## 2. 建仓 + 首次推送（公开仓库）

```bash
gh repo create zhangzhongzhang --public --source=. --remote=origin --push
```

推上去之后 GitHub Actions 会自动跑 CI（analyze + test + cloud-test + web-integration）。

## 3. 配置 CI 签名（可选，用于发布签名 APK）

仓库 Settings → Secrets and variables → Actions 添加：

- `ANDROID_KEYSTORE_BASE64`：keystore 的 base64（见 docs/release.md 1.3）
- `ANDROID_KEY_PROPERTIES_BASE64`：key.properties 的 base64

## 4. 发布 1.1 Release

```bash
git tag v1.1.0
git push origin v1.1.0
```

Release 工作流会构建 Android APK（分架构）+ Windows zip + Web zip，自动挂到 GitHub Release。

## 5. 后续版本节奏

1. 开发分支直接推 main（个人项目）；多人协作时改用 PR 流程
2. 发版三件套：`pubspec.yaml` 版本 + `lib/core/app_meta.dart` 常量 + `docs/CHANGELOG.md`
3. 真机清单（docs/verification-checklist.md）按需抽测受影响项
4. 打 tag `v1.x.x` → CI 出 Release
