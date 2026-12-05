import AuthenticationServices
import SwiftUI

struct AccountScreen: View {
    @State var model: AccountViewModel
    let currentEmail: String
    let onSignOut: () async -> Void
    let onAccountDeleted: () async -> Void

    init(
        model: AccountViewModel, currentEmail: String, onSignOut: @escaping () async -> Void,
        onAccountDeleted: @escaping () async -> Void
    ) {
        _model = State(initialValue: model)
        self.currentEmail = currentEmail
        self.onSignOut = onSignOut
        self.onAccountDeleted = onAccountDeleted
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("メールアドレス", value: model.currentEmail)
                    if model.emailChangeStep == .inactive || model.emailChangeStep == .completed {
                        TextField("新しいメールアドレス", text: Bindable(model).newEmail)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.emailAddress)
                        Button("確認メールを送信") {
                            Task { await model.startEmailChangeButtonTapped() }
                        }
                        .disabled(model.isWorking || model.newEmail.isEmpty)
                    } else {
                        TextField("6 桁コード", text: Bindable(model).verificationCode)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                        Button("メールアドレスを変更") {
                            Task { await model.verifyEmailChangeButtonTapped() }
                        }
                        .disabled(model.isWorking || model.verificationCode.count != 6)
                    }
                } header: {
                    Text("メールアドレス")
                } footer: {
                    if model.emailChangeStep == .verifying {
                        Text("新しいメールアドレスに届いた 6 桁コードを入力してください。コードの有効期限は 10 分です。")
                    }
                }

                Section {
                    Button("サインアウト", role: .destructive) {
                        Task { await onSignOut() }
                    }
                }

                Section {
                    Button("アカウントを削除", role: .destructive, action: model.deleteAccountButtonTapped)
                } footer: {
                    Text("すべてのパスキー、セッション、アカウントデータが削除されます。この操作は取り消せません。")
                }

                if let noticeMessage = model.noticeMessage {
                    Section {
                        Text(noticeMessage)
                            .foregroundStyle(.secondary)
                    }
                }
                if let errorMessage = model.errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }
            }
            .navigationTitle("アカウント")
            .onChange(of: currentEmail) { _, newValue in
                model.currentEmail = newValue
            }
            .alert("アカウントを削除しますか？", isPresented: Bindable(model).showsDeleteConfirmation) {
                TextField("メールアドレスを再入力", text: Bindable(model).confirmationEmail)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("キャンセル", role: .cancel) {
                    model.confirmationEmail = ""
                }
                Button("アカウントを削除", role: .destructive) {
                    Task {
                        if await model.confirmDeleteAccountButtonTapped() {
                            await onAccountDeleted()
                        }
                    }
                }
                .disabled(
                    model.confirmationEmail.caseInsensitiveCompare(model.currentEmail)
                        != .orderedSame)
            } message: {
                Text("確認のため、現在のメールアドレスを再入力してください。")
            }
        }
    }
}

#Preview {
    NavigationStack {
        AccountScreen(
            model: AccountViewModel(
                api: PreviewAPIClient(), passkeyService: PreviewPasskeyService(),
                signalService: PreviewCredentialSignalService(),
                sessionStore: PreviewSessionStore(),
                currentEmail: User.preview.email,
                userHandle: User.preview.userHandle
            ),
            currentEmail: User.preview.email,
            onSignOut: {},
            onAccountDeleted: {}
        )
    }
}
