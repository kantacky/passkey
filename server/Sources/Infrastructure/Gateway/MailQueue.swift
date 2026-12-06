public import DataSource
public import Domain
import Foundation
public import Logging

/// 応答を返した後にバックグラウンドで送り、失敗したら指数バックオフで 3 回まで試す
public actor MailQueue: MailOutbox {
  public static let maximumAttempts = 3

  private let transport: any MailTransport
  private let logger: Logger
  private let retryDelay: @Sendable (_ attempt: Int) -> Duration

  public init(
    transport: any MailTransport,
    logger: Logger,
    retryDelay: @escaping @Sendable (_ attempt: Int) -> Duration = { attempt in
      .milliseconds(500 * (1 << attempt))
    }
  ) {
    self.transport = transport
    self.logger = logger
    self.retryDelay = retryDelay
  }

  public func enqueue(_ message: MailMessage) {
    Task { [transport, logger, retryDelay] in
      await Self.sendWithRetry(
        transport: transport, message: message, logger: logger, retryDelay: retryDelay)
    }
  }

  /// 送り終える（または諦める）まで待つ。送れたら true
  @discardableResult
  public func sendNow(_ message: MailMessage) async -> Bool {
    await Self.sendWithRetry(
      transport: transport, message: message, logger: logger, retryDelay: retryDelay)
  }

  private static func sendWithRetry(
    transport: any MailTransport, message: MailMessage, logger: Logger,
    retryDelay: @Sendable (Int) -> Duration
  ) async -> Bool {
    for attempt in 0..<maximumAttempts {
      do {
        try await transport.send(message)
        return true
      } catch {
        if attempt == maximumAttempts - 1 {
          logger.error(
            "mail_final_failure",
            metadata: ["error": "\(String(describing: error))", "subject": "\(message.subject)"]
          )
        } else {
          try? await Task.sleep(for: retryDelay(attempt))
        }
      }
    }
    return false
  }
}
