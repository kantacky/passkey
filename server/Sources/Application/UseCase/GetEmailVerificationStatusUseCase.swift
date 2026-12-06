public import Domain
public import Foundation

/// 確認フローの状態を返す。フローを始めた端末（シークレットを持つ端末）だけが見られる
public struct GetEmailVerificationStatusUseCase: Sendable {
  let repository: any AuthRepository
  let now: @Sendable () -> Date

  public func execute(id: UUID, secret: String) async throws -> FlowStatus {
    guard let flow = try await repository.emailVerification(id: id) else {
      throw AuthError.notFound
    }
    guard flow.secretHash == SecurityUtils.sha256(secret) else { throw AuthError.deviceMismatch }
    return flow.status(at: now())
  }
}
