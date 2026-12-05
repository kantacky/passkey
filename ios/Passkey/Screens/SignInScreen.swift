import AuthenticationServices
import SwiftUI

struct SignInScreen: View {
    @State var model: SignInViewModel
    let onSignedIn: (SessionResponse) async -> Void

    init(model: SignInViewModel, onSignedIn: @escaping (SessionResponse) async -> Void) {
        _model = State(initialValue: model)
        self.onSignedIn = onSignedIn
    }

    var body: some View {
        VStack(spacing: 24) {
            Button {
                Task {
                    if let session = await model.modalSignInButtonTapped() {
                        await onSignedIn(session)
                    }
                }
            } label: {
                HStack {
                    if model.isModalWorking { ProgressView() }
                    Label("パスキーでサインイン", systemImage: "key.fill")
                }
                .padding(8)
            }
            .buttonStyle(.glassProminent)
            .buttonSizing(.flexible)
            .disabled(model.isModalWorking)

            if let errorMessage = model.errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .accessibilityAddTraits(.updatesFrequently)
            }

            HStack(spacing: 12) {
                NavigationLink("サインアップ") {
                    SignUpScreen(
                        model: SignUpViewModel(
                            api: model.api,
                            passkeyService: model.passkeyService,
                            sessionStore: model.sessionStore
                        ),
                        onSignedIn: onSignedIn
                    )
                }
                NavigationLink("アカウントを回復") {
                    RecoveryScreen(
                        model: RecoveryViewModel(
                            api: model.api,
                            sessionStore: model.sessionStore
                        ),
                        onRecoverySession: onSignedIn
                    )
                }
            }

            Link(
                "パスキーについて",
                destination: URL(
                    string: "https://passkeys.dev/docs/intro/what-are-passkeys/"
                )!
            )
            .font(.footnote)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .navigationTitle("サインイン")
        .onAppear { model.appeared() }
        .onDisappear { model.disappeared() }
    }
}

#Preview {
    NavigationStack {
        SignInScreen(
            model: SignInViewModel(
                api: PreviewAPIClient(),
                passkeyService: PreviewPasskeyService(),
                signalService: PreviewCredentialSignalService(),
                sessionStore: PreviewSessionStore()
            ),
            onSignedIn: { _ in
            }
        )
    }
}
