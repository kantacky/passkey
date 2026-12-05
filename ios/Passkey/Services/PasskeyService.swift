import AuthenticationServices
import Foundation
import UIKit

protocol PasskeyService: Sendable {
    func createPasskey(options: RegistrationOptions) async throws -> RegistrationFinishRequest
    func assertPasskey(options: AuthenticationOptions, presentation: AssertionPresentation)
        async throws -> AssertionFinishRequest
    func cancelCurrentRequest()
}
