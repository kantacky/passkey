public import AsyncHTTPClient
public import Domain
import Foundation
import NIOCore
import NIOHTTP1

/// メールを 1 通送る。失敗は例外で返す
public protocol MailTransport: Sendable {
  func send(_ message: MailMessage) async throws
}

/// 送らずに捨てる（ローカル開発用）
public struct NullMailTransport: MailTransport {
  public init() {}
  public func send(_ message: MailMessage) async throws {}
}

/// Sends mail through the Worker's outbound handler, which calls the Cloudflare Email Service
/// `send_email` binding. The sender address is fixed by the Worker.
public struct CloudflareMailTransport: MailTransport {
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
    let body: [String: String] = [
      "to": message.to, "subject": message.subject, "text": message.text,
    ]
    request.body = .bytes(try JSONEncoder().encode(body))
    let response = try await client.execute(request, timeout: .seconds(10))
    _ = try await response.body.collect(upTo: 1024 * 1024)
    guard (200..<300).contains(Int(response.status.code)) else {
      throw MailTransportError.unexpectedStatus(Int(response.status.code))
    }
  }
}

public enum MailTransportError: Error, Equatable {
  case unexpectedStatus(Int)
}
