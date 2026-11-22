# 掌中账 LedgerInHand

开源、隐私优先的个人记账应用。数据完全本地加密存储，同步可选自托管，不依赖任何第三方云服务。

> Copyright © 2026 掌中账作者。本项目未附带开源许可证，保留所有权利——你可以查看与学习源码，但未经授权请勿二次分发或商用。

## 功能特性

- **多账本 / 多账户 / 转账**：账本间数据隔离，账户间自由转账
- **二级分类 + 标签**：分类支持父子两级，交易可打多个标签
- **预算**：总预算 + 分类预算，超支高亮提醒，支持系统通知（Android / iOS / macOS）
- **周期记账**：按规则自动生成周期性收支
- **图表与年度报告**：月度趋势、分类占比、日消费分布
- **导入导出**：CSV / YAML 全量导出与导入，数据随时带走
- **AI 对话记账**：本地意图解析 + 可选 GLM 云端大模型，一句话记账
- **OCR 识别**：本地 ML Kit（中文）+ 云端 GLM 双引擎，截图/票据自动提取金额与商户
- **截图自动记账**：Android 无障碍监听支付宝/微信/云闪付；iOS 背部双击 + 快捷指令
- **语音记账**：speech_to_text 语音输入
- **7 种云同步**：LedgerInHand Cloud（自托管）/ iCloud / Supabase / WebDAV / S3 / 阿里云盘 / 百度网盘，支持增量同步与冲突解决，可选端到端加密
- **多人共享账本**：自托管云端支持成员角色（所有者 / 可读写 / 只读）
- **桌面小组件**：Android 8 类 14 规格，iOS WidgetKit 扩展
- **安全**：AES-GCM-256 本地加密存储 + 生物识别启动锁
- **界面**：Material 3、暗黑模式、主题色切换动画、响应式布局（手机 / 平板 / 桌面）
- **语言**：简体中文 / 繁體中文 / English / 한국어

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

## 从源码构建

要求：Flutter 3.50 stable（Dart ^3.14）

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

5 分钟用 Docker 起一个完全属于你的同步服务（Node + Postgres，自带 Web 控制台）：

```bash
cd cloud
docker compose up -d
# 打开 http://localhost:8080 —— 注册、建账本、复制令牌与账本 ID
```

然后在 App 的「设置 → 同步」选择 LedgerInHand Cloud，填入服务地址、令牌和账本 ID 即可。支持增量同步与多人共享（owner / editor / viewer 角色），详见 [cloud/README.md](cloud/README.md)。

## 同步与端到端加密

- 快照模式：整本账 JSON 快照上传，远端更新时提示冲突确认；阿里云盘/百度网盘走各自开放平台 API，凭据保存在本机
- 增量模式：按操作日志同步，按记录级时间戳解决冲突
- 可选密码加密：PBKDF2（200,000 次迭代）+ AES-GCM-256，服务端只见密文

## 开发

```bash
flutter analyze   # 静态检查
flutter test      # 单元 / 组件测试
npm --prefix cloud test   # 云端 API 测试
```

文档：

- [发布与签名流程](docs/release.md)
- [性能指标测量](docs/performance.md)
- [真机验证清单](docs/verification-checklist.md)
- [语言贡献指南](docs/i18n-guide.md)
- [更新日志](docs/CHANGELOG.md)

## 隐私

- 本地数据使用 AES-GCM-256 加密（密钥存于系统安全存储），并每日自动备份 JSON
- 不内置任何统计 SDK、广告 SDK 或遥测
- 云端 AI（GLM）与云端 OCR 仅在你主动开启并填入自己的 API Key 后按次调用
