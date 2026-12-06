import Domain
import Foundation
import Logging

/// 監査用のセキュリティイベントを構造化ログに出す
struct SecurityEventLogger: Sendable {
  let logger: Logger

  func record(_ event: String, _ metadata: Logger.Metadata = [:]) {
    var merged: Logger.Metadata = ["event": "\(event)"]
    for (key, value) in metadata { merged[key] = value }
    logger.info("security_event", metadata: merged)
  }

  /// ログに残すメールアドレスの識別子（正規化した SHA-256 の先頭 12 桁）
  static func emailHash(_ email: String) -> String {
    String(SecurityUtils.sha256Hex(EmailAddress.normalize(email)).prefix(12))
  }
}
