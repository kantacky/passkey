import SwiftUI

struct AccountContent: View {
    let currentEmail: String
    let newEmail: String
    let code: String
    let emailChangeStep: AccountViewModel.EmailChangeStep
    let showsDeleteConfirmation: Bool
    let isWorking: Bool
    let errorMessage: String?
    let noticeMessage: String?
    let send: (AccountViewModel.Action) -> Void

    var body: some View {
        NavigationStack {
            List {
                emailSection

                Section {
                    Button("サインアウト", role: .destructive) { send(.signOutButtonTapped) }
                        .accessibilityIdentifier("account.signOutButton")
                }

                Section {
                    Button("アカウントを削除", role: .destructive) {
                        send(.deleteAccountButtonTapped)
                    }
                    .accessibilityIdentifier("account.deleteAccountButton")
                } footer: {
                    Text("すべてのパスキー、セッション、アカウントデータが削除されます。この操作は取り消せません。")
                }

                if let noticeMessage {
                    Section {
                        Text(noticeMessage)
                            .foregroundStyle(.secondary)
                    }
                }
                if let errorMessage {
                    Section {
                        ErrorMessageText(message: errorMessage)
                    }
                }
            }
            .navigationTitle("アカウント")
            .alert(
                "アカウントを削除しますか？",
                isPresented: Binding(
                    get: { showsDeleteConfirmation },
                    // 閉じる操作はボタンが送る。ここで取り消すとボタンより先に状態が消える
                    set: { _ in }
                )
            ) {
                Button("キャンセル", role: .cancel) { send(.deleteCancelled) }
                Button("アカウントを削除", role: .destructive) { send(.deleteConfirmed) }
            } message: {
                Text("続行するには、現在のメールアドレスに届く確認コードで本人確認します。")
            }
        }
    }

    private var emailSection: some View {
        Section {
            LabeledContent("メールアドレス", value: currentEmail)
            if emailChangeStep == .verifying {
                TextField("6 桁コード", text: Binding(get: { code }, set: { send(.codeChanged($0)) }))
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .accessibilityIdentifier("account.codeTextField")
                Button("メールアドレスを変更") { send(.changeEmailButtonTapped) }
                    .disabled(isWorking || code.count != 6)
                    .accessibilityIdentifier("account.changeEmailButton")
            } else {
                TextField(
                    "新しいメールアドレス",
                    text: Binding(get: { newEmail }, set: { send(.newEmailChanged($0)) })
                )
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.emailAddress)
                .accessibilityIdentifier("account.newEmailTextField")
                Button("確認メールを送信") { send(.sendButtonTapped) }
                    .disabled(isWorking || newEmail.isEmpty)
                    .accessibilityIdentifier("account.sendButton")
            }
        } header: {
            Text("メールアドレス")
        } footer: {
            if emailChangeStep == .verifying {
                Text("新しいメールアドレスに届いた 6 桁コードを入力してください。コードの有効期限は 10 分です。")
            }
        }
    }
}

#Preview {
    AccountContent(
        currentEmail: PreviewData.user.email, newEmail: "", code: "",
        emailChangeStep: .inactive, showsDeleteConfirmation: false,
        isWorking: false, errorMessage: nil, noticeMessage: nil, send: { _ in })
}

#Preview("コード入力") {
    AccountContent(
        currentEmail: PreviewData.user.email, newEmail: "new@example.com", code: "",
        emailChangeStep: .verifying, showsDeleteConfirmation: false,
        isWorking: false, errorMessage: nil, noticeMessage: nil, send: { _ in })
}
