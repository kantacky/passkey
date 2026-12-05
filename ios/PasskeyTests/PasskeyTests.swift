import Foundation
import Testing

@testable import Passkey

struct ModelTests {
    @Test func base64URLRoundTrip() throws {
        let bytes = Data([0, 1, 2, 250, 251, 252, 253, 254, 255])
        let encoded = bytes.base64URLEncodedString
        #expect(!encoded.contains("+"))
        #expect(!encoded.contains("/"))
        #expect(!encoded.contains("="))
        #expect(Data(base64URLEncoded: encoded) == bytes)
    }

    @Test func base64URLAcceptsPaddedInput() throws {
        #expect(Data(base64URLEncoded: "AAEC") == Data([0, 1, 2]))
        #expect(Data(base64URLEncoded: "AAEC+///") == Data([0, 1, 2, 251, 255, 255]))
    }
}
