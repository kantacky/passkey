import Foundation
import PasskeyClient

// 生成された API の型と、アプリのドメイン型の相互変換

nonisolated extension Components.Schemas.VerificationPurpose {
    init(_ purpose: VerificationPurpose) {
        switch purpose {
        case .signup: self = .signup
        case .recovery: self = .recovery
        case .emailChange: self = .emailChange
        case .reauthentication: self = .reauthentication
        }
    }
}

nonisolated extension VerificationStatus {
    init(_ status: Components.Schemas.FlowStatus) {
        switch status {
        case .pending: self = .pending
        case .verified: self = .verified
        case .consumed: self = .consumed
        case .expired: self = .expired
        }
    }
}

nonisolated extension CredentialDescriptor {
    init(_ descriptor: Components.Schemas.CredentialDescriptor) {
        self.init(type: descriptor._type, id: descriptor.id, transports: descriptor.transports)
    }
}

nonisolated extension RegistrationOptions {
    init(_ options: Components.Schemas.RegistrationOptionsResponse) {
        self.init(
            challenge: options.challenge,
            rp: RelyingParty(id: options.rp.id, name: options.rp.name),
            user: WebAuthnUser(
                id: options.user.id, name: options.user.name,
                displayName: options.user.displayName),
            pubKeyCredParams: options.pubKeyCredParams.map {
                PublicKeyCredentialParameters(type: $0._type, alg: $0.alg)
            },
            excludeCredentials: options.excludeCredentials.map(CredentialDescriptor.init)
        )
    }
}

nonisolated extension AuthenticationOptions {
    init(_ options: Components.Schemas.AuthenticationOptionsResponse) {
        self.init(
            challenge: options.challenge,
            rpId: options.rpId,
            allowCredentials: options.allowCredentials?.map(CredentialDescriptor.init),
            userVerification: options.userVerification
        )
    }
}

nonisolated extension Components.Schemas.RegistrationCredential {
    init(_ request: RegistrationFinishRequest) {
        self.init(
            id: request.id,
            _type: request.type,
            rawId: request.rawId,
            response: .init(
                clientDataJSON: request.response.clientDataJSON,
                attestationObject: request.response.attestationObject,
                transports: request.response.transports
            )
        )
    }
}

nonisolated extension Components.Schemas.AuthenticationCredential {
    init(_ request: AssertionFinishRequest) {
        self.init(
            id: request.id,
            _type: request.type,
            rawId: request.rawId,
            response: .init(
                clientDataJSON: request.response.clientDataJSON,
                authenticatorData: request.response.authenticatorData,
                signature: request.response.signature,
                userHandle: request.response.userHandle
            )
        )
    }
}

nonisolated extension User {
    init(_ me: Components.Schemas.MeResponse) throws {
        guard let id = UUID(uuidString: me.id) else { throw APIError.invalidResponse }
        self.init(
            id: id,
            email: me.email,
            userHandle: me.userHandle,
            kind: me.kind == .recovery ? .recovery : .normal
        )
    }
}

nonisolated extension PasskeyCredential {
    init(_ passkey: Components.Schemas.Passkey) {
        self.init(
            id: passkey.id,
            name: passkey.name,
            providerName: passkey.providerName,
            customName: passkey.customName,
            iconLight: passkey.iconLight,
            iconDark: passkey.iconDark,
            transports: passkey.transports,
            backupEligible: passkey.backupEligible,
            backupState: passkey.backupState,
            alg: passkey.alg,
            createdAt: passkey.createdAt,
            lastUsedAt: passkey.lastUsedAt
        )
    }
}

nonisolated extension UserSession {
    init(_ session: Components.Schemas.SessionInfo) throws {
        guard let id = UUID(uuidString: session.id) else { throw APIError.invalidResponse }
        self.init(
            id: id,
            deviceLabel: session.deviceLabel,
            createdAt: session.createdAt,
            lastSeenAt: session.lastSeenAt,
            current: session.isCurrent
        )
    }
}
