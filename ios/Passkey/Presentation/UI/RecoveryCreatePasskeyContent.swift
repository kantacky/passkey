import SwiftUI

struct RecoveryCreatePasskeyContent: View {
    let isCompleted: Bool
    let existingPasskeys: [PasskeyCredential]
    let isWorking: Bool
    let errorMessage: String?
    let send: (RecoveryCreatePasskeyViewModel.Action) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("アカウント回復を完了するには、新しいパスキーの作成が必要です。作成すると他のセッションはすべてサインアウトされます。")
                    .foregroundStyle(.secondary)
                if isCompleted {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("アカウント回復が完了しました")
                            .font(.title2.bold())
                        Text("紛失した端末のパスキーは削除してください。回復直後は削除できない場合があります。")
                            .foregroundStyle(.secondary)
                        ForEach(existingPasskeys) { passkey in
                            Label(passkey.name ?? "パスキー", systemImage: "key.fill")
                        }
                        Button("続ける") { send(.continueButtonTapped) }
                            .buttonStyle(.primary)
                            .accessibilityIdentifier("recoveryCreatePasskey.continueButton")
                    }
                } else {
                    Button {
                        send(.createPasskeyButtonTapped)
                    } label: {
                        HStack {
                            if isWorking { ProgressView() }
                            Text("パスキーを作成")
                        }
                    }
                    .buttonStyle(.primary)
                    .disabled(isWorking)
                    .accessibilityIdentifier("recoveryCreatePasskey.createPasskeyButton")
                }
                if let errorMessage {
                    ErrorMessageText(message: errorMessage)
                }
            }
            .padding()
        }
        .navigationTitle("新しいパスキーを作成")
    }
}

#Preview("作成前") {
    NavigationStack {
        RecoveryCreatePasskeyContent(
            isCompleted: false, existingPasskeys: [], isWorking: false, errorMessage: nil,
            send: { _ in })
    }
}

#Preview("完了") {
    NavigationStack {
        RecoveryCreatePasskeyContent(
            isCompleted: true, existingPasskeys: PreviewData.passkeys, isWorking: false,
            errorMessage: nil, send: { _ in })
    }
}
