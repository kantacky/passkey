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
                .padding()
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(.secondary.opacity(0.1))
                )
            Button {
                Task { await model.startButtonTapped() }
            } label: {
                HStack {
                    if model.isWorking { ProgressView() }
                    Label("確認メールを送信", systemImage: "paperplane.fill")
                }
                .padding(8)
            }
            .buttonStyle(.borderedProminent)
            .buttonSizing(.flexible)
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
