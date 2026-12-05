import QuietUI
import SwiftUI
import UIKit

/// A word to look up in the system dictionary (the same sheet as "Look Up" in Books).
struct LookUpTerm: Identifiable, Hashable {
    let id: String
}

/// The system dictionary. Local, no network, nothing collected; "Search Web" is the player's
/// own choice inside Apple's sheet. It only knows the dictionaries the player has downloaded,
/// so the action shows only where it has a definition.
@MainActor
enum SystemDictionary {
    /// Terms the dictionary knows (kept for the session). A "no" is not kept for long: right
    /// after launch, or while a dictionary is still downloading, the system can answer "no"
    /// for every word, and a "no" cached for the whole session hid every book (2026-12-05).
    private static var known: Set<String> = []
    private static var unknownUntil: [String: Date] = [:]
    /// How long a "no" is trusted before asking again (the word views retry after 2, 8 and 29 s).
    static let negativeLifetime: TimeInterval = 1.5

    /// The system call; replaced only by the app's unit tests.
    static var lookup: (String) -> Bool = { UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: $0) }
    static var now: () -> Date = { .now }

    static func hasDefinition(_ term: String) -> Bool {
        #if DEBUG
        // `-forceLookUp`: the simulator has no dictionaries; show the action anyway (UI tests).
        if ProcessInfo.processInfo.arguments.contains("-forceLookUp") { return true }
        #endif
        if known.contains(term) { return true }
        if let until = unknownUntil[term], until > now() { return false }
        if lookup(term) {
            known.insert(term)
            unknownUntil[term] = nil
            return true
        }
        unknownUntil[term] = now().addingTimeInterval(negativeLifetime)
        return false
    }

    /// Forgets everything (tests).
    static func reset() {
        known = []
        unknownUntil = [:]
    }
}

/// `UIReferenceLibraryViewController` in a sheet.
struct LookUpSheet: UIViewControllerRepresentable {
    let term: String

    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: term)
    }

    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}

/// A found word that opens its definition: a small book icon when the dictionary has one;
/// otherwise plain text (nothing to tap).
struct LookUpWord: View {
    /// As shown in the list, with accents ("León marino").
    let text: String
    @Binding var lookUp: LookUpTerm?

    @Environment(\.quietTheme) private var theme
    @State private var available = false

    var body: some View {
        Group {
            if available {
                Button { lookUp = LookUpTerm(id: text) } label: {
                    HStack(spacing: 4) {
                        Text(verbatim: text).foregroundStyle(theme.ink)
                        Image(systemName: "book.closed").font(.caption2).foregroundStyle(theme.primary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Shows the definition"))
                .accessibilityIdentifier("lookUp-\(text)")
                .contextMenu {
                    Button { lookUp = LookUpTerm(id: text) } label: { Label("Look Up", systemImage: "book.closed") }
                }
            } else {
                Text(verbatim: text).foregroundStyle(theme.ink)
            }
        }
        .font(.subheadline)
        .task(id: text) {
            // Asked again a little later if the first answer is "no": the dictionary service
            // can still be waking up when the summary or the album first appears.
            available = SystemDictionary.hasDefinition(text)
            for delay in [2.0, 6.0, 21.0] where !available {
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled { return }
                available = SystemDictionary.hasDefinition(text)
            }
        }
    }
}

extension View {
    /// Shows the dictionary sheet while `term` is set.
    func lookUpSheet(_ term: Binding<LookUpTerm?>) -> some View {
        sheet(item: term) { LookUpSheet(term: $0.id).ignoresSafeArea() }
    }
}
