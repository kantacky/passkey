import Foundation
import Testing

@testable import Passkey

@Suite("APIError")
struct APIErrorTests {
    @Test("HTTP エラーからサーバーのエラーコードを取り出せる")
    func errorCodeFromHTTPStatus() {
        let error = APIError.httpStatus(400, code: "invalid_code", message: nil, retryAfter: nil)
        #expect(error.errorCode == "invalid_code")
    }

    @Test("HTTP エラー以外はエラーコードを持たない", arguments: [
        APIError.invalidResponse, .invalidBase64URL, .missingSessionToken,
    ])
    func noErrorCode(error: APIError) {
        #expect(error.errorCode == nil)
    }

    @Test("reauthentication_required のときだけ再認証が必要と判定する")
    func reauthenticationRequired() {
        #expect(
            APIError.httpStatus(403, code: "reauthentication_required", message: nil, retryAfter: nil)
                .isReauthenticationRequired)
        #expect(
            !APIError.httpStatus(403, code: "forbidden", message: nil, retryAfter: nil)
                .isReauthenticationRequired)
    }

    @Test("unauthenticated のときだけセッション切れと判定する")
    func unauthenticated() {
        #expect(
            APIError.httpStatus(401, code: "unauthenticated", message: nil, retryAfter: nil)
                .isUnauthenticated)
        #expect(!APIError.invalidResponse.isUnauthenticated)
    }

    @Test("サーバーのメッセージがあればそれを表示文言にする")
    func descriptionUsesServerMessage() {
        let error = APIError.httpStatus(400, code: nil, message: "入力が不正です", retryAfter: nil)
        #expect(error.errorDescription == "入力が不正です")
    }

    @Test("サーバーのメッセージがなければ汎用の文言にする")
    func descriptionFallback() {
        let error = APIError.httpStatus(500, code: nil, message: nil, retryAfter: nil)
        #expect(error.errorDescription == "サーバーでエラーが発生しました")
        #expect(APIError.missingSessionToken.errorDescription == "サインイン情報が見つかりません")
    }
}
