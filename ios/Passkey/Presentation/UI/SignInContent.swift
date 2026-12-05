import SwiftUI

struct SignInContent: View {
    let isSigningIn: Bool
    let errorMessage: String?
    let onSignedIn: () -> Void
    let send: (SignInViewModel.Action) -> Void

    var body: some View {
        VStack(spacing: 24) {
            Button {
                send(.signInButtonTapped)
            } label: {
                HStack {
                    if isSigningIn { ProgressView() }
                    Label("パスキーでサインイン", systemImage: "key.fill")
                }
                .padding(8)
            }
            .buttonStyle(.glassProminent)
            .buttonSizing(.flexible)
            .disabled(isSigningIn)
            .accessibilityIdentifier("signIn.signInButton")

            if let errorMessage {
                ErrorMessageText(message: errorMessage)
                    .font(.footnote)
            }

            HStack(spacing: 12) {
                NavigationLink("サインアップ") {
                    SignUpScreen(onSignedIn: onSignedIn)
                }
                .accessibilityIdentifier("signIn.signUpLink")
                NavigationLink("アカウントを回復") {
                    RecoveryScreen(onSignedIn: onSignedIn)
                }
                .accessibilityIdentifier("signIn.recoveryLink")
            }

            Link(
                "パスキーについて",
                destination: URL(string: "https://passkeys.dev/docs/intro/what-are-passkeys/")!
            )
            .font(.footnote)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .navigationTitle("サインイン")
    }
}

#Preview {
    NavigationStack {
        SignInContent(isSigningIn: false, errorMessage: nil, onSignedIn: {}, send: { _ in })
    }
}

#Preview("エラー") {
    NavigationStack {
        SignInContent(
            isSigningIn: false,
            errorMessage: "サインインできませんでした。もう一度お試しください。",
            onSignedIn: {},
            send: { _ in }
        )
    }
}
