import SwiftUI

struct SignUpVerifyStepView: View {
    @Bindable var model: SignUpViewModel

    var body: some View {
        VerificationCodeSection(
            code: $model.code,
            isWorking: model.isWorking,
            errorMessage: model.errorMessage,
            expiresAt: model.flowExpiresAt,
            verifyButtonTapped: model.verifyButtonTapped,
            resendButtonTapped: model.startButtonTapped
        )
        .task { await model.pollVerificationStatus() }
        Button("最初からやり直す", action: model.startOverButtonTapped)
    }
}

#Preview {
    NavigationStack {
        SignUpVerifyStepView(
            model: SignUpViewModel(
                api: PreviewAPIClient(),
                passkeyService: PreviewPasskeyService(),
                sessionStore: PreviewSessionStore()
            )
        )
        .padding()
    }
}
