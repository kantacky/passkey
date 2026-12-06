public import Domain
import Foundation
import Synchronization

/// 送信待ちに入ったメールを記録するフェイク
public final class RecordingMailOutbox: MailOutbox {
  private let storage = Mutex<[MailMessage]>([])

  public init() {}

  public func enqueue(_ message: MailMessage) async {
    storage.withLock { $0.append(message) }
  }

  public var messages: [MailMessage] { storage.withLock { $0 } }

  public func messages(to address: String) -> [MailMessage] {
    messages.filter { $0.to == address }
  }

  public func clear() {
    storage.withLock { $0.removeAll() }
  }

  /// 最後に届いた確認メールの 6 桁のコード
  public func latestCode(to address: String) -> String? {
    messages(to: address).reversed().lazy.compactMap { Self.code(in: $0.text) }.first
  }

  /// 最後に届いた確認メールのマジックリンクのトークン
  public func latestLinkToken(to address: String) -> String? {
    messages(to: address).reversed().lazy.compactMap { Self.linkToken(in: $0.text) }.first
  }

  /// 最後に届いた確認メールのマジックリンク
  public func latestLink(to address: String) -> String? {
    messages(to: address).reversed().lazy.compactMap { message in
      message.text.split(whereSeparator: \.isWhitespace).map(String.init).first {
        $0.hasPrefix("https://")
      }
    }.first
  }

  static func code(in text: String) -> String? {
    guard let range = text.range(of: #"確認コード: (\d{6})"#, options: .regularExpression)
    else { return nil }
    return String(text[range].suffix(6))
  }

  static func linkToken(in text: String) -> String? {
    guard let range = text.range(of: #"#token=[A-Za-z0-9_-]+"#, options: .regularExpression)
    else { return nil }
    return String(text[range].dropFirst("#token=".count))
  }
}
