import Foundation

/// 進行中のメールアドレス確認フロー
nonisolated struct EmailVerificationFlow: Sendable, Equatable {
    let id: UUID
    let secret: String
    let expiresAt: Date
}
