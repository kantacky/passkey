import SwiftUI

struct RecoveryContent: View {
    let step: RecoveryViewModel.Step
    let email: String
    let code: String
    let flowExpiresAt: Date?
    let isWorking: Bool
    let errorMessage: String?
    let send: (RecoveryViewModel.Action) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                switch step {
                case .email:
                    emailStep
                case .verify:
                    VerificationCodeSection(
                        code: code,
                        isWorking: isWorking,
                        errorMessage: errorMessage,
                        expiresAt: flowExpiresAt,
                        onCodeChange: { send(.codeChanged($0)) },
                        onVerify: { send(.verifyButtonTapped) },
                        onResend: { send(.resendButtonTapped) }
                    )
                    Button("最初からやり直す") { send(.startOverButtonTapped) }
                        .accessibilityIdentifier("recovery.startOverButton")
                }
            }
            .padding()
        }
        .navigationTitle("アカウント回復")
    }

    private var emailStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("メールアドレスの所有を確認した後、新しいパスキーの作成が必要です。回復セッションは 15 分間有効です。")
                .foregroundStyle(.secondary)
            TextField("メールアドレス", text: Binding(get: { email }, set: { send(.emailChanged($0)) }))
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.emailAddress)
                .textFieldStyle(.filled)
                .accessibilityIdentifier("recovery.emailTextField")
            Button {
                send(.sendButtonTapped)
            } label: {
                HStack {
                    if isWorking { ProgressView() }
                    Text("回復メールを送信")
                }
            }
            .buttonStyle(.primary)
            .disabled(isWorking || email.isEmpty)
            .accessibilityIdentifier("recovery.sendButton")
            if let errorMessage {
                ErrorMessageText(message: errorMessage)
            }
        }
    }
}

#Preview("メールアドレス") {
    NavigationStack {
        RecoveryContent(
            step: .email, email: "", code: "", flowExpiresAt: nil, isWorking: false,
            errorMessage: nil, send: { _ in })
    }
}

#Preview("コード") {
    NavigationStack {
        RecoveryContent(
            step: .verify, email: "user@example.com", code: "", flowExpiresAt: nil,
            isWorking: false, errorMessage: nil, send: { _ in })
    }
}
