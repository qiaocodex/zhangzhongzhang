import Flutter
import Foundation

/// 使用应用私有 iCloud Documents 容器同步同一份加密或明文快照。
/// 所有可能阻塞的容器解析与文件协调操作均在后台队列执行。
final class ICloudSyncHandler: NSObject {
  static let channelName = "ledger_in_hand/icloud"
  private static let snapshotPath = "ledger-in-hand/backup.json"

  private let queue = DispatchQueue(label: "com.ledgerinhand.icloud-sync", qos: .userInitiated)
  private let fileManager: FileManager

  init(fileManager: FileManager = .default) {
    self.fileManager = fileManager
    super.init()
  }

  func attach(channel: FlutterMethodChannel) {
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterError(code: "icloud_unavailable", message: nil, details: nil))
        return
      }
      switch call.method {
      case "download":
        self.queue.async {
          do {
            let snapshot = try self.download()
            DispatchQueue.main.async { result(snapshot) }
          } catch {
            self.finish(result, error: error, fallbackCode: "icloud_read_failed")
          }
        }
      case "upload":
        guard let body = call.arguments as? String else {
          result(FlutterError(code: "icloud_invalid_snapshot", message: nil, details: nil))
          return
        }
        self.queue.async {
          do {
            try self.upload(body: body)
            DispatchQueue.main.async { result(nil) }
          } catch {
            self.finish(result, error: error, fallbackCode: "icloud_write_failed")
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func finish(
    _ result: @escaping FlutterResult,
    error: Error,
    fallbackCode: String
  ) {
    let code = (error as? ICloudSyncError)?.code ?? fallbackCode
    DispatchQueue.main.async {
      result(FlutterError(code: code, message: error.localizedDescription, details: nil))
    }
  }

  private func snapshotURL() throws -> URL {
    guard fileManager.ubiquityIdentityToken != nil,
          let container = fileManager.url(forUbiquityContainerIdentifier: nil)
    else {
      throw ICloudSyncError(code: "icloud_unavailable")
    }
    let documents = container.appendingPathComponent("Documents", isDirectory: true)
    do {
      let url = documents.appendingPathComponent(Self.snapshotPath, isDirectory: false)
      let directory = url.deletingLastPathComponent()
      try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
      return url
    } catch {
      throw ICloudSyncError(code: "icloud_container_failed")
    }
  }

  private func download() throws -> [String: Any]? {
    let url = try snapshotURL()
    guard fileManager.fileExists(atPath: url.path) else { return nil }

    do {
      try fileManager.startDownloadingUbiquitousItem(at: url)
    } catch {
      // 已在本地的文件可直接读取；只有协调读取失败才向用户报告错误。
    }

    var coordinationError: NSError?
    var readError: Error?
    var data: Data?
    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) {
      coordinatedURL in
      do {
        data = try Data(contentsOf: coordinatedURL, options: [.mappedIfSafe])
      } catch {
        readError = error
      }
    }
    if coordinationError != nil || readError != nil {
      throw ICloudSyncError(code: "icloud_read_failed")
    }
    guard let data, let body = String(data: data, encoding: .utf8) else {
      throw ICloudSyncError(code: "icloud_invalid_snapshot")
    }

    var snapshot: [String: Any] = ["body": body]
    if let modifiedAt = try? url.resourceValues(forKeys: [.contentModificationDateKey])
      .contentModificationDate
    {
      snapshot["etag"] = ISO8601DateFormatter().string(from: modifiedAt)
    }
    return snapshot
  }

  private func upload(body: String) throws {
    guard let data = body.data(using: .utf8) else {
      throw ICloudSyncError(code: "icloud_invalid_snapshot")
    }
    let url = try snapshotURL()
    var coordinationError: NSError?
    var writeError: Error?
    NSFileCoordinator().coordinate(
      writingItemAt: url,
      options: [.forReplacing],
      error: &coordinationError
    ) { coordinatedURL in
      do {
        try data.write(to: coordinatedURL, options: [.atomic])
      } catch {
        writeError = error
      }
    }
    if coordinationError != nil || writeError != nil {
      throw ICloudSyncError(code: "icloud_write_failed")
    }
  }
}

private struct ICloudSyncError: Error {
  let code: String
}
