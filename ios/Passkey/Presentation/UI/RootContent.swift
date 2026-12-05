import SwiftUI

struct RootContent: View {
    let state: RootViewModel.State
    let emailLinkMessage: String?
    let send: (RootViewModel.Action) -> Void

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .unauthenticated:
                NavigationStack {
                    SignInScreen(onSignedIn: { send(.signedIn) })
                }
            case .authenticated(let user):
                if user.kind == .recovery {
                    NavigationStack {
                        RecoveryCreatePasskeyScreen(onCompleted: { send(.signedIn) })
                    }
                } else {
                    MainTabContent(user: user, onSignedOut: { send(.signedOut) })
                }
            }
        }
        .alert(
            "メールのリンク",
            isPresented: Binding(
                get: { emailLinkMessage != nil },
                set: { if !$0 { send(.emailLinkAlertDismissed) } }
            )
        ) {
            Button("OK") { send(.emailLinkAlertDismissed) }
        } message: {
            Text(emailLinkMessage ?? "")
        }
    }
}

#Preview("読み込み中") {
    RootContent(state: .loading, emailLinkMessage: nil, send: { _ in })
}

#Preview("メールのリンク") {
    RootContent(
        state: .loading,
        emailLinkMessage: "登録を始めた画面で、メールに記載の 6 桁コードを入力してください。",
        send: { _ in }
    )
}
