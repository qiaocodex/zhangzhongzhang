import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// 系统通知（预算超支提醒等）。
/// 支持 Android / iOS / macOS；Windows、Linux、Web 无系统通知，调用为安全空操作。
class NotificationService {
  static const int _budgetAlertId = 1001;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  bool get platformSupported =>
      !kIsWeb &&
      (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  /// 初始化插件。失败时静默降级（后续调用都是空操作）。
  Future<void> initialize() async {
    if (_initialized || !platformSupported) return;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        // 权限在用户打开设置开关时申请，不在这里弹。
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: androidInit,
          iOS: darwinInit,
          macOS: darwinInit,
        ),
      );
      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService initialize failed: $e');
    }
  }

  /// 申请系统通知权限。返回是否获得授权（不支持的平台返回 false）。
  Future<bool> requestPermission() async {
    if (!platformSupported) return false;
    try {
      await initialize();
      if (Platform.isAndroid) {
        final impl = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        return await impl?.requestNotificationsPermission() ?? false;
      }
      final impl = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await impl?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    } catch (e) {
      debugPrint('NotificationService requestPermission failed: $e');
      return false;
    }
  }

  /// 发送一条预算超支通知。通道名按当前语言传入，Android 上用户可见。
  Future<void> showBudgetAlert({
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    if (!_initialized) return;
    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          'budget_alerts',
          channelName,
          channelDescription: channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: const DarwinNotificationDetails(presentAlert: true),
      );
      await _plugin.show(id: _budgetAlertId, title: title, body: body, notificationDetails: details);
    } catch (e) {
      debugPrint('NotificationService showBudgetAlert failed: $e');
    }
  }
}
