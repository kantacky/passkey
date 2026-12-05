import SwiftUI

struct FilledTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<_Label>) -> some View {
        configuration
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(.secondary.opacity(0.1))
            )
    }
}

extension TextFieldStyle where Self == FilledTextFieldStyle {
    static var filled: FilledTextFieldStyle { FilledTextFieldStyle() }
}
