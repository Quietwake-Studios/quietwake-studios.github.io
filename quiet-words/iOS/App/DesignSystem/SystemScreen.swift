import QuietUI
import SwiftUI

extension View {
    /// Pushed screens (1.1, 2026-11-29): the system navigation bar with its title and back
    /// button instead of QuietUI's `.screen` header, so the system lays them out (iPhone Duo
    /// moves them beside the camera; nothing sits over rounded corners). The theme's
    /// background still fills the screen.
    func systemScreen(_ title: Text) -> some View {
        modifier(SystemScreen(title: title))
    }
}

private struct SystemScreen: ViewModifier {
    let title: Text

    @Environment(\.quietTheme) private var theme

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}
