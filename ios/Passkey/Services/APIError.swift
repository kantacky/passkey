import Foundation
import UIKit

enum APIError: Error, Equatable, LocalizedError {
    case invalidResponse
    case invalidBase64URL
    case httpStatus(Int, code: String?, message: String?, retryAfter: Int?)
    case missingSessionToken

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "サーバーからの応答を解釈できませんでした"
        case .invalidBase64URL:
            "サーバーからのデータを解釈できませんでした"
        case .httpStatus(_, _, let message, _):
            message ?? "サーバーでエラーが発生しました"
        case .missingSessionToken:
            "サインイン情報が見つかりません"
        }
    }

    var errorCode: String? {
        guard case .httpStatus(_, let code, _, _) = self else { return nil }
        return code
    }

    var isReauthenticationRequired: Bool {
        errorCode == "reauthentication_required"
    }

    var isUnauthenticated: Bool {
        errorCode == "unauthenticated"
    }
}
