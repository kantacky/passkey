import AuthenticationServices
import SwiftUI

struct SignInView: View {
    @State var model: SignInViewModel
    let onSignedIn: (SessionResponse) async -> Void

    init(model: SignInViewModel, onSignedIn: @escaping (SessionResponse) async -> Void) {
        _model = State(initialValue: model)
        self.onSignedIn = onSignedIn
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("パスキーでサインイン")
                        .font(.largeTitle.bold())
                    Text("メールアドレス欄から保存済みのパスキーを選ぶか、ボタンからサインインできます。")
                        .foregroundStyle(.secondary)
                }

                TextField("メールアドレス", text: Bindable(model).email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textContentType(.username)
                    .textFieldStyle(.roundedBorder)

                Button {
                    Task {
                        if let session = await model.modalSignInButtonTapped() {
                            await onSignedIn(session)
                        }
                    }
                } label: {
                    HStack {
                        if model.isModalWorking { ProgressView() }
                        Text("パスキーでサインイン")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isModalWorking)

                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .accessibilityAddTraits(.updatesFrequently)
                }

                VStack(spacing: 12) {
                    NavigationLink("はじめて利用する") {
                        SignUpView(
                            model: SignUpViewModel(
                                api: model.api,
                                passkeyService: model.passkeyService,
                                sessionStore: model.sessionStore
                            ),
                            onSignedIn: onSignedIn
                        )
                    }
                    NavigationLink("パスキーを使えない場合（アカウント回復）") {
                        RecoveryView(
                            model: RecoveryViewModel(
                                api: model.api,
                                sessionStore: model.sessionStore
                            ),
                            onRecoverySession: onSignedIn
                        )
                    }
                }
                .frame(maxWidth: .infinity)

                Link(
                    "パスキーについてのヘルプ",
                    destination: URL(string: "https://passkeys.dev/docs/intro/what-are-passkeys/")!
                )
                .font(.footnote)
            }
            .padding()
        }
        .onAppear { model.appeared() }
        .onDisappear { model.disappeared() }
    }
}

#Preview {
    NavigationStack {
        SignInView(
            model: SignInViewModel(
                api: PreviewAPIClient(), passkeyService: PreviewPasskeyService(),
                signalService: PreviewCredentialSignalService(), sessionStore: PreviewSessionStore()
            ), onSignedIn: { _ in })
    }
}
