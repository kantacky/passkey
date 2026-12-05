import SwiftUI

struct VerificationCodeSection: View {
    let code: String
    let isWorking: Bool
    let errorMessage: String?
    let expiresAt: Date?
    let onCodeChange: (String) -> Void
    let onVerify: () -> Void
    let onResend: () -> Void

    @FocusState private var codeFieldIsFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("メールを確認")
                .font(.title2.bold())
            Text("メールに記載された 6 桁コードを入力してください。コードの有効期限は 10 分です。同じ端末でリンクを開いた場合は自動で次へ進みます。")
                .foregroundStyle(.secondary)
            if let expiresAt {
                HStack {
                    Text("残り時間")
                    Text(expiresAt, style: .timer)
                        .monospacedDigit()
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            TextField("6 桁コード", text: Binding(get: { code }, set: onCodeChange))
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .textFieldStyle(.filled)
                .font(.title3.monospacedDigit())
                .accessibilityLabel("6 桁コード")
                .accessibilityIdentifier("verification.codeTextField")
                .focused($codeFieldIsFocused)
            Button(action: onVerify) {
                HStack {
                    if isWorking { ProgressView() }
                    Text("確認する")
                }
            }
            .buttonStyle(.primary)
            .disabled(isWorking || code.count != 6)
            .accessibilityIdentifier("verification.verifyButton")
            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            Button("コードを再送", action: onResend)
                .accessibilityIdentifier("verification.resendButton")
        }
        .onChange(of: errorMessage != nil) { _, hasError in
            if hasError { codeFieldIsFocused = true }
        }
    }
}

#Preview {
    VerificationCodeSection(
        code: "",
        isWorking: false,
        errorMessage: nil,
        expiresAt: nil,
        onCodeChange: { _ in },
        onVerify: {},
        onResend: {}
    )
    .padding()
}
