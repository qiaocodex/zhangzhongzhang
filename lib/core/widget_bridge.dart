import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_store.dart';
import 'widget_data.dart';

/// Flutter 与原生桌面小组件之间的桥：同步快照、处理桌面快速记账。
class WidgetBridge {
  WidgetBridge._();

  static const MethodChannel _channel = MethodChannel('ledger_in_hand/widgets');

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// 生成最新快照并通知原生端刷新所有小组件。
  static Future<void> sync(AppStore store) async {
    if (!supported) return;
    try {
      final snapshot = WidgetDataBuilder.encodeSnapshot(store);
      await _channel.invokeMethod<bool>('update', {'snapshot': snapshot});
    } on MissingPluginException {
      // 无原生实现（测试或其他平台），静默跳过。
    } catch (e) {
      debugPrint('同步桌面小组件失败: $e');
    }
  }

  /// 冷启动时取出桌面小组件携带的启动动作。
  static Future<String?> takeLaunchAction() async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<String>('consumeLaunchAction');
    } catch (_) {
      return null;
    }
  }

  /// 应用运行期间接收原生发来的动作（如点击快速记账按钮）。
  static void listenLaunchActions(void Function(String action) onAction) {
    if (!supported) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'launchAction' && call.arguments is String) {
        onAction(call.arguments as String);
        // iOS 原生侧收到确认后才清除待处理动作，避免引擎尚未就绪时丢失。
        return true;
      }
      return false;
    });
  }

  static void stopListening() {
    if (!supported) return;
    _channel.setMethodCallHandler(null);
  }
}
