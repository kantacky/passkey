import SwiftUI

struct PasskeysContent: View {
    let passkeys: [PasskeyCredential]
    let isLoading: Bool
    let isWorking: Bool
    let errorMessage: String?
    let noticeMessage: String?
    let deletionCandidate: PasskeyCredential?
    let renameCandidate: PasskeyCredential?
    let renameText: String
    let showsRevokeOtherSessions: Bool
    let send: (PasskeysViewModel.Action) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("パスキーは、顔・指紋・画面ロックを使ってサインインするためのデジタルの鍵です。パスワード管理に保存され、同じアカウントの他の端末でも使えます。")
                        .foregroundStyle(.secondary)
                    Button {
                        send(.addButtonTapped)
                    } label: {
                        HStack {
                            Label("パスキーを追加", systemImage: "plus")
                            if isWorking {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isWorking)
                    .accessibilityIdentifier("passkeys.addButton")
                }

                Section {
                    if isLoading {
                        ProgressView()
                    } else {
                        ForEach(passkeys) { passkey in
                            PasskeyCard(
                                passkey: passkey,
                                isOnlyPasskey: passkeys.count == 1,
                                renameTapped: { send(.renameButtonTapped(passkey)) },
                                deleteTapped: { send(.deleteButtonTapped(passkey)) }
                            )
                        }
                    }
                } header: {
                    Text("登録済みのパスキー")
                }

                if let noticeMessage {
                    Section {
                        Text(noticeMessage)
                            .foregroundStyle(.secondary)
                    }
                }
                if showsRevokeOtherSessions {
                    Section {
                        Button("他のセッションをすべてサインアウト") {
                            send(.revokeOtherSessionsButtonTapped)
                        }
                        .accessibilityIdentifier("passkeys.revokeOtherSessionsButton")
                    }
                }
                if let errorMessage {
                    Section {
                        ErrorMessageText(message: errorMessage)
                    }
                }
            }
            .navigationTitle("パスキー")
            .alert(
                "このパスキーを削除しますか？",
                isPresented: Binding(
                    get: { deletionCandidate != nil },
                    // 閉じる操作はボタンが送る。ここで取り消すとボタンより先に状態が消える
                    set: { _ in }
                )
            ) {
                Button("キャンセル", role: .cancel) { send(.deleteCancelled) }
                Button("パスキーを削除", role: .destructive) { send(.deleteConfirmed) }
            } message: {
                Text("削除すると、このパスキーではサインインできなくなります。")
            }
            .sheet(
                item: Binding(
                    get: { renameCandidate },
                    set: { if $0 == nil { send(.renameCancelled) } }
                )
            ) { _ in
                renameSheet
            }
        }
    }

    private var renameSheet: some View {
        NavigationStack {
            Form {
                TextField(
                    "パスキー名",
                    text: Binding(get: { renameText }, set: { send(.renameTextChanged($0)) })
                )
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("passkeys.renameTextField")
            }
            .navigationTitle("名前を変更")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { send(.renameCancelled) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { send(.renameSaveButtonTapped) }
                        .disabled(isWorking || renameText.count > 64)
                        .accessibilityIdentifier("passkeys.renameSaveButton")
                }
            }
        }
        .presentationDetents([.medium])
    }
}

#Preview("一覧") {
    PasskeysContent(
        passkeys: PreviewData.passkeys, isLoading: false, isWorking: false, errorMessage: nil,
        noticeMessage: nil, deletionCandidate: nil, renameCandidate: nil, renameText: "",
        showsRevokeOtherSessions: false, send: { _ in })
}

#Preview("空") {
    PasskeysContent(
        passkeys: [], isLoading: false, isWorking: false, errorMessage: nil,
        noticeMessage: nil, deletionCandidate: nil, renameCandidate: nil, renameText: "",
        showsRevokeOtherSessions: false, send: { _ in })
}

#Preview("追加後") {
    PasskeysContent(
        passkeys: PreviewData.passkeys, isLoading: false, isWorking: false, errorMessage: nil,
        noticeMessage: "パスキーを作成しました。次回からこのパスキーでサインインできます。",
        deletionCandidate: nil, renameCandidate: nil, renameText: "",
        showsRevokeOtherSessions: true, send: { _ in })
}
