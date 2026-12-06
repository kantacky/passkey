import DataSource
import Domain
import Foundation
import Logging
import Synchronization
import Testing

@testable import Infrastructure

/// 指定回数だけ失敗してから成功する送信手段
final class FlakyTransport: MailTransport {
  private let state: Mutex<(failuresLeft: Int, attempts: Int, sent: [MailMessage])>

  init(failures: Int) { state = Mutex((failures, 0, [])) }

  var attempts: Int { state.withLock { $0.attempts } }
  var sent: [MailMessage] { state.withLock { $0.sent } }

  func send(_ message: MailMessage) async throws {
    try state.withLock {
      $0.attempts += 1
      if $0.failuresLeft > 0 {
        $0.failuresLeft -= 1
        throw MailTransportError.unexpectedStatus(503)
      }
      $0.sent.append(message)
    }
  }
}

@Suite("MailQueue")
struct MailQueueTests {
  let message = MailMessage(to: "a@example.com", subject: "s", text: "t")

  func queue(_ transport: FlakyTransport) -> MailQueue {
    MailQueue(transport: transport, logger: Logger(label: "test"), retryDelay: { _ in .zero })
  }

  @Test("成功すれば 1 回で終わる")
  func success() async {
    let transport = FlakyTransport(failures: 0)
    #expect(await queue(transport).sendNow(message))
    #expect(transport.attempts == 1)
    #expect(transport.sent == [message])
  }

  @Test("失敗しても 3 回目までに成功すれば届く")
  func retry() async {
    let transport = FlakyTransport(failures: 2)
    #expect(await queue(transport).sendNow(message))
    #expect(transport.attempts == 3)
    #expect(transport.sent == [message])
  }

  @Test("3 回失敗したら諦める")
  func giveUp() async {
    let transport = FlakyTransport(failures: 10)
    #expect(await !queue(transport).sendNow(message))
    #expect(transport.attempts == MailQueue.maximumAttempts)
    #expect(transport.sent.isEmpty)
  }

  @Test("enqueue は待たずに返り、バックグラウンドで送る")
  func enqueue() async throws {
    let transport = FlakyTransport(failures: 1)
    await queue(transport).enqueue(message)
    for _ in 0..<100 where transport.sent.isEmpty {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(transport.sent == [message])
  }
}
