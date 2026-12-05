import SwiftUI

struct SignUpContent: View {
    let step: SignUpViewModel.Step
    let email: String
    let code: String
    let flowExpiresAt: Date?
    let isWorking: Bool
    let errorMessage: String?
    let send: (SignUpViewModel.Action) -> Void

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
                        .accessibilityIdentifier("signUp.startOverButton")
                case .createPasskey:
                    createPasskeyStep
                }
            }
            .padding()
        }
        .navigationTitle("サインアップ")
    }

    private var emailStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("メールアドレス", text: Binding(get: { email }, set: { send(.emailChanged($0)) }))
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.emailAddress)
                .textFieldStyle(.filled)
                .accessibilityIdentifier("signUp.emailTextField")
            Button {
                send(.sendButtonTapped)
            } label: {
                HStack {
                    if isWorking { ProgressView() }
                    Label("確認メールを送信", systemImage: "paperplane.fill")
                }
            }
            .buttonStyle(.primary)
            .disabled(isWorking || email.isEmpty)
            .accessibilityIdentifier("signUp.sendButton")
            if let errorMessage {
                ErrorMessageText(message: errorMessage)
            }
        }
    }

    private var createPasskeyStep: some View {
        VStack(alignment: .leading, spacing: 16) {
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
            .accessibilityIdentifier("signUp.createPasskeyButton")
            if let errorMessage {
                ErrorMessageText(message: errorMessage)
            }
        }
    }
}

#Preview("メールアドレス") {
    NavigationStack {
        SignUpContent(
            step: .email, email: "", code: "", flowExpiresAt: nil, isWorking: false,
            errorMessage: nil, send: { _ in })
    }
}

#Preview("コード") {
    NavigationStack {
        SignUpContent(
            step: .verify, email: "user@example.com", code: "123", flowExpiresAt: nil,
            isWorking: false, errorMessage: "コードが正しくありません", send: { _ in })
    }
}

#Preview("パスキー作成") {
    NavigationStack {
        SignUpContent(
            step: .createPasskey, email: "user@example.com", code: "123456", flowExpiresAt: nil,
            isWorking: false, errorMessage: nil, send: { _ in })
    }
}
