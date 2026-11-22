# 真机 / 端到端验证清单

这些功能的代码已完成，但需要真实设备/环境确认。每项验证后在「记录」栏填写结果与日期，
全部通过即可在 CHANGELOG 标记为已验证。性能指标测量协议见 [performance.md](performance.md)。

已在本机验证过的部分（1.1 开发期间）：

- ✅ 自托管云端 API：7 组服务端测试全过；curl 多用户端到端（注册/建账本/快照/增量游标/共享角色/陌生人隔离）
- ✅ Flutter LedgerCloudSyncClient ↔ 真实 Node 服务：快照往返 + 增量推送拉取（`LIH_CLOUD_URL=http://127.0.0.1:8080 flutter test test/cloud_live_test.dart`）
- ✅ 集成冒烟（首页/预算超支提示/AI 记账/韩语/暗黑）：`flutter test integration_test/web_smoke_test.dart -d windows`
- ✅ Web 发布构建启动：浏览器确认初始化数据落盘、渲染管线正常
- ✅ Windows 版全流程手动使用

## 1. 截图自动记账（B1）

**Android（无障碍）**
- [ ] 环境：真机 Android 8+，安装 release 包
- [ ] 步骤：设置 → 截图自动记账 → 去开启无障碍权限 → 系统设置里授权 → 用支付宝/微信/云闪付各支付一单 → 回到待确认队列
- [ ] 预期：支付成功后 5 秒内截图文字进入待确认队列；金额/商户解析正确；开启「自动入账」后直接入账
- [ ] 记录：__________（日期 / 机型 / 支付App / 结果）

**iOS（快捷指令 + 背部双击）**
- [ ] 环境：iPhone iOS 14+（需 Mac 构建）
- [ ] 步骤：自动记账页复制示例 URL → 快捷指令创建（最新截图→提取文本→打开 URL）→ 设置背部双击触发 → 微信支付一单后双击背部
- [ ] 预期：截图文字经 URL 传入并进入待确认队列
- [ ] 记录：__________

## 2. 桌面小组件（B2）

- [ ] Android：桌面长按 → 小组件 → 掌中账，逐一添加 8 类（收支速览/净资产/快速记账/预算/最近交易/仪表盘/消费节奏/记账连续），各缩放 2-3 种规格
- [ ] 预期：14 种规格正常渲染无黑块；记一笔账后数据刷新（或点「立即同步」）；预算超支的 widget 变红；快速记账点击拉起 App 记账页
- [ ] iOS：WidgetKit 扩展添加小/中/大三尺寸，数据与主题跟随
- [ ] 记录：__________

## 3. 生物识别启动锁（B3）

- [ ] Android：设置 → 启动生物识别验证 → 录入指纹后杀进程重启 → 指纹解锁进入；关闭开关后直接进入
- [ ] iOS：Face ID / Touch ID 各验一遍（需真机，模拟器无效）
- [ ] 预期：未配置锁屏的设备给出不可用提示；验证失败 3 次仍停在锁屏页
- [ ] 记录：__________

## 4. OCR 真实识别率（B4）

- [ ] 收集 ≥50 张真实支付宝/微信/云闪付截图 + 10 张纸质收据照片
- [ ] 仅本地引擎识别一遍 → 记录金额/商家/日期/分类正确率
- [ ] 开启 GLM 云端后双引擎再识别一遍 → 对比提升
- [ ] 验收：融合后字段准确率 ≥95%（PRD）；未达标样本文本加入 `test/eval/receipt_corpus.dart` 作为回归护栏
- [ ] 表格与流程见 [performance.md](performance.md) 第 5 节
- [ ] 记录：__________

## 5. 语音记账（B5）

- [ ] Android/iOS：AI 页按住说话 → 普通话清晰语速正常 → 识别准确 → 确认入账成功
- [ ] 连续输入：一句话含多个信息（"昨天打车 32 元 + 午饭 45 元"）观察表现
- [ ] 方言/口音：各试 3 句，记录可用性（不可接受则标注"需云端"）
- [ ] Web（Chrome）：浏览器语音识别走系统 Web Speech API
- [ ] 记录：__________

## 6. 云同步真实服务端（B6，共 7 种）

自托管 Cloud 已在本机端到端验证（见顶部）。以下为真实远端服务：

- [ ] 阿里云盘：alipan.com/developer 创建应用 → 授权获取刷新令牌 → 同步页测试连接 → 上传/下载/再次上传（覆盖）→ 确认令牌自动轮换且重启应用后仍可用
- [ ] 百度网盘：pan.baidu.com/union 创建应用 → 授权获取刷新令牌 → 上传到 /apps/<应用名>/ → 下载恢复 → 确认覆盖上传正常

- [ ] WebDAV：坚果云（或群晖/Nextcloud），上传→下载→增量→冲突确认弹窗
- [ ] Supabase：建表（见设置页提示文案）→ RLS 策略 → 快照读写
- [ ] S3/R2：Cloudflare R2（Region=auto）→ 快照读写 → 开启端到端加密后服务端只见密文
- [ ] iCloud：两台登录同一 Apple ID 的 iOS 设备，A 记账 → B 下载恢复
- [ ] 断网/弱网：同步失败提示正确，本地数据不受影响
- [ ] 记录：__________

## 7. 自托管云端真实部署 + 多人共享（B7）

本机已验证（内存存储 + curl + 客户端集成测试）。剩余为真实服务器部署：

- [ ] 云服务器：`docker compose up -d`（Postgres + server），设置 `JWT_SECRET` 与 `DATABASE_URL`
- [ ] `docker compose logs` 无报错，`GET /api/health` 正常
- [ ] 两台设备（或浏览器 + 手机 App）注册两个账号，A 建账本共享给 B（editor），双方各记几笔 → 增量同步互相可见
- [ ] B 改为 viewer → B 推送被拒
- [ ] 重启容器后 JWT_SECRET 生效，登录态保留，数据仍在（Postgres 持久化）
- [ ] 记录：__________

## 8. 全平台分发（B8）

- [ ] Windows：已验证（安装/卸载/升级覆盖、中文路径、杀软误报检查）
- [ ] macOS：需 Mac——`flutter build macos --release`，签名（Developer ID 或本地 -）、启动、iCloud/生物识别按矩阵逐项
- [ ] Linux：AppImage/deb 打包在一台真实 Linux 发行版安装运行
- [ ] Android 各商店包：`flutter build apk --release`（通用）+ `--split-per-abi`（分架构）在 3 个不同厂商 ROM（MIUI/ColorOS/HarmonyOS）安装启动
- [ ] iOS：TestFlight 分发给 2-3 台真机
- [ ] 记录：__________

## 附：本地跑 Web 集成测试（需要 Chrome + chromedriver）

```bash
chromedriver --port=4444 &
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/web_smoke_test.dart -d web-server --web-port 8090
# CI 上的 web-integration 任务跑的就是这条链路
```
