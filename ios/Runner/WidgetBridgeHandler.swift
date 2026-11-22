import Flutter
import WidgetKit

/// Flutter 与 WidgetKit 的共享快照桥，并可靠传递快速记账深链动作。
final class WidgetBridgeHandler: NSObject {
  static let shared = WidgetBridgeHandler()
  static let channelName = "ledger_in_hand/widgets"
  static let appGroupIdentifier = "group.com.ledgerinhand.ledgerInHand"

  private enum Keys {
    static let snapshot = "widget_snapshot_v1"
    static let pendingAction = "widget_pending_action_v1"
  }

  private var channel: FlutterMethodChannel?

  private override init() {
    super.init()
  }

  private var defaults: UserDefaults? {
    UserDefaults(suiteName: Self.appGroupIdentifier)
  }

  func attach(channel: FlutterMethodChannel) {
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "widgets_unavailable", message: nil, details: nil))
        return
      }
      switch call.method {
      case "update":
        self.update(call: call, result: result)
      case "consumeLaunchAction":
        let action = self.defaults?.string(forKey: Keys.pendingAction)
        self.defaults?.removeObject(forKey: Keys.pendingAction)
        result(action)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func update(call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    guard let snapshot = arguments?["snapshot"] as? String,
      !snapshot.isEmpty,
      let data = snapshot.data(using: .utf8)
    else {
      result(FlutterError(code: "invalid_snapshot", message: "Snapshot is empty", details: nil))
      return
    }

    do {
      let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
      guard object?["widgets"] is [String: Any] else {
        result(FlutterError(code: "invalid_snapshot", message: "Missing widget contents", details: nil))
        return
      }
      guard let defaults else {
        result(FlutterError(code: "app_group_unavailable", message: nil, details: nil))
        return
      }
      defaults.set(snapshot, forKey: Keys.snapshot)
      WidgetCenter.shared.reloadAllTimelines()
      result(true)
    } catch {
      result(FlutterError(code: "invalid_snapshot", message: error.localizedDescription, details: nil))
    }
  }

  /// WidgetKit 通过 ledgerinhand://widget/quick-add 打开 App。
  /// 若 Dart 尚未监听，动作保留到 consumeLaunchAction；收到 true 确认后才移除。
  @discardableResult
  func handle(url: URL) -> Bool {
    guard url.scheme?.lowercased() == "ledgerinhand",
      url.host?.lowercased() == "widget",
      url.path == "/quick-add"
    else {
      return false
    }

    let action = "quick_add"
    defaults?.set(action, forKey: Keys.pendingAction)
    channel?.invokeMethod("launchAction", arguments: action) { [weak self] response in
      if (response as? NSNumber)?.boolValue == true {
        self?.clearPending(action: action)
      }
    }
    return true
  }

  private func clearPending(action: String) {
    guard defaults?.string(forKey: Keys.pendingAction) == action else { return }
    defaults?.removeObject(forKey: Keys.pendingAction)
  }
}
