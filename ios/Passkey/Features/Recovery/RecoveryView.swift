import AuthenticationServices
import SwiftUI

struct RecoveryView: View {
    @State var model: RecoveryViewModel
    let onRecoverySession: (SessionResponse) async -> Void

    init(model: RecoveryViewModel, onRecoverySession: @escaping (SessionResponse) async -> Void) {
        _model = State(initialValue: model)
        self.onRecoverySession = onRecoverySession
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                switch model.step {
                case .email:
                    emailStep
                case .verify:
                    VerificationCodeSection(
                        code: Bindable(model).code,
                        isWorking: model.isWorking,
                        errorMessage: model.errorMessage,
                        expiresAt: model.flowExpiresAt,
                        verifyButtonTapped: {
                            guard let session = await model.verifyButtonTapped() else { return }
                            await onRecoverySession(session)
                        },
                        resendButtonTapped: model.startButtonTapped
                    )
                    Button("最初からやり直す", action: model.startOverButtonTapped)
                }
            }
            .padding()
        }
        .navigationTitle("アカウント回復")
    }

    private var emailStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("アカウントを回復")
                .font(.largeTitle.bold())
            Text("メールアドレスの所有を確認した後、新しいパスキーの作成が必要です。回復セッションは 15 分間有効です。")
                .foregroundStyle(.secondary)
            TextField("メールアドレス", text: Bindable(model).email)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.emailAddress)
                .textFieldStyle(.roundedBorder)
            Button {
                Task { await model.startButtonTapped() }
            } label: {
                HStack {
                    if model.isWorking { ProgressView() }
                    Text("回復メールを送信")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isWorking || model.email.isEmpty)
            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
    }
}

#Preview {
    NavigationStack {
        RecoveryView(
            model: RecoveryViewModel(api: PreviewAPIClient(), sessionStore: PreviewSessionStore()),
            onRecoverySession: { _ in })
    }
}
