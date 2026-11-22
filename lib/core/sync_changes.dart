import 'dart:convert';

import 'models.dart';

/// 增量同步的最小单位：某实体某条记录的一次变更。
class SyncOp {
  final String entity;
  final String id;
  final String op; // put / delete
  final Map<String, dynamic>? payload;
  final DateTime updatedAt;
  final int seq;
  final String deviceId;

  const SyncOp({
    required this.entity,
    required this.id,
    required this.op,
    this.payload,
    required this.updatedAt,
    this.seq = 0,
    this.deviceId = '',
  });

  String get key => '$entity:$id';
  bool get isDelete => op == 'delete';

  SyncOp copyWith({Map<String, dynamic>? payload, int? seq}) => SyncOp(
    entity: entity,
    id: id,
    op: op,
    payload: payload ?? this.payload,
    updatedAt: updatedAt,
    seq: seq ?? this.seq,
    deviceId: deviceId,
  );

  Map<String, dynamic> toJson() => {
    'entity': entity,
    'id': id,
    'op': op,
    'payload': payload,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'seq': seq,
    'deviceId': deviceId,
  };

  factory SyncOp.fromJson(Map<String, dynamic> j) => SyncOp(
    entity: j['entity'] as String? ?? '',
    id: j['id'] as String? ?? '',
    op: j['op'] as String? ?? 'put',
    payload: j['payload'] is Map<String, dynamic>
        ? j['payload'] as Map<String, dynamic>
        : null,
    updatedAt:
        DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    seq: (j['seq'] as num?)?.toInt() ?? 0,
    deviceId: j['deviceId'] as String? ?? '',
  );
}

/// 变更集计算与应用：只传输差异，冲突按 updatedAt（时间戳）解决。
class SyncChangeEngine {
  static const List<String> entities = [
    'ledgers',
    'accounts',
    'categories',
    'transactions',
    'budgets',
    'rules',
    'tags',
  ];

  static Map<String, Map<String, dynamic>> _index(dynamic list) {
    final result = <String, Map<String, dynamic>>{};
    if (list is List) {
      for (final item in list) {
        if (item is Map<String, dynamic> && item['id'] is String) {
          result[item['id'] as String] = item;
        }
      }
    }
    return result;
  }

  static DateTime _recordTime(Map<String, dynamic> record, DateTime now) {
    final updated = DateTime.tryParse(record['updatedAt'] as String? ?? '');
    return (updated ?? now).toUtc();
  }

  /// 比较基线与当前数据，产出新增/修改/删除操作。
  static List<SyncOp> diff({
    Map<String, dynamic>? baseline,
    required Map<String, dynamic> current,
    required DateTime now,
    String deviceId = '',
  }) {
    final clock = now.toUtc();
    final ops = <SyncOp>[];
    for (final entity in entities) {
      final before = _index(baseline?[entity]);
      final after = _index(current[entity]);
      after.forEach((id, record) {
        final prev = before[id];
        if (prev == null || jsonEncode(prev) != jsonEncode(record)) {
          ops.add(
            SyncOp(
              entity: entity,
              id: id,
              op: 'put',
              payload: record,
              updatedAt: _recordTime(record, clock),
              deviceId: deviceId,
            ),
          );
        }
      });
      for (final id in before.keys) {
        if (!after.containsKey(id)) {
          ops.add(
            SyncOp(
              entity: entity,
              id: id,
              op: 'delete',
              updatedAt: clock,
              deviceId: deviceId,
            ),
          );
        }
      }
    }
    return ops;
  }

  /// 应用远端变更；clocks 记录每条记录已接受的时间戳，旧变更不会覆盖新数据。
  static int apply(
    AppData data,
    Iterable<SyncOp> ops,
    Map<String, String> clocks,
  ) {
    final sorted = ops.toList()
      ..sort((a, b) {
        final byTime = a.updatedAt.compareTo(b.updatedAt);
        return byTime != 0 ? byTime : a.seq.compareTo(b.seq);
      });
    var applied = 0;
    for (final op in sorted) {
      final local = DateTime.tryParse(clocks[op.key] ?? '');
      if (local != null && op.updatedAt.isBefore(local)) continue;
      if (op.isDelete) {
        _delete(data, op.entity, op.id);
      } else if (op.payload != null) {
        _put(data, op.entity, op.payload!);
      } else {
        continue;
      }
      clocks[op.key] = op.updatedAt.toUtc().toIso8601String();
      applied++;
    }
    return applied;
  }

  static void _replace<T>(List<T> list, T item, String Function(T) idOf) {
    final index = list.indexWhere((e) => idOf(e) == idOf(item));
    if (index >= 0) {
      list[index] = item;
    } else {
      list.add(item);
    }
  }

  static void _put(AppData data, String entity, Map<String, dynamic> payload) {
    switch (entity) {
      case 'ledgers':
        _replace(data.ledgers, Ledger.fromJson(payload), (e) => e.id);
      case 'accounts':
        _replace(data.accounts, Account.fromJson(payload), (e) => e.id);
      case 'categories':
        _replace(data.categories, Category.fromJson(payload), (e) => e.id);
      case 'transactions':
        _replace(data.transactions, Txn.fromJson(payload), (e) => e.id);
      case 'budgets':
        _replace(data.budgets, Budget.fromJson(payload), (e) => e.id);
      case 'rules':
        _replace(data.rules, RecurringRule.fromJson(payload), (e) => e.id);
      case 'tags':
        _replace(data.tags, TagItem.fromJson(payload), (e) => e.id);
    }
  }

  static void _delete(AppData data, String entity, String id) {
    switch (entity) {
      case 'ledgers':
        data.ledgers.removeWhere((e) => e.id == id);
      case 'accounts':
        data.accounts.removeWhere((e) => e.id == id);
      case 'categories':
        data.categories.removeWhere((e) => e.id == id);
      case 'transactions':
        data.transactions.removeWhere((e) => e.id == id);
      case 'budgets':
        data.budgets.removeWhere((e) => e.id == id);
      case 'rules':
        data.rules.removeWhere((e) => e.id == id);
      case 'tags':
        data.tags.removeWhere((e) => e.id == id);
    }
  }
}
