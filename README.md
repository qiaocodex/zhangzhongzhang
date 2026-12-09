# 掌中账 · LedgerInHand

> 开源、隐私优先的个人记账应用：数据本地加密，同步可选自托管，不依赖任何第三方云服务。

> Copyright © 2026 掌中账作者。本项目未附带开源许可证，保留所有权利——你可以查看与学习源码，但未经授权请勿二次分发或商用。

## 为什么做这个？

记账数据里装着收入、消费习惯、账户余额，是最不该随便交给第三方的数据。掌中账的默认状态是：**不注册、不联网、数据只在本机**。

几个设计取舍：

- **本地加密**：账本用 AES-GCM-256 加密存储，密钥放在系统安全存储，配合生物识别启动锁。
- **云能力可选且自带 Key**：AI 对话记账、云端 OCR 只有你主动开启并填入自己的 GLM API Key 后才会调用。
- **同步不绑定厂商**：iCloud、Supabase、WebDAV、S3、阿里云盘、百度网盘，或用 Docker 自托管 LedgerInHand Cloud，七种方式自己选。
- **数据能带走**：CSV / YAML 全量导出导入，不锁定在本应用里。

## 工作原理

```text
手动记账 / AI 对话 / OCR / 截图监听 / 语音
                  ↓
        本地解析与分类（可离线）
                  ↓
      AES-GCM-256 本地加密存储
                  ↓
        可选同步（快照 / 增量）
                  ↓
自托管 Cloud / iCloud / Supabase / WebDAV / S3 / 阿里云盘 / 百度网盘
                  ↓
  开启同步加密时：PBKDF2 20 万次 + AES-GCM-256，服务端只见密文
```

## 功能一览

### 记账

- **多账本 / 多账户 / 转账**：账本间数据隔离，账户间自由转账。
- **二级分类 + 标签**：分类支持父子两级，交易可打多个标签。
- **预算**：总预算 + 分类预算，超支高亮提醒，支持系统通知。
- **周期记账**：按规则自动生成周期性收支。
- **图表与年度报告**：月度趋势、分类占比、日消费分布。
- **导入导出**：CSV / YAML 全量导出与导入。

### 智能录入

- **AI 对话记账**：本地意图解析 + 可选 GLM 云端大模型，一句话记账。
- **OCR 识别**：本地 ML Kit（中文）+ 云端 GLM 双引擎，截图 / 票据自动提取金额与商户。
- **截图自动记账**：Android 无障碍监听支付宝 / 微信 / 云闪付；iOS 背部双击 + 快捷指令。
- **语音记账**：`speech_to_text` 语音输入。

### 同步与共享

- **7 种云同步**：LedgerInHand Cloud（自托管）/ iCloud / Supabase / WebDAV / S3 / 阿里云盘 / 百度网盘，支持增量同步与冲突解决，可选端到端加密。
- **多人共享账本**：自托管云端支持成员角色（所有者 / 可读写 / 只读）。

### 安全与界面

- **本地加密**：AES-GCM-256 + 生物识别启动锁。
- **桌面小组件**：Android 8 类 14 规格，iOS WidgetKit 扩展。
- **界面**：Material 3、暗黑模式、主题色切换动画、响应式布局（手机 / 平板 / 桌面）。
- **语言**：简体中文 / 繁體中文 / English / 한국어。

## 各端支持矩阵

| 功能 | Android | iOS | Windows | macOS | Linux | Web |
|---|---|---|---|---|---|---|
| 记账 / 预算 / 图表 / 导入导出 | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| AI 对话记账 / 云端 OCR | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| 本地 OCR（ML Kit） | ✅ | ✅ | — | — | — | — |
| 系统通知（预算提醒） | ✅ | ✅ | — | ✅ | — | — |
| 语音记账 | ✅ | ✅ | ✅ | ✅ | — | ✅（浏览器语音识别） |
| 生物识别锁 | ✅ | ✅ | — | ✅ | — | — |
| 桌面小组件 | ✅ | ✅（WidgetKit） | — | 计划中 | — | — |
| 截图自动记账 | ✅（无障碍） | ✅（背敲） | — | — | — | — |
| 云同步（7 种） | ✅ | ✅ | ✅ | ✅* | ✅ | ✅（除 iCloud；网盘同步视其 API 跨域策略） |

\* macOS 的 iCloud 同步需在 Xcode 中为 Runner 开启 iCloud 能力后可用。

## 下载与安装

