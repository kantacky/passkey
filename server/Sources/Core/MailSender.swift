public import AsyncHTTPClient
public import Foundation
public import Logging
import NIOCore
import NIOHTTP1

public struct MailMessage: Sendable, Equatable {
    public var to: String
    public var subject: String
    public var text: String

    public init(to: String, subject: String, text: String) {
        self.to = to
        self.subject = subject
        self.text = text
    }
}

public protocol MailSender: Sendable {
    func send(_ message: MailMessage) async throws
}

public struct NullMailSender: MailSender {
    public init() {}
    public func send(_ message: MailMessage) async throws {}
}

/// Sends mail through the Worker's outbound handler, which calls the Cloudflare Email Service
/// `send_email` binding. The sender address is fixed by the Worker.
public struct CloudflareMailSender: MailSender {
    private let endpoint: String
    private let client: HTTPClient

    public init(endpoint: String, client: HTTPClient = .shared) {
        self.endpoint = endpoint
        self.client = client
    }

    public func send(_ message: MailMessage) async throws {
        var request = HTTPClientRequest(url: endpoint)
        request.method = .POST
        request.headers.add(name: "content-type", value: "application/json")
        let body: [String: String] = ["to": message.to, "subject": message.subject, "text": message.text]
        request.body = .bytes(try JSONEncoder().encode(body))
        let response = try await client.execute(request, timeout: .seconds(10))
        _ = try await response.body.collect(upTo: 1024 * 1024)
        guard (200..<300).contains(Int(response.status.code)) else {
            throw MailSendError.unexpectedStatus(Int(response.status.code))
        }
    }
}

public enum MailSendError: Error {
    case unexpectedStatus(Int)
}

public actor MailQueue {
    private let sender: any MailSender
    private let logger: Logger

    public init(sender: any MailSender, logger: Logger) {
        self.sender = sender
        self.logger = logger
    }

    public func enqueue(_ message: MailMessage) {
        let logger = logger
        let sender = sender
        Task {
            await Self.sendWithRetry(sender: sender, message: message, logger: logger)
        }
    }

    public func sendNow(_ message: MailMessage) async {
        await Self.sendWithRetry(sender: sender, message: message, logger: logger)
    }

    private static func sendWithRetry(sender: any MailSender, message: MailMessage, logger: Logger) async {
        for attempt in 0..<3 {
            do {
                try await sender.send(message)
                return
            } catch {
                if attempt == 2 {
                    logger.error(
                        "mail_final_failure",
                        metadata: ["error": "\(String(describing: error))", "subject": "\(message.subject)"]
                    )
                } else {
                    let nanos = UInt64(pow(2.0, Double(attempt))) * 500_000_000
                    try? await Task.sleep(nanoseconds: nanos)
                }
            }
        }
    }
}
