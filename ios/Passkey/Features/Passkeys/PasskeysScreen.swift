import AuthenticationServices
import SwiftUI

struct PasskeysScreen: View {
    @State var model: PasskeysViewModel

    init(model: PasskeysViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("パスキーは、顔・指紋・画面ロックを使ってサインインするためのデジタルの鍵です。パスワード管理に保存され、同じアカウントの他の端末でも使えます。")
                        .foregroundStyle(.secondary)
                    Button {
                        Task { await model.addPasskeyButtonTapped() }
                    } label: {
                        HStack {
                            Label("パスキーを追加", systemImage: "plus")
                            if model.isWorking {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(model.isWorking)
                }

                Section {
                    if model.isLoading {
                        ProgressView()
                    } else {
                        ForEach(model.passkeys) { passkey in
                            PasskeyCard(passkey: passkey, isOnlyPasskey: model.passkeys.count == 1)
                            {
                                model.renameButtonTapped(passkey)
                            } deleteTapped: {
                                model.deleteButtonTapped(passkey)
                            }
                        }
                    }
                } header: {
                    Text("登録済みのパスキー")
                }

                if let noticeMessage = model.noticeMessage {
                    Section {
                        Text(noticeMessage)
                            .foregroundStyle(.secondary)
                    }
                }
                if model.showRevokeOthersPrompt {
                    Section {
                        Button("他のセッションをすべてサインアウト") {
                            Task { await model.revokeOtherSessionsButtonTapped() }
                        }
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
            .navigationTitle("パスキー")
            .task { await model.task() }
            .refreshable { await model.task() }
            .alert("このパスキーを削除しますか？", isPresented: deletionCandidateIsPresented) {
                Button("キャンセル", role: .cancel, action: model.cancelDeleteButtonTapped)
                Button("パスキーを削除", role: .destructive) {
                    Task { await model.confirmDeleteButtonTapped() }
                }
            } message: {
                Text("削除すると、このパスキーではサインインできなくなります。")
            }
            .sheet(item: renameCandidateBinding) { passkey in
                NavigationStack {
                    Form {
                        TextField("パスキー名", text: Bindable(model).renameText)
                            .textInputAutocapitalization(.never)
                    }
                    .navigationTitle("名前を変更")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("キャンセル") { model.renameCandidate = nil }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("保存") {
                                Task { await model.saveRenameButtonTapped() }
                            }
                            .disabled(model.isWorking || model.renameText.count > 64)
                        }
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }

    private var deletionCandidateIsPresented: Binding<Bool> {
        Binding(
            get: { model.deletionCandidate != nil },
            set: { isPresented in
                if !isPresented { model.deletionCandidate = nil }
            }
        )
    }

    private var renameCandidateBinding: Binding<PasskeyCredential?> {
        Binding(
            get: { model.renameCandidate },
            set: { model.renameCandidate = $0 }
        )
    }
}

#Preview("一覧") {
    PasskeysScreen(
        model: PasskeysViewModel(
            api: PreviewAPIClient(), passkeyService: PreviewPasskeyService(),
            signalService: PreviewCredentialSignalService(), sessionStore: PreviewSessionStore()))
}

#Preview("空") {
    PasskeysScreen(
        model: PasskeysViewModel(
            api: PreviewAPIClient(passkeys: []), passkeyService: PreviewPasskeyService(),
            signalService: PreviewCredentialSignalService(), sessionStore: PreviewSessionStore())
    )
}
