#if DEBUG
    import Foundation

    /// #Preview 用の固定データ。スナップショットの差分が出ないよう日時を固定する。
    enum PreviewData {
        static let now = Date(timeIntervalSince1970: 1_780_000_000)

        static let user = User(
            id: UUID(uuidString: "5F2E0451-0000-0000-0000-000000000000")!,
            email: "user@example.com",
            userHandle: "dXNlci1oYW5kbGU",
            kind: .normal,
            recoveredAt: nil
        )

        static let passkeys = [
            PasskeyCredential(
                id: "credential-1",
                name: "iPhone",
                providerName: "iCloud キーチェーン",
                customName: nil,
                iconLight: nil,
                iconDark: nil,
                transports: ["internal", "hybrid"],
                backupEligible: true,
                backupState: true,
                alg: -7,
                createdAt: now.addingTimeInterval(-86_400 * 30),
                lastUsedAt: now.addingTimeInterval(-3_600)
            ),
            PasskeyCredential(
                id: "credential-2",
                name: nil,
                providerName: "セキュリティキー",
                customName: nil,
                iconLight: nil,
                iconDark: nil,
                transports: ["usb"],
                backupEligible: false,
                backupState: false,
                alg: -7,
                createdAt: now.addingTimeInterval(-86_400 * 7),
                lastUsedAt: nil
            ),
        ]

        static let sessions = [
            UserSession(
                id: UUID(uuidString: "5F2E0451-0000-0000-0000-000000000001")!,
                deviceLabel: "iPhone",
                createdAt: now.addingTimeInterval(-86_400),
                lastSeenAt: now,
                current: true
            ),
            UserSession(
                id: UUID(uuidString: "5F2E0451-0000-0000-0000-000000000002")!,
                deviceLabel: "Mac (Safari)",
                createdAt: now.addingTimeInterval(-86_400 * 10),
                lastSeenAt: now.addingTimeInterval(-7_200),
                current: false
            ),
        ]
    }
#endif
