/// 轻量性能埋点：记录启动、保存、同步耗时，用于 PRD 指标自测
/// （启动 <3s、操作 <200ms、同步 <5s、内存 <50MB 的测量协议见 docs/performance.md）。
class PerfMetrics {
  PerfMetrics._();

  static final PerfMetrics instance = PerfMetrics._();

  /// AppStore.init()（读库、迁移、周期记账补记）耗时
  int? initMs;

  /// 从 main() 开始到第一帧渲染完成的耗时（冷启动近似值）
  int? firstFrameMs;

  /// 最近一次全量本地持久化耗时
  int? lastPersistMs;

  /// 最近一次云同步（增量或快照）耗时与结果摘要
  int? lastSyncMs;
  String? lastSyncResult;
}
