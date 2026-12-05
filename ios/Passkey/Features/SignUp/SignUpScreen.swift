import AuthenticationServices
import SwiftUI

struct SignUpScreen: View {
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
                    SignUpEmailStepView(model: model)
                case .verify:
                    SignUpVerifyStepView(model: model)
                case .createPasskey:
                    SignUpCreatePasskeyStepView(model: model, onSignedIn: onSignedIn)
                }
            }
            .padding()
        }
        .navigationTitle("サインアップ")
    }
}

#Preview {
    NavigationStack {
        SignUpScreen(
            model: SignUpViewModel(
                api: PreviewAPIClient(),
                passkeyService: PreviewPasskeyService(),
                sessionStore: PreviewSessionStore()
            ),
            onSignedIn: { _ in
            }
        )
    }
}
