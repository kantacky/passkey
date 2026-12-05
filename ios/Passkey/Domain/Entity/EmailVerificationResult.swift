import Foundation

/// メールアドレス確認の結果
nonisolated struct EmailVerificationResult: Sendable, Equatable {
    let sessionToken: String?
    let email: String?
}
