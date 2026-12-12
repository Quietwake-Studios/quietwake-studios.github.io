import QuietUI
import SwiftUI
import UIKit

/// A word to look up in the system dictionary (the same sheet as "Look Up" in Books).
struct LookUpTerm: Identifiable, Hashable {
    let id: String
}

/// `UIReferenceLibraryViewController` in a sheet.
struct LookUpSheet: UIViewControllerRepresentable {
    let term: String

    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }

    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}

/// A found word that opens its definition: always with a small book icon (2026-12-12).
/// Apple's sheet shows the definition, or "No definition found" with "Manage" to download
/// dictionaries. We no longer ask `dictionaryHasDefinition` first: it answered "no" for every
/// word when the player's dictionaries were missing, which hid the feature completely.
struct LookUpWord: View {
    /// As shown in the list, with accents ("León marino").
    let text: String
    @Binding var lookUp: LookUpTerm?

    @Environment(\.quietTheme) private var theme

    var body: some View {
        Button { lookUp = LookUpTerm(id: text) } label: {
            HStack(spacing: 4) {
                Text(verbatim: text).foregroundStyle(theme.ink)
                Image(systemName: "book.closed").font(.caption2).foregroundStyle(theme.primary)
            }
        }
        .buttonStyle(.plain)
        .font(.subheadline)
        .accessibilityHint(Text("Shows the definition"))
        .accessibilityIdentifier("lookUp-\(text)")
        .contextMenu {
            Button { lookUp = LookUpTerm(id: text) } label: { Label("Look Up", systemImage: "book.closed") }
        }
    }
}

extension View {
    /// Shows the dictionary sheet while `term` is set.
    func lookUpSheet(_ term: Binding<LookUpTerm?>) -> some View {
        sheet(item: term) { LookUpSheet(term: $0.id).ignoresSafeArea() }
    }
}
