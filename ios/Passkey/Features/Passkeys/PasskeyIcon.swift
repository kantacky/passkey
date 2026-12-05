import AuthenticationServices
import SwiftUI

struct PasskeyIcon: View {
    let passkey: PasskeyCredential
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let url = iconURL {
            AsyncImage(url: url) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Image(systemName: "key.fill")
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
        } else {
            Image(systemName: "key.fill")
                .font(.title2)
                .accessibilityHidden(true)
        }
    }

    private var iconURL: URL? {
        let value =
            colorScheme == .dark
            ? passkey.iconDark ?? passkey.iconLight : passkey.iconLight ?? passkey.iconDark
        return value.flatMap(URL.init(string:))
    }
}

#Preview {
    PasskeyIcon(passkey: PasskeyCredential.previews[0])
}
