import Foundation
import Testing

@testable import Passkey

@Suite("VerifyEmailRequest")
struct VerifyEmailRequestTests {
    @Test("リンクのトークンで確認するリクエストはコードを持たない")
    func token() {
        #expect(VerifyEmailRequest.token("abc") == VerifyEmailRequest(token: "abc", code: nil))
    }

    @Test("6 桁コードで確認するリクエストはトークンを持たない")
    func code() {
        #expect(VerifyEmailRequest.code("123456") == VerifyEmailRequest(token: nil, code: "123456"))
    }
}
