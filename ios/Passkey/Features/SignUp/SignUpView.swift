import AuthenticationServices
import SwiftUI

struct SignUpView: View {
    @State var model: SignUpViewModel
    let onSignedIn: (SessionResponse) async -> Void

    init(model: SignUpViewModel, onSignedIn: @escaping (SessionResponse) async -> Void) {
        _model = State(initialValue: model)
        self.onSignedIn = onSignedIn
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
                        verifyButtonTapped: model.verifyButtonTapped,
                        resendButtonTapped: model.startButtonTapped
                    )
                    .task { await model.pollVerificationStatus() }
                    Button("最初からやり直す", action: model.startOverButtonTapped)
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
            Text("アカウントを作成")
                .font(.largeTitle.bold())
            Text("メールアドレスの所有を確認してから、パスキーを作成します。")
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
                    Text("確認メールを送信")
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

    private var createPasskeyStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("パスキーを作成")
                .font(.largeTitle.bold())
            Text(
                "パスキーは、顔・指紋・画面ロックを使ってサインインするためのデジタルの鍵です。iCloud キーチェーンや Google パスワードマネージャーなどのパスワード管理に保存され、同じアカウントの他の端末でも使えます。"
            )
            .foregroundStyle(.secondary)
            Button {
                Task {
                    if let session = await model.createPasskeyButtonTapped() {
                        await onSignedIn(session)
                    }
                }
            } label: {
                HStack {
                    if model.isWorking { ProgressView() }
                    Text("パスキーを作成")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isWorking)
            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            if model.created {
                Text("パスキーを作成しました。次回からこのパスキーでサインインできます。")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    NavigationStack {
        SignUpView(
            model: SignUpViewModel(
                api: PreviewAPIClient(), passkeyService: PreviewPasskeyService(),
                sessionStore: PreviewSessionStore()), onSignedIn: { _ in })
    }
}
