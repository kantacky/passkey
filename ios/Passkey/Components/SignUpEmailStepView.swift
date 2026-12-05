import SwiftUI

struct SignUpEmailStepView: View {
    @Bindable var model: SignUpViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("メールアドレス", text: Bindable(model).email)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.emailAddress)
                .textFieldStyle(.filled)
            Button {
                Task { await model.startButtonTapped() }
            } label: {
                HStack {
                    if model.isWorking { ProgressView() }
                    Label("確認メールを送信", systemImage: "paperplane.fill")
                }
            }
            .buttonStyle(.primary)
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
        SignUpEmailStepView(
            model: SignUpViewModel(
                api: PreviewAPIClient(),
                passkeyService: PreviewPasskeyService(),
                sessionStore: PreviewSessionStore()
            )
        )
        .padding()
    }
}
