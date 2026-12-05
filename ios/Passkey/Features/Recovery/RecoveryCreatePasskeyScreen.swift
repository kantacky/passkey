import AuthenticationServices
import SwiftUI

struct RecoveryCreatePasskeyScreen: View {
    @State var model: RecoveryCreatePasskeyViewModel
    let onCompleted: (SessionResponse) async -> Void

    init(
        model: RecoveryCreatePasskeyViewModel,
        onCompleted: @escaping (SessionResponse) async -> Void
    ) {
        _model = State(initialValue: model)
        self.onCompleted = onCompleted
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("アカウント回復を完了するには、新しいパスキーの作成が必要です。作成すると他のセッションはすべてサインアウトされます。")
                    .foregroundStyle(.secondary)
                if model.completedSession == nil {
                    Button {
                        Task { await model.createPasskeyButtonTapped() }
                    } label: {
                        HStack {
                            if model.isWorking { ProgressView() }
                            Text("パスキーを作成")
                        }
                    }
                    .buttonStyle(.primary)
                    .disabled(model.isWorking)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("アカウント回復が完了しました")
                            .font(.title2.bold())
                        Text("紛失した端末のパスキーは削除してください。回復直後は削除できない場合があります。")
                            .foregroundStyle(.secondary)
                        ForEach(model.existingPasskeys) { passkey in
                            Label(passkey.name ?? "パスキー", systemImage: "key.fill")
                        }
                        Button("続ける") {
                            Task {
                                if let session = model.completedSession {
                                    await onCompleted(session)
                                }
                            }
                        }
                        .buttonStyle(.primary)
                    }
                }
                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .padding()
        }
        .navigationTitle("新しいパスキーを作成")
    }
}

#Preview {
    NavigationStack {
        RecoveryCreatePasskeyScreen(
            model: RecoveryCreatePasskeyViewModel(
                api: PreviewAPIClient(), passkeyService: PreviewPasskeyService(),
                sessionStore: PreviewSessionStore()),
            onCompleted: { _ in }
        )
    }
}