安装包在 [Releases](https://github.com/qiaocodex/zhangzhongzhang/releases) 页面，当前最新为 **v1.1.0**：

| 平台 | 产物 | 说明 |
| --- | --- | --- |
| Android（arm64） | `ledger_in_hand_arm64-v8a_v1.1.0.apk` | 绝大多数现代手机 |
| Android（armv7） | `ledger_in_hand_armeabi-v7a_v1.1.0.apk` | 32 位旧设备 |
| Android（x86_64） | `ledger_in_hand_x86_64_v1.1.0.apk` | 模拟器 / x86 设备 |
| Web | `ledger_in_hand_web_v1.1.0.zip` | 解压后用静态 HTTP 服务托管 |
| Windows | `ledger_in_hand_windows_v1.1.0.zip` | 解压后运行 |
| iOS / macOS / Linux | 源码构建 | 需对应平台工具链，见下方构建命令 |

## 从源码构建

要求：Flutter 3.50 stable（Dart ^3.14）。

```bash
flutter pub get

# Android
flutter build apk --release --split-per-abi

# Windows
flutter build windows --release

# Web
flutter build web --release

# iOS / macOS（需要 macOS + Xcode + Apple 开发者账号）
flutter build ios --release
flutter build macos --release
```

## 自托管云端（LedgerInHand Cloud）

用 Docker 起一个完全属于你的同步服务（Node + Postgres，自带 Web 控制台）：

```bash
cd cloud
cp .env.example .env   # 修改 .env：设置强 POSTGRES_PASSWORD 和随机 JWT_SECRET
docker compose up -d
```

> `POSTGRES_PASSWORD` 与 `JWT_SECRET` 没有默认值，未配置时 `docker compose` 会直接报错退出；
> `JWT_SECRET` 建议用 `openssl rand -hex 32` 生成。

打开 <http://localhost:8080> 注册、建账本，复制令牌与账本 ID；然后在 App 的「设置 → 同步」选择 LedgerInHand Cloud，填入服务地址、令牌和账本 ID。支持增量同步与多人共享（owner / editor / viewer 角色），详见 [cloud/README.md](cloud/README.md)。

## 同步与端到端加密

- **快照模式**：整本账 JSON 快照上传，远端更新时提示冲突确认；阿里云盘 / 百度网盘走各自开放平台 API，凭据保存在本机。
- **增量模式**：按操作日志同步，按记录级时间戳解决冲突。
- **可选密码加密**：PBKDF2（200,000 次迭代）+ AES-GCM-256，服务端只见密文。

## 开发与测试

```bash
flutter analyze            # 静态检查
flutter test               # 单元 / 组件测试
npm --prefix cloud test    # 云端 API 测试
```

文档：

- [发布与签名流程](docs/release.md)
- [性能指标测量](docs/performance.md)
- [真机验证清单](docs/verification-checklist.md)
- [语言贡献指南](docs/i18n-guide.md)
- [更新日志](docs/CHANGELOG.md)

## 项目结构

```text
lib/
├── main.dart / app.dart / shell.dart   # 入口、主题装配、自适应外壳
├── core/
│   ├── models.dart / app_store.dart    # 数据模型与状态中枢
│   ├── local_database.dart             # 本地加密存储
│   ├── security_vault.dart             # 密钥与安全存储
│   ├── encrypted_snapshot.dart         # 快照加密（PBKDF2 + AES-GCM）
│   ├── sync_service.dart               # 同步调度
│   ├── sync_snapshot.dart / sync_changes.dart / pan_sync_clients.dart
│   ├── ai_service.dart / ocr_service.dart / local_ocr_engine.dart
│   ├── auto_capture_service.dart / voice_input_service.dart
│   ├── backup_store.dart / csv_io.dart / yaml_io.dart
│   ├── budget_alerts.dart / notification_service.dart
│   └── l10n/                           # 中 / 繁 / 英 / 韩 语言包
├── screens/                            # 首页 / 记录 / 预算 / 图表 / 账户 / 分类 /
│                                       # 标签 / 周期 / 同步 / OCR / AI / 设置 ...
└── widgets/                            # 交易编辑器、图表、通用组件、应用锁
cloud/                                  # Node + Postgres 自托管同步服务
test/ integration_test/ test_driver/    # 单元 / 集成 / Web 冒烟测试
docs/                                   # 发布、性能、验证、国际化等文档
```

## 常见问题

| 现象 | 原因 / 解决 |
| --- | --- |
| `docker compose up` 报缺少变量 | 没有创建 `.env`。复制 `cloud/.env.example` 为 `cloud/.env`，设置 `POSTGRES_PASSWORD` 与 `JWT_SECRET` |
| 云端登录后过一段时间就失效 | 没固定 `JWT_SECRET`，服务重启后签名密钥变化；在 `.env` 里设置固定值 |
| AI 对话记账 / 云端 OCR 没反应 | 需在设置里填入自己的 GLM API Key，并开启对应开关 |
| 截图自动记账不触发 | Android 需开启无障碍权限；iOS 需配置背部双击 + 快捷指令 |
| 预算超支没有系统通知 | 检查系统通知权限，以及设置里的「预算超支提醒」开关 |
| 多设备同步冲突 | 快照模式会提示确认；增量模式按记录级时间戳合并 |
| Web 端 iCloud 同步不可用 | iCloud 只在 Apple 平台提供；Web 端还受网盘 API 跨域策略影响 |
| 换手机前要做什么 | 数据本地加密，换机前请用 CSV / YAML 全量导出，或先配置云同步 |

## 隐私

- 本地数据使用 AES-GCM-256 加密（密钥存于系统安全存储），并每日自动备份 JSON。
- 不内置任何统计 SDK、广告 SDK 或遥测。
- 云端 AI（GLM）与云端 OCR 仅在你主动开启并填入自己的 API Key 后按次调用。

## License

Copyright © 2026 掌中账作者。本项目未附带开源许可证，保留所有权利——你可以查看与学习源码，但未经授权请勿二次分发或商用。
