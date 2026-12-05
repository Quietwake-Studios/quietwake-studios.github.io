import QuietUI
import QuietWordsCore
import SwiftUI

/// The game screen. iPhone: board, hidden word, list below; Hint, Pause and the menu are one
/// group of system toolbar items at the top (on iPhone Duo, the side region), so the list gets
/// the bottom of the screen. iPad (regular width): the list beside the board. Everything from
/// the space available, never from the device.
struct GameView: View {
    let model: GameModel
    let kind: GameKind
    let bestScore: Int?
    let unlocked: [Achievement]
    var newAlbumWords = 0
    let onNewGame: () -> Void
    let onRestart: () -> Void
    var onHome: (() -> Void)?

    @Environment(\.quietTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var app
    @State private var guessing = false
    /// One row of the word list (Dynamic Type), to keep at least 3 visible under the board.
    @ScaledMetric(relativeTo: .subheadline) private var listRow: CGFloat = 21
    @ScaledMetric(relativeTo: .footnote) private var smallListRow: CGFloat = 18
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Measured heights of the header and the hidden word (they depend on text size and on
    /// whether Guess stacks under the slots), so the board leaves room for 3 rows of words.
    @State private var headerHeight: CGFloat?
    @State private var hiddenHeight: CGFloat?
    @State private var confirmsRestart = false

    private var session: GameSession { model.session }

    var body: some View {
        GeometryReader { proxy in
            Group {
                // Paused (1.1, 2026-12-04): the board and the list are gone, not just covered,
                // so nothing can be read, seen through the material or reached by VoiceOver.
                if model.isPaused {
                    Color.clear
                // Side by side only when the space is wide (iPad landscape, iPhone Duo open);
                // tall (iPad portrait) keeps the list under the board, as on iPhone (1.1).
                } else if sizeClass == .regular, proxy.size.width > proxy.size.height * 0.9 {
                    wide(proxy.size)
                } else {
                    compact(proxy.size)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .overlay {
            if model.isPaused {
                PausedView(context: AnyView(contextText), onResume: model.resume)
                    .transition(.opacity)
            }
        }
        .animation(.quiet, value: model.isPaused)
        .background(theme.background)
        // The system bar (1.1): its back button and the menu as a toolbar item, which iPhone
        // Duo moves beside the camera.
        .navigationTitle(Text(verbatim: app.library.theme(session.themeID)?.localizedName ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // One group at the top (2026-12-04): Hint, Pause and "…"; on iPhone Duo, the side
            // region. No bottom bar, so the word list gets that space. Guess lives with the
            // hidden word (2026-11-30).
            ToolbarItemGroup(placement: .topBarTrailing) {
                hintButton
                pauseButton
                menu
            }
        }
        // Leaving the app pauses: coming back shows the paused screen, not the board.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.pause() }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if !session.isWon { model.tick() }
            }
        }
        #if DEBUG
        // `-openGuess`: opens the guess sheet (review captures).
        .onAppear { if ProcessInfo.processInfo.arguments.contains("-openGuess"), session.canGuess { guessing = true } }
        #endif
        .sheet(isPresented: $guessing) {
            GuessSheet(model: model)
                .presentationDetents([.height(330)])
                .presentationCornerRadius(32)
        }
        .sheet(isPresented: Binding(get: { model.showsSummary }, set: { if !$0 { model.dismissSummary() } })) {
            SummarySheet(session: session, kind: kind, bestScore: bestScore, unlocked: unlocked, newAlbumWords: newAlbumWords,
                         onNewGame: { app.storeReview.summaryClosed(startsNewGame: true); onNewGame() },
                         onHome: { model.dismissSummary(); app.storeReview.summaryClosed(); (onHome ?? { dismiss() })() })
                .presentationDetents([.large])
                .presentationCornerRadius(32)
                .interactiveDismissDisabled()
        }
        .overlay {
            if model.showsSummary, case .daily = kind, !reduceMotion {
                Fireworks(colors: [theme.primary, theme.accent, theme.suitRed, Color(red: 0.95, green: 0.75, blue: 0.3), theme.ink])
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
            }
        }
        .confirmationDialog("Start this puzzle over?", isPresented: $confirmsRestart, titleVisibility: .visible) {
            Button("Start over", role: .destructive, action: onRestart)
        }
        // iPad keyboard: H for a hint.
        .background {
            Button("Hint", action: model.requestHint).keyboardShortcut("h", modifiers: []).hidden()
        }
    }

    // MARK: Layouts

    /// Board, hidden word and list from the height there is: a short screen (iPhone Duo's
    /// cover display, a phone in landscape) gets a one-line header and a slim hidden word;
    /// the board shrinks to leave at least 3 rows of words, and if it would get too small the
    /// list uses a smaller font instead of disappearing (1.1).
    private func compact(_ size: CGFloat2) -> some View {
        // Accessibility text sizes count as short too: the header and the hidden word stay
        // slim (and capped), so the space goes to the board and the list.
        let short = size.height < 640 || typeSize.isAccessibilitySize
        // Measured once laid out; estimates for the first pass.
        let header = headerHeight ?? (short ? 36 : 72)
        let hidden = hiddenHeight ?? (short ? 30 : 116)
        let gaps: CGFloat = short ? 6 + 8 + 8 + 4 : 12 + 12 + 10 + 4
        func board(listRow: CGFloat) -> CGFloat {
            let list = 3 * listRow + 3 * 4 + 20   // 3 rows, their spacing, the "Words" header
            return min(size.width - 32, Layout.boardWidth(sizeClass), size.height - header - hidden - gaps - list)
        }
        let minimumBoard: CGFloat = 220
        let small = board(listRow: listRow) < minimumBoard
        let boardSize = max(160, board(listRow: small ? smallListRow : listRow))
        let width = max(boardSize + 40, 440)
        return VStack(spacing: 0) {
            Group {
                if short { shortHeader } else { topBar }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.horizontal, 20)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            BoardView(model: model, size: boardSize)
                .padding(.top, short ? 6 : 12)
            VStack(spacing: short ? 8 : 10) {
                Group {
                    if short {
                        HiddenSlotsRow(session: session) { guessing = true }
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    } else {
                        HiddenWordRow(session: session) { guessing = true }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hiddenHeight = $0 }
                VStack(alignment: .leading, spacing: 6) {
                    // The header and "found/total" stay put; only the words scroll.
                    wordsHeader
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .padding(.horizontal, 4)
                    ScrollView {
                        WordListView(session: session, font: small ? .footnote : .subheadline)
                            .padding(.horizontal, 4)
                    }
                    .modifier(ScrollHint())
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, short ? 8 : 12)
            .padding(.bottom, 4)
            .frame(maxWidth: width)
        }
    }

    /// Short screens: score and "Level · time" on one line.
    private var shortHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(session.score, format: .number)
                .font(.score(size: 26))
                .foregroundStyle(theme.ink)
                .contentTransition(.numericText(value: Double(session.score)))
                .animation(.quiet, value: session.score)
                .accessibilityLabel(Text("Score \(session.score)"))
                .accessibilityIdentifier("score")
            contextText
                .accessibilityIdentifier("clock")
        }
        .frame(maxWidth: .infinity)
    }

    /// The panel beside the board never gets narrower than this: Hint and Guess must fit
    /// without truncating (1.1).
    private static let panelWidth: CGFloat = 380

    private func wide(_ size: CGFloat2) -> some View {
        let boardSize = max(240, min(size.height - 48, size.width - Self.panelWidth - 36 - 48, 680))
        return HStack(alignment: .center, spacing: 36) {
            BoardView(model: model, size: boardSize)
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    scoreText
                    contextText
                        .accessibilityIdentifier("clock")
                }
                HiddenWordRow(session: session, size: 30) { guessing = true }
                VStack(alignment: .leading, spacing: 8) {
                    wordsHeader
                    ScrollView {
                        WordListView(session: session, columns: 2)
                    }
                    .modifier(ScrollHint())
                }
            }
            .frame(minWidth: Self.panelWidth, maxWidth: 440)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    // MARK: Parts

    private var topBar: some View {
        VStack(spacing: 4) {
            scoreText
            contextText
                .accessibilityIdentifier("clock")
        }
        .frame(maxWidth: .infinity)
    }

    private var menu: some View {
        Menu {
            Button { confirmsRestart = true } label: { Label("Start over", systemImage: "arrow.counterclockwise") }
            if kind == .free {
                Button(action: onNewGame) { Label("New Game", systemImage: "plus") }
            }
        } label: {
            Label("Menu", systemImage: "ellipsis")
        }
        .accessibilityIdentifier("menu")
    }

    private var scoreText: some View {
        Text(session.score, format: .number)
            .font(.score(size: 40))
            .foregroundStyle(theme.ink)
            .contentTransition(.numericText(value: Double(session.score)))
            .animation(.quiet, value: session.score)
            .accessibilityLabel(Text("Score \(session.score)"))
            .accessibilityIdentifier("score")
    }

    /// Level (or Daily) and the clock; the theme is the navigation title.
    private var contextText: some View {
        let time = Duration.seconds(session.elapsedSeconds).formatted(.time(pattern: .minuteSecond))
        return Group {
            switch kind {
            case .free:
                Text("\(Text(session.level.title)) · \(time)")
            case .daily(_, let isReplay):
                if isReplay {
                    Text("Replay · \(time)")
                } else {
                    Text("Daily · \(time)")
                }
            }
        }
        .font(.subheadline.monospacedDigit())
        .foregroundStyle(self.theme.muted)
        .lineLimit(1)
    }

    private var wordsHeader: some View {
        HStack {
            Text("Words")
                .font(.caption.weight(.bold))
                .textCase(.uppercase)
                .foregroundStyle(theme.muted)
            Spacer()
            Text(verbatim: "\(session.found.count)/\(session.board.placements.count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(theme.muted)
                .accessibilityLabel(Text("\(session.found.count) of \(session.board.placements.count) found"))
        }
    }

    /// Pause, or Resume while paused.
    private var pauseButton: some View {
        Button {
            model.isPaused ? model.resume() : model.pause()
        } label: {
            if model.isPaused {
                Label("Resume", systemImage: "play.fill")
            } else {
                Label("Pause", systemImage: "pause.fill")
            }
        }
        .disabled(session.isWon)
        .accessibilityIdentifier("pause")
    }

    private var hintButton: some View {
        Button(action: model.requestHint) {
            // The system draws toolbar items as their icon (it keeps only the image, also when
            // the icon has text), so the cost shows next to the hidden word too (1.1).
            Label { Text("Hint −\(session.scoring.hint)") } icon: { Image(systemName: "lightbulb") }
                .labelStyle(.titleAndIcon)
        }
        .disabled(session.isWon || model.isPaused)
        .accessibilityLabel(Text("Hint, costs \(session.scoring.hint) points"))
        .accessibilityIdentifier("hint")
    }
}

typealias CGFloat2 = CGSize

/// Makes it plain the word list scrolls (2026-12-04): the system indicators flash when it
/// appears, and the bottom edge fades while there are more words below (gone at the end).
private struct ScrollHint: ViewModifier {
    @State private var moreBelow = false

    func body(content: Content) -> some View {
        content
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.visible)
            .scrollIndicatorsFlash(onAppear: true)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.visibleRect.maxY < geometry.contentSize.height - 2
            } action: { _, more in
                withAnimation(.easeOut(duration: 0.2)) { moreBelow = more }
            }
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(moreBelow ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 32)
                }
            }
            .accessibilityIdentifier("wordList")
            .accessibilityValue(moreBelow ? Text("More words below") : Text(verbatim: ""))
    }
}

/// The paused game: the board and list are gone under the material; one big Resume in the middle
/// (Space or Escape on a keyboard).
private struct PausedView: View {
    let context: AnyView
    let onResume: () -> Void

