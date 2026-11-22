# 发布与签名流程

本文覆盖 1.1 及以后版本的发布：Android 签名、各应用商店、GitHub Release、版本号规则。

## 0. 版本号

- 唯一来源是 `pubspec.yaml` 的 `version: x.y.z+n`（`n` 是 Android versionCode，每次发版 +1）
- 当前：`1.1.0+2`
- 改完后 `flutter pub get`，让 `android/local.properties` 里的 `flutter.versionName/versionCode` 重新生成

## 1. Android 正式签名（一次性）

### 1.1 生成上传密钥

```bash
keytool -genkey -v -keystore android/app/upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 36500 -alias upload
```

按提示输入 keystore 密码与 key 密码（两者可以相同）。**密钥文件与密码一旦丢失，将无法再向应用宝/Play 发布更新**——请把 jks 和密码离线备份（不要提交进 git，`.gitignore` 已排除 `*.jks` / `key.properties`）。

### 1.2 配置签名

```bash
cp android/key.properties.example android/key.properties
# 填入 storeFile=upload-keystore.jks、keyAlias=upload、storePassword、keyPassword
```

之后 `flutter build apk --release` 自动用正式签名；没有 `android/key.properties` 时回退 debug 签名（仅限本地与 CI 预览，不能上架）。

### 1.3 CI 自动签名（可选）

在 GitHub 仓库 Settings → Secrets and variables → Actions 添加两个 secret：

- `ANDROID_KEYSTORE_BASE64`：`base64 -w 0 android/app/upload-keystore.jks` 的输出（Windows 用 `certutil -encode upload-keystore.jks encoded.txt` 后取内容）
- `ANDROID_KEY_PROPERTIES_BASE64`：`base64 -w 0 android/key.properties` 的输出

打 tag 时 `release.yml` 会自动还原密钥并签名构建。

## 2. 构建

```bash
# 直装 APK（GitHub Release 用，按 ABI 拆分体积更小）
flutter build apk --release --split-per-abi
# 产物：build/app/outputs/flutter-apk/app-arm64-v8a-release.apk 等

# Google Play / 部分商店用 AAB
flutter build appbundle --release

# Windows
flutter build windows --release
# 打包 build/windows/x64/runner/Release 整个目录为 zip

# Web
flutter build web --release
# build/web 部署到任意静态托管（或用 GitHub Release 的 zip）
```

## 3. GitHub Release

```bash
# 1.1 验收通过后：
git tag v1.1.0
git push origin v1.1.0   # 推送后 CI 自动构建并发布 Release
```

Release 资产命名：`ledger_in_hand_arm64-v8a_v1.1.0.apk`、`ledger_in_hand_windows_v1.1.0.zip`、`ledger_in_hand_web_v1.1.0.zip`。

首次建仓推送见 [publish-github.md](publish-github.md)。

## 4. 应用商店

### 4.1 应用宝 / 国内安卓商店（需软著）

1. 准备：软著证书、ICP 备案（如做官网分发）、应用图标 512×512、至少 3-5 张手机截图
2. 构建：`flutter build apk --release`（应用宝要求单个通用 APK，不要 split）
3. 在腾讯开放平台 / 应用宝后台创建应用，填写隐私政策 URL（可用仓库 README）
4. 提交审核（首次约 1-3 个工作日）

### 4.2 Google Play

1. Play Console 注册（一次性 $25）
2. 创建应用 → 上传 `app-release.aab`
3. 必填：商店图标 512×512、功能图 1024×500、手机截图 ≥2 张、隐私政策 URL、数据安全声明（掌中账：数据仅本地存储/用户自选同步，不收集）
4. 内部测试轨道先验证 → 逐步晋级正式版

### 4.3 App Store（需 macOS + 开发者账号 $99/年）

1. `ios/Runner.xcodeproj` 已含 Runner / RunnerTests / LedgerWidgets 三个 target，签名选 Automatic，Xcode 里登录 Apple ID 后选择 Team（`DEVELOPMENT_TEAM` 当前为空，需手动指定）
2. App Store Connect 创建 App（Bundle ID `com.ledgerinhand.ledgerInHand`）
3. 能力开关：App Group（`group.com.ledgerinhand.ledgerInHand`）与 iCloud（`iCloud.com.ledgerinhand.ledgerInHand`）需在开发者后台注册后勾选
4. `flutter build ipa --release` → Transporter 或 `xcrun altool` 上传
5. 截图要求：6.9"/6.5" iPhone + 13" iPad 各一套；隐私问卷选"不收集数据"

## 5. 还需你提供的商店素材（代码无法替代）

- [ ] 应用图标（当前是 Flutter 默认图标；建议 1024×1024 PNG，可用 `flutter_launcher_icons` 一键生成全平台图标）
- [ ] 商店截图（手机 5-8 张、桌面 1-2 张）
- [ ] 功能描述文案（可基于 README 裁剪）
- [ ] 隐私政策 URL（可先指向仓库 README）

## 6. 发布前检查清单

- [ ] `flutter analyze` 无告警、`flutter test` 全绿
- [ ] `pubspec.yaml` 版本号已升级
- [ ] `docs/CHANGELOG.md` 已更新本版变更
- [ ] Windows 真机过一遍主流程（记账/预算/同步/设置）
- [ ] Android 真机：预算通知权限申请与超支通知到达
- [ ] Tag 推送后 Release 资产齐全、APK 真机安装可升级（签名一致）
