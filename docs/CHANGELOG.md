# 更新日志

## 1.1.0+2（2026-11-22）

首个开源版本（github.com/zhangzhongzhang）。

### 新增

- **预算超支系统通知**：本月支出超过预算时发送系统推送（Android 13+ 运行时申请通知权限、iOS/macOS 同步支持），每预算每月只提醒一次；设置页新增「预算超支提醒」开关与「系统通知权限」授权入口；Windows/Web 无系统通知时保留应用内红字提示
- **韩语语言包**：全量 545 条界面文案翻译（한국어），韩式数字单位（만/억），韩元 KRW 币种；机器辅助翻译，欢迎母语贡献者润色
- **社区语言贡献机制**：文案按语言拆分为 `lib/core/l10n/strings_*.dart` 四个文件；新增键一致性/占位符一致性测试护栏；设置页新增「帮助翻译掌中账」入口；新增 `docs/i18n-guide.md` 与 `CONTRIBUTING.md`
- **主题切换动画**：主题模式与主题色切换时 400ms easeOutCubic 过渡
- **性能埋点**：启动初始化、首帧、本地保存、云同步耗时记录；设置 → 关于处显示本机实测数据（协议见 docs/performance.md）
- **OCR/AI 评测工具**：30 条模拟账单语料 + 字段准确率报告 + 回归阈值断言（`flutter test test/eval/receipt_eval_test.dart`）
- **Web/桌面集成冒烟测试**：真实 App 内驱动首页 → 预算 → AI 记账 → 超支提示 → 切韩语 → 暗黑（`integration_test/web_smoke_test.dart`，CI 含 web-integration 任务）
- **阿里云盘 / 百度网盘同步**：开放平台 API 原生接入（快照模式：测试连接/上传本机备份/下载远程备份）；刷新令牌自动轮换并加密保存在本机；百度网盘路径自动归一到 /apps/ 应用目录；需在各自开放平台创建应用后粘贴令牌（说明见同步页提示）
- **币种**：韩元 KRW
- **文档**：发布签名流程、性能测量协议、真机验证清单、云端部署说明（cloud/README.md）、贡献指南

### 修复

- **Web 端启动即黑屏**（1.0 遗留阻断问题）：`newId()` 使用 `Random().nextInt(1 << 32)` 在 dart2js 上抛 RangeError，导致初始化崩溃；改用 2^31 以内上限
- **标签页 FAB Hero 冲突**：首页与明细页的 FloatingActionButton 共存于 IndexedStack，路由动画时报「multiple heroes」异常；各自指定唯一 heroTag
- **OCR/AI 解析 4 项缺陷**（由评测工具发现）：ASCII 关键词子串碰撞（"steam" 误命中 "tea" 判成咖啡）改为整词匹配；聊天「转账」引导语吞掉账单分类，OCR 分类改为直接检测；收入正则补「退款/奖金」；英文关键词表补 starbucks/影城/山姆
- 英文 AI 预算回复缺 `{month}` 占位符

### 变更

- Android release 签名支持 `android/key.properties`（无配置时回退 debug 签名），签名与发布流程见 docs/release.md
- 云同步服务端（cloud/）补齐 README：API 表、角色说明、Docker 快速开始
- 版本显示改为集中常量（lib/core/app_meta.dart）

## 1.0.0+1（2026-11，内部预览）

多账本/多账户/转账、二级分类、标签、预算、周期记账、图表与年度报告、CSV/YAML 导入导出、AI 对话记账、OCR（本地 ML Kit + 云端 GLM）、语音记账、截图自动记账入口、5 种云同步配置、暗黑模式、三语言、桌面小组件、本地加密存储、生物识别入口。Windows / Android 预览包已分发（build/ 目录）。
