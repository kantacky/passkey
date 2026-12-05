import SwiftUI

/// 現在のメールアドレスに届くコードで本人確認するシート
struct ReauthenticationSheet: View {
    let isCodeSent: Bool
    let code: String
    let isWorking: Bool
    let errorMessage: String?
    let send: (ReauthenticationViewModel.Action) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if isCodeSent {
                        TextField(
                            "6 桁コード", text: Binding(get: { code }, set: { send(.codeChanged($0)) })
                        )
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .accessibilityIdentifier("reauthentication.codeTextField")
                        Button("確認") { send(.verifyButtonTapped) }
                            .disabled(isWorking || code.count != 6)
                            .accessibilityIdentifier("reauthentication.verifyButton")
                    } else {
                        Button("確認コードを送信") { send(.sendCodeButtonTapped) }
                            .disabled(isWorking)
                            .accessibilityIdentifier("reauthentication.sendCodeButton")
                    }
                } footer: {
                    Text(
                        isCodeSent
                            ? "現在のメールアドレスに届いた 6 桁コードを入力してください。コードの有効期限は 10 分です。"
                            : "続行するには本人確認が必要です。現在のメールアドレスに確認コードを送信します。")
                }
                if let errorMessage {
                    Section {
                        ErrorMessageText(message: errorMessage)
                    }
                }
            }
            .navigationTitle("本人確認")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { send(.cancelled) }
                }
            }
        }
    }
}

extension View {
    /// 本人確認を求められたときにシートを出す
    func reauthenticationSheet(_ viewModel: ReauthenticationViewModel) -> some View {
        sheet(
            isPresented: Binding(
                get: { viewModel.isPresented },
                set: { if !$0 { viewModel.send(.cancelled) } }
            )
        ) {
            ReauthenticationSheet(
                isCodeSent: viewModel.isCodeSent,
                code: viewModel.code,
                isWorking: viewModel.isWorking,
                errorMessage: viewModel.errorMessage,
                send: { viewModel.send($0) }
            )
        }
    }
}

#Preview("送信前") {
    ReauthenticationSheet(isCodeSent: false, code: "", isWorking: false, errorMessage: nil, send: { _ in })
}

#Preview("コード入力") {
    ReauthenticationSheet(isCodeSent: true, code: "", isWorking: false, errorMessage: nil, send: { _ in })
}
