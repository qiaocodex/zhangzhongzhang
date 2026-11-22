import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let iCloudSyncHandler = ICloudSyncHandler()
  private let widgetBridgeHandler = WidgetBridgeHandler.shared

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "ledger_in_hand/auto_capture",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    AutoCaptureReceiver.shared.attach(channel: channel)
    let iCloudChannel = FlutterMethodChannel(
      name: ICloudSyncHandler.channelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    iCloudSyncHandler.attach(channel: iCloudChannel)
    let widgetChannel = FlutterMethodChannel(
      name: WidgetBridgeHandler.channelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    widgetBridgeHandler.attach(channel: widgetChannel)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if WidgetBridgeHandler.shared.handle(url: url) ||
      AutoCaptureReceiver.shared.handle(url: url)
    {
      return true
    }
    return super.application(app, open: url, options: options)
  }
}

final class AutoCaptureReceiver: NSObject {
  static let shared = AutoCaptureReceiver()

  private let queueKey = "auto_capture_pending_v1"
  private let providersKey = "auto_capture_providers_v1"
  private let allowedProviders: Set<String> = ["alipay", "wechat", "unionpay"]
  private let lock = NSLock()
  private var channel: FlutterMethodChannel?

  private override init() {
    super.init()
  }

  func attach(channel: FlutterMethodChannel) {
    self.channel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call: call, result: result)
    }
  }

  private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isSupported":
      result(true)
    case "isEnabled":
      result(true)
    case "pending":
      lock.lock()
      let items = readLocked()
      lock.unlock()
      result(items)
    case "consume":
      let arguments = call.arguments as? [String: Any]
      let ids = Set((arguments?["ids"] as? [String]) ?? [])
      lock.lock()
      let remaining = readLocked().filter { !ids.contains(($0["id"] as? String) ?? "") }
      writeLocked(remaining)
      lock.unlock()
      result(nil)
    case "openSettings":
      DispatchQueue.main.async {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
      }
      result(true)
    case "setProviders":
      let arguments = call.arguments as? [String: Any]
      let providers = Set((arguments?["providers"] as? [String]) ?? []).intersection(allowedProviders)
      UserDefaults.standard.set(Array(providers), forKey: providersKey)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @discardableResult
  func handle(url: URL) -> Bool {
    guard url.scheme?.lowercased() == "ledgerinhand",
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          components.host?.lowercased() == "auto-capture" || url.path == "/auto-capture",
          let queryItems = components.queryItems,
          let text = queryItems.first(where: { $0.name == "text" })?.value?
            .trimmingCharacters(in: .whitespacesAndNewlines),
          !text.isEmpty,
          isSuccessfulPayment(text),
          containsAmount(text)
    else {
      return false
    }

    let source = queryItems.first(where: { $0.name == "source" })?.value ?? "shortcut"
    if allowedProviders.contains(source) {
      let selected = Set(UserDefaults.standard.stringArray(forKey: providersKey) ?? Array(allowedProviders))
      guard selected.contains(source) else { return true }
    }
    let normalizedText = String(text.prefix(24000))
    guard let item = add(text: normalizedText, source: source) else { return true }
    DispatchQueue.main.async { [weak self] in
      self?.channel?.invokeMethod("captureAdded", arguments: item)
    }
    return true
  }

  private func add(text: String, source: String) -> [String: Any]? {
    lock.lock()
    defer { lock.unlock() }
    var items = readLocked()
    let now = Int64(Date().timeIntervalSince1970 * 1000)
    let signature = text.replacingOccurrences(
      of: "\\s+",
      with: "",
      options: .regularExpression
    )
    let duplicate = items.contains { item in
      let itemText = (item["text"] as? String ?? "").replacingOccurrences(
        of: "\\s+",
        with: "",
        options: .regularExpression
      )
      let createdAt = (item["createdAt"] as? NSNumber)?.int64Value ?? 0
      return item["source"] as? String == source &&
        itemText == signature && now - createdAt < 4000
    }
    if duplicate { return nil }

    let item: [String: Any] = [
      "id": "capture_\(now)_\(UUID().uuidString)",
      "text": text,
      "path": NSNull(),
      "bytes": NSNull(),
      "source": source,
      "createdAt": now,
    ]
    items.insert(item, at: 0)
    if items.count > 50 {
      items = Array(items.prefix(50))
    }
    writeLocked(items)
    return item
  }

  private func readLocked() -> [[String: Any]] {
    UserDefaults.standard.array(forKey: queueKey) as? [[String: Any]] ?? []
  }

  private func writeLocked(_ items: [[String: Any]]) {
    UserDefaults.standard.set(items, forKey: queueKey)
  }

  private func isSuccessfulPayment(_ text: String) -> Bool {
    let keywords = [
      "支付成功", "付款成功", "交易成功", "收款成功", "支付完成",
      "转账成功", "退款成功", "充值成功", "payment successful", "paid successfully",
    ]
    return keywords.contains { text.range(of: $0, options: .caseInsensitive) != nil }
  }

  private func containsAmount(_ text: String) -> Bool {
    let patterns = [
      #"(?:实付(?:金额)?|实际支付|付款金额|支付金额|交易金额|订单金额|金额|总计|合计)\s*[:：]?\s*(?:人民币|rmb|cny)?\s*[¥￥$€£]?\s*\d[\d,]*(?:\.\d{1,2})?"#,
      #"[¥￥$€£]\s*\d[\d,]*(?:\.\d{1,2})?"#,
      #"\d[\d,]*(?:\.\d{1,2})?\s*(?:元|块钱|rmb|cny)"#,
      #"(?<![\d.])\d[\d,]*\.\d{1,2}(?![\d.])"#,
    ]
    return patterns.contains {
      text.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil
    }
  }
}
