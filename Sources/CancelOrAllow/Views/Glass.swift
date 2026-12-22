import SwiftUI

/// Liquid Glass where it exists, and the closest standard look elsewhere.
extension View {
    /// A button that floats above content.
    @ViewBuilder
    func glassButton() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }

    /// A bar of controls that floats above scrolling content.
    @ViewBuilder
    func glassBar() -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: .rect(cornerRadius: 22))
        } else {
            background(.regularMaterial, in: .rect(cornerRadius: 14))
        }
    }
}
