import SwiftUI

/// 操作の失敗を伝える文言
struct ErrorMessageText: View {
    let message: String

    var body: some View {
        Text(message)
            .foregroundStyle(.red)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

#Preview {
    ErrorMessageText(message: "操作を完了できませんでした。もう一度お試しください。")
}
