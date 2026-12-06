public import Foundation
import Synchronization

/// 進めたり戻したりできる時計
public final class TestClock: Sendable {
  public static let epoch = Date(timeIntervalSince1970: 1_800_000_000)

  private let current: Mutex<Date>

  public init(_ date: Date = TestClock.epoch) {
    current = Mutex(date)
  }

  public var now: Date { current.withLock { $0 } }

  public var provider: @Sendable () -> Date { { [self] in now } }

  public func advance(by interval: TimeInterval) {
    current.withLock { $0.addTimeInterval(interval) }
  }

  public func set(_ date: Date) {
    current.withLock { $0 = date }
  }
}