    @Environment(\.quietTheme) private var theme

    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial)
            VStack(spacing: 18) {
                Text("Paused")
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                    .foregroundStyle(theme.ink)
                    .accessibilityAddTraits(.isHeader)
                context
                    .accessibilityIdentifier("pausedClock")
                Button(action: onResume) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 40, weight: .bold))
                        .frame(width: 96, height: 96)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.circle)
                .tint(theme.primaryFill)
                .foregroundStyle(theme.onPrimary)
                .keyboardShortcut(.space, modifiers: [])
                .accessibilityLabel(Text("Resume"))
                .accessibilityIdentifier("resume")
                .padding(.top, 8)
            }
            .padding(24)
        }
        .background {
            Button("Resume", action: onResume).keyboardShortcut(.escape, modifiers: []).hidden()
        }
    }
}

/// "Guess the hidden word": slots, the keyboard, 3 tries; a miss costs nothing.
struct GuessSheet: View {
    let model: GameModel

    @Environment(\.quietTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var text = ""
    @State private var wrong = false
    @FocusState private var focused: Bool

    private var session: GameSession { model.session }
    private var length: Int { session.board.hidden.count }
    /// Letters the game already shows (1.1): pre-filled and fixed; the player types the rest.
    private var locked: Set<Int> { session.hiddenState == .unknown ? session.hiddenShownPositions : [] }
    private var open: [Int] { (0..<length).filter { !locked.contains($0) } }

    var body: some View {
        VStack(spacing: 14) {
            Text("Guess the hidden word")
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(theme.ink)
                .padding(.top, 28)
            Text("A word of the theme made of the letters no word uses. Get it now for +\(session.guessPoints).")
                .font(.subheadline)
                .foregroundStyle(theme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            HiddenSlots(length: length, letters: display, state: wrong ? .wrong : .typing, size: length > 7 ? 34 : 42,
                        locked: locked, cursor: typed.count < open.count ? open[typed.count] : nil)
                .modifier(Shake(amount: CGFloat(model.guessShake)))
                .animation(reduceMotion ? nil : .linear(duration: 0.24), value: model.guessShake)
                .onTapGesture { focused = true }
            Text("\(session.guessesLeft) tries left · a miss costs nothing")
                .font(.footnote)
                .foregroundStyle(theme.muted)
            TextField("", text: $text)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .keyboardType(.alphabet)
                .focused($focused)
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .accessibilityLabel(Text("Hidden word"))
                .accessibilityValue(Text(verbatim: display.map { $0 == " " ? "_" : String($0) }.joined(separator: " ")))
                .accessibilityHint(locked.isEmpty ? Text(verbatim: "") : Text("Type the missing letters."))
                .accessibilityIdentifier("guessField")
                .onChange(of: text) { _, value in
                    wrong = false
                    let letters = WordText.normalize(value, language: session.language)
                    let clipped = String(letters.prefix(open.count))
                    if clipped != value { text = clipped }
                    if clipped.count == open.count { submit(merged(clipped)) }
                }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .background(theme.surface)
        .onAppear { focused = true }
    }

    private var typed: String { String(WordText.normalize(text, language: session.language).prefix(open.count)) }

    /// The fixed letters in their places and the typed ones in the open slots (spaces for
    /// the slots still empty).
    private var display: String { merged(typed, fill: " ") }

    private func merged(_ typed: String, fill: Character? = nil) -> String {
        var chars = Array(session.board.hidden)
        var next = Array(typed).makeIterator()
        for i in open {
            if let letter = next.next() { chars[i] = letter } else if let fill { chars[i] = fill }
        }
        return String(chars)
    }

    private func submit(_ guess: String) {
        if model.guess(guess) {
            dismiss()
        } else {
            wrong = true
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                text = ""
                wrong = false
                if !session.canGuess { dismiss() }
            }
        }
    }
}

/// A short horizontal shake (±4 pt × 3) driven by a counter.
struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 4 * sin(amount * .pi * 6), y: 0))
    }
}
