import QuietUI
import QuietWordsCore
import SwiftUI

/// The theme's words as written (accents, spaces); found ones struck through in muted.
/// Follows Dynamic Type: three columns, two from XL, one at accessibility sizes.
struct WordListView: View {
    let session: GameSession
    var columns = 3
    /// `.footnote` when the board would otherwise squeeze the list off a short screen (1.1).
    var font: Font = .subheadline

    @Environment(\.quietTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var count: Int {
        if typeSize.isAccessibilitySize { return 1 }
        if typeSize >= .xLarge { return min(columns, 2) }
        return columns
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .leading), count: count),
                  alignment: .leading, spacing: 4) {
            ForEach(Array(session.board.placements.enumerated()), id: \.offset) { index, placement in
                let found = session.isFound(index)
                Text(verbatim: placement.word.text)
                    .font(font)
                    .foregroundStyle(found ? theme.muted : theme.ink)
                    // Not by color alone: found words are struck through.
                    .strikethrough(found, color: theme.muted)
                    .lineLimit(2)
                    .accessibilityLabel(found ? Text("\(placement.word.text), found") : Text("\(placement.word.text), to find"))
            }
        }
    }
}

/// One box per letter of the hidden word: empty, typed, wrong, guessed (accent) or
/// revealed at the end (primary). A space in `letters` is a slot not shown yet (the
/// progressive reveal shows one letter every 3 words, 2026-11-29).
struct HiddenSlots: View {
    enum State { case hidden, typing, wrong, guessed, revealed }

    let length: Int
    var letters = ""
    var state: State = .hidden
    var size: CGFloat = 26
    /// Guess sheet (1.1): slots already shown in the game, fixed (tinted, never typed over).
    var locked: Set<Int> = []
    /// Guess sheet: the slot the next typed letter goes to.
    var cursor: Int?

    @Environment(\.quietTheme) private var theme

    var body: some View {
        let chars = Array(letters)
        HStack(spacing: size * 0.2) {
            ForEach(0..<length, id: \.self) { i in
                let letter = i < chars.count && chars[i] != " " ? String(chars[i]) : ""
                let isLocked = locked.contains(i)
                Text(verbatim: letter)
                    .font(.system(size: size * 0.6, weight: .heavy, design: .rounded))
                    .foregroundStyle(isLocked ? theme.primary : foreground)
                    .frame(width: size, height: size * 1.18)
                    .background(isLocked ? theme.primary.opacity(0.14) : background(filled: !letter.isEmpty),
                                in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                            .strokeBorder(isLocked ? .clear : border(filled: !letter.isEmpty, cursor: state == .typing && i == (cursor ?? chars.count)),
                                          lineWidth: 2)
                    }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(accessibility)
    }

    private var foreground: Color {
        switch state {
        case .guessed: theme.onAccent
        case .revealed: theme.onPrimary
        case .wrong: theme.accent
        default: theme.ink
        }
    }

    private func background(filled: Bool) -> Color {
        switch state {
        case .guessed: theme.accent
        case .revealed: theme.primary
        case .wrong: theme.accent.opacity(0.1)
        default: filled ? theme.surface : theme.surface2
        }
    }

    private func border(filled: Bool, cursor: Bool) -> Color {
        switch state {
        case .wrong: theme.accent
        case .typing: filled || cursor ? theme.primary : .clear
        default: .clear
        }
    }

    private var accessibility: Text {
        switch state {
        case .guessed, .revealed: Text("Hidden word: \(letters)")
        case .hidden where letters.contains(where: { $0 != " " }), .typing where letters.contains(where: { $0 != " " }):
            Text("Hidden word, \(length) letters: \(letters.map { $0 == " " ? "_" : String($0) }.joined(separator: " "))")
        default: Text("Hidden word, \(length) letters")
        }
    }
}

/// "Guess +137": opens the guess sheet. Lives with the hidden word (1.1, 2026-11-30), not
/// in the toolbar; only while a guess can still be made.
struct GuessButton: View {
    let session: GameSession
    let action: () -> Void
    /// Short screens: just the eye and the bonus.
    var compact = false

    @Environment(\.quietTheme) private var theme

    var body: some View {
        Button(action: action) {
            if compact {
                Label { Text(verbatim: "+\(session.guessPoints)") } icon: { Image(systemName: "eye") }
                    .labelStyle(.titleAndIcon)
            } else {
                Label { Text("Guess +\(session.guessPoints)") } icon: { Image(systemName: "eye") }
                    .labelStyle(.titleAndIcon)
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .tint(theme.primary)
        .font(.footnote.weight(.semibold).monospacedDigit())
        .lineLimit(1)
        .fixedSize()
        .accessibilityLabel(Text("Guess the hidden word, \(session.guessPoints) points"))
        .accessibilityIdentifier("guess")
    }
}

/// Short screens (1.1): the hidden word's slots in a slim row, with a compact Guess and the
/// hint's cost beside them; no card.
struct HiddenSlotsRow: View {
    let session: GameSession
    let onGuess: () -> Void

    @Environment(\.quietTheme) private var theme

    var body: some View {
        HStack(spacing: 10) {
            HiddenSlots(length: session.board.hidden.count, letters: session.hiddenShown, state: state, size: 24)
                .accessibilityIdentifier("hiddenWord")
                #if DEBUG
                .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-uiTesting") ? Text(verbatim: session.board.hidden) : Text(verbatim: ""))
                #endif
            VStack(alignment: .trailing, spacing: 2) {
                if session.canGuess { GuessButton(session: session, action: onGuess, compact: true) }
                if !session.isWon {
                    Text("Hint −\(session.scoring.hint)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(theme.muted)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var state: HiddenSlots.State {
        switch session.hiddenState {
        case .unknown: .hidden
        case .guessed: .guessed
        case .revealed: .revealed
        }
    }
}

/// The hidden word under the board: its slots (letters as they show), Guess with the current
/// bonus, and the hint's cost.
struct HiddenWordRow: View {
    let session: GameSession
    var size: CGFloat = 26
    /// Nil (the tutorial): no Guess button.
    var onGuess: (() -> Void)? = nil

    @Environment(\.quietTheme) private var theme

    var body: some View {
        // Guess beside the word when it fits; under it in a narrow column.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 10) {
                info
                Spacer(minLength: 0)
                guess
            }
            VStack(alignment: .leading, spacing: 8) {
                info
                guess
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private var guess: some View {
        if session.canGuess, let onGuess { GuessButton(session: session, action: onGuess) }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Hidden word")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.ink)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(theme.muted)
            }
            HiddenSlots(length: session.board.hidden.count, letters: session.hiddenShown, state: state, size: size)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hiddenWord")
        #if DEBUG
        // UI tests read the answer here.
        .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-uiTesting") ? Text(verbatim: session.board.hidden) : Text(verbatim: ""))
        #endif
    }

    private var state: HiddenSlots.State {
        switch session.hiddenState {
        case .unknown: .hidden
        case .guessed: .guessed
        case .revealed: .revealed
        }
    }

    private var caption: LocalizedStringResource {
        switch session.hiddenState {
        case .unknown: session.isWon
            ? "\(session.board.hidden.count) letters · the leftover ones"
            : "\(session.board.hidden.count) letters · hint −\(session.scoring.hint)"
        case .guessed: "Guessed · +\(session.hiddenPoints)"
        case .revealed: "Revealed · +\(session.scoring.hiddenRevealed)"
        }
    }
}
