import SwiftUI

struct SignUpCreatePasskeyStepView: View {
    let model: SignUpViewModel
    let onSignedIn: (SessionResponse) async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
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
        SignUpCreatePasskeyStepView(
            model: SignUpViewModel(
                api: PreviewAPIClient(),
                passkeyService: PreviewPasskeyService(),
                sessionStore: PreviewSessionStore()
            ),
            onSignedIn: { _ in }
        )
        .padding()
    }
}
