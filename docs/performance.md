# 性能指标测量

PRD 目标：启动 <3s、操作 <200ms、同步 <5s、后台内存 <50MB。1.1 起应用内置轻量埋点，
桌面端可在「设置 → 关于掌中账」底部看到最近一次数据（`perf_diag_value`），真机测量协议如下。

## 内置埋点（lib/core/perf_metrics.dart）

| 指标 | 含义 | 采集点 |
|---|---|---|
| init | AppStore.init()：读库、迁移、周期记账补记 | `main.dart` Stopwatch |
| firstFrame | main() 开始到第一帧渲染完成（冷启动近似） | 首帧回调 |
| lastPersist | 最近一次全量本地持久化耗时 | `AppStore._persist()` |
| lastSync | 最近一次云同步耗时与推送/拉取数量 | `IncrementalSyncService.sync()` |

调试构建会在首帧后输出日志：`[perf] init=..ms firstFrame=..ms`。

## 1. 启动 <3s（Android 真机）

```bash
# 冷启动（先杀进程）
adb shell am force-stop com.ledgerinhand.ledger_in_hand
adb shell am start -W -n com.ledgerinhand.ledger_in_hand/.MainActivity
# 关注 TotalTime 与 WaitTime，重复 5 次取中位数
```

补充：`flutter run --release --trace-startup` 生成 `start_up_info.json`，
关注 `timeToFirstFrameRasterizedFirstFrame`。验收线：`TotalTime` < 3000ms（中端机）。

## 2. 操作 <200ms

- 记一笔账：从点击保存到列表刷新。肉眼看不出卡顿即达标；
  精确测量用 `flutter run --profile` + DevTools Performance 面板，录制「保存交易」一段，
  UI 线程帧耗时应 < 16.7ms（60fps 一帧），单次交互总时长 < 200ms。
- 内置的 lastPersist 是每笔写入的落盘耗时，中低端机应 < 100ms（全量 JSON 重写）。
  若超过，说明数据量已大到需要升级存储方案（v1.x 已知取舍，见 README）。

## 3. 同步 <5s

- 增量同步完成后，设置 → 关于 → 性能诊断行的「上次同步」即真实耗时（含网络往返）。
- 局域网自托管 LedgerInHand Cloud：< 1000ms；公网自托管：视链路 < 5000ms 验收。
- 首次快照全量上传不算增量指标（数据量决定），单独记录即可。

## 4. 后台内存 <50MB

```bash
# 应用在后台（Home 键退出）后执行：
adb shell dumpsys meminfo com.ledgerinhand.ledger_in_hand | grep TOTAL
# 关注 TOTAL PSS，应在 50MB 以下（不含 GPU 显存）；ML Kit 模型加载会增加前台内存，属正常
```

## 5. AI/OCR 准确率 >95%

- **解析层（已内置回归）**：`flutter test test/eval/receipt_eval_test.dart --reporter expanded`
  输出金额/商家/日期/类型/分类五项准确率（30 条模拟账单语料，阈值断言防回退）。
- **图片→文本层（需真机）**：收集 ≥50 张真实支付宝/微信/云闪付截图，人工核对 OCR 原文与实际账单字段，
  记录到下表；两端融合（本地 ML Kit + GLM）的综合字段准确率验收线 95%。

| 批次 | 样本数 | 金额正确 | 商家正确 | 日期正确 | 分类正确 | 备注 |
|---|---|---|---|---|---|---|
| 2026-11 | — | — | — | — | — | 待真机评测 |

- 补充语料：把识别失败的案例文本加进 `test/eval/receipt_corpus.dart`，阈值会自动变成防回归护栏。

## 6. 韩语等新语言的已知限制

本地 AI 意图解析关键词表（`ai_service.dart`）与 OCR 票据正则面向中英文；韩语输入回退云端 GLM。
性能上无影响，准确率验收只针对中英文语料。
