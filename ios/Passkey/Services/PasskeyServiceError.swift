import AuthenticationServices
import Foundation
import UIKit

enum PasskeyServiceError: Error, Equatable {
    case cancelled
    case invalidOptions
    case unexpectedCredential
    case missingAttestationObject
    case passkeyManagerUnavailable
}
