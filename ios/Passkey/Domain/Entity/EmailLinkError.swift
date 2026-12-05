import Foundation

/// メールのリンクから確認を進められない理由
nonisolated enum EmailLinkError: Error, Equatable {
    /// リンクの形式が正しくない
    case malformed
    /// この端末で始めたフローのリンクではない
    case flowMismatch
}
