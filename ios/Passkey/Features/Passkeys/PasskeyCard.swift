import AuthenticationServices
import SwiftUI

struct PasskeyCard: View {
    let passkey: PasskeyCredential
    let isOnlyPasskey: Bool
    let renameTapped: () -> Void
    let deleteTapped: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                PasskeyIcon(passkey: passkey)
                VStack(alignment: .leading) {
                    Text(passkey.name ?? defaultName)
                        .font(.headline)
                    HStack {
                        Text(passkey.providerName ?? "パスキー")
                        Text(
                            passkey.backupState || passkey.backupEligible
                                ? "同期可能" : "この端末またはセキュリティキーのみ")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            if let algorithmName = passkey.algorithmName {
                LabeledContent("アルゴリズム", value: algorithmName)
            }
            LabeledContent("作成日時", value: passkey.createdAt, format: .dateTime)
            if let lastUsedAt = passkey.lastUsedAt {
                LabeledContent("最終使用", value: lastUsedAt, format: .dateTime)
            } else {
                LabeledContent("最終使用", value: "未使用")
            }
            if isOnlyPasskey {
                Text("別のパスキーを追加してから削除してください")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isOnlyPasskey {
                Button("削除", systemImage: "trash", role: .destructive, action: deleteTapped)
            }
            Button("名前を変更", systemImage: "pencil", action: renameTapped)
                .tint(.blue)
        }
    }

    private var defaultName: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return "パスキー（\(formatter.string(from: passkey.createdAt))）"
    }
}

#Preview {
    List {
        PasskeyCard(
            passkey: PasskeyCredential.previews[0],
            isOnlyPasskey: false,
            renameTapped: {},
            deleteTapped: {}
        )
        PasskeyCard(
            passkey: PasskeyCredential.previews[1],
            isOnlyPasskey: true,
            renameTapped: {},
            deleteTapped: {}
        )
    }
}
