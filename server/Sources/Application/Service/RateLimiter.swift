import Domain
import Foundation

/// 1 時間の固定ウィンドウで回数を数える
struct RateLimiter: Sendable {
  let repository: any AuthRepository

  /// 数えた後の回数を返す
  func hit(_ key: String, at date: Date) async throws -> Int {
    try await repository.incrementRateLimit(
      key: key, windowStart: SecurityUtils.hourWindowStart(for: date))
  }

  /// ウィンドウが切り替わるまでの秒数を付けた `rate_limited`
  static func rateLimited(at date: Date) -> AuthError {
    let windowStart = SecurityUtils.hourWindowStart(for: date)
    let retryAfter = max(1, 3600 - Int(date.timeIntervalSince(windowStart)))
    return AuthError(
      statusCode: 429, code: AuthError.rateLimited.code, message: AuthError.rateLimited.message,
      retryAfter: retryAfter)
  }
}
