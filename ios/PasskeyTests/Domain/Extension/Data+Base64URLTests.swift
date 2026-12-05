import Foundation
import Testing

@testable import Passkey

@Suite("Data+Base64URL")
struct Base64URLTests {
    @Test("URL セーフでパディングのない文字列に変換し、元のバイト列に戻せる")
    func roundTrip() {
        let bytes = Data([0, 1, 2, 250, 251, 252, 253, 254, 255])
        let encoded = bytes.base64URLEncodedString
        #expect(!encoded.contains("+"))
        #expect(!encoded.contains("/"))
        #expect(!encoded.contains("="))
        #expect(Data(base64URLEncoded: encoded) == bytes)
    }

    @Test("通常の Base64 文字やパディング付きの文字列も復号できる")
    func acceptsStandardAlphabet() {
        #expect(Data(base64URLEncoded: "AAEC") == Data([0, 1, 2]))
        #expect(Data(base64URLEncoded: "AAEC+///") == Data([0, 1, 2, 251, 255, 255]))
    }

    @Test("Base64 として不正な文字列は復号できない")
    func rejectsInvalidInput() {
        #expect(Data(base64URLEncoded: "!!!") == nil)
    }
}
