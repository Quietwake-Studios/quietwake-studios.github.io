import GameKit
import QuietCore
import QuietUI
import QuietWordsCore
import SwiftUI

struct HomeView: View {
    enum Route: Hashable {
        case game
        case newGame
        case daily
        case collection
        case album
        /// Collection on its Achievements tab (DEBUG `-open achievements`).
        case achievements
        /// One theme's album (DEBUG `-albumTheme <id>`).
        case themeAlbum(String)
        case settings
        case leaderboards
        case tutorial
    }

    @Environment(AppModel.self) private var app
    @Environment(\.quietTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var path: [Route] = []
    /// Today's daily left halfway in this language: "Continue" or "Start over" (1.1).
    @State private var asksContinue = false

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { proxy in
                // Wide and short (iPhone Duo open, iPad landscape): two columns. Short: a
                // smaller hero so the stats stay on screen. From the space, never the device.
                let twoColumns = sizeClass == .regular && proxy.size.width > proxy.size.height
                let short = proxy.size.height < 700
                ScrollView {
                    Group {
                        if twoColumns {
                            HStack(alignment: .center, spacing: 48) {
                                VStack(spacing: 0) {
                                    hero(compact: short)
                                    stats.padding(.top, short ? 20 : 32)
                                }
                                .frame(maxWidth: 360)
                                actions
                                    .frame(maxWidth: Layout.buttons(sizeClass))
                            }
                            .frame(minHeight: proxy.size.height - 32)
                        } else {
                            VStack(spacing: 0) {
                                hero(compact: short)
                                actions.padding(.top, short ? 16 : 28)
                                stats.padding(.top, short ? 16 : 28)
                            }
                            .frame(maxWidth: Layout.buttons(sizeClass))
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background(theme.background)
            // System toolbar items with icon and title (1.1): iPhone Duo moves them beside the
            // camera; elsewhere they show as icons.
            .toolbar {
                // Game Center as a system item (1.1, 2026-11-30) instead of the floating access
                // point, which didn't line up with the bar; on iPhone Duo it joins the others
                // beside the camera. Only when signed in.
                if showsGameCenter {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { app.gameCenter.showDashboard() } label: {
                            Label("Game Center", systemImage: "gamecontroller")
                        }
                        .accessibilityIdentifier("gameCenter")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    menuButton("trophy", "Leaderboards", .leaderboards)
                    menuButton("square.grid.2x2", "Collection", .collection)
                    menuButton("gearshape", "Settings", .settings)
                }
            }
            .alert("Continue this challenge?", isPresented: $asksContinue) {
                Button("Continue") { openToday(startOver: false) }
                Button("Start over") { openToday(startOver: true) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You left \(DayKeyFormat.string(app.todayKey)) halfway.")
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .game:
                    ActiveGameView(onNewGame: { path = [.newGame] }, onHome: { path = app.summaryReturnsToDaily ? [.daily] : [] })
                case .newGame:
                    NewGameView { themeID, level in
                        Task {
                            await app.newFree(themeID: themeID, level: level)
                            path.append(.game)
                        }
                    }
                case .daily:
                    DailyChallengeView { dayKey, language in
                        Task {
                            await app.playDaily(dayKey, language: language)
                            path.append(.game)
                        }
                    }
                case .collection:
                    CollectionView(startsOn: .rewards)
                case .album:
                    CollectionView(startsOn: .album)
                case .achievements:
                    CollectionView(startsOn: .achievements)
                case .themeAlbum(let id):
                    AlbumThemeView(themeID: id, language: app.wordLanguage)
                case .settings:
                    SettingsView { path.append(.tutorial) }
                case .leaderboards:
                    LeaderboardsView()
                case .tutorial:
                    TutorialView {
                        app.finishTutorial()
                        path = [.newGame]
                    }
                }
            }
            .onChange(of: app.gameCenter.isAuthenticated, initial: true) { updateAccessPoint() }
            .dailyReminderOffer(app.reminders, isPresented: Bindable(app).offersReminders)
            .onChange(of: path) {
                updateAccessPoint()
                // Back on Home or the Daily Challenge: a review prompt that waited (the third
                // summary closed with "New Game") can show now.
                if path.last == nil || path.last == .daily { app.storeReview.returnedToMenu() }
            }
            .onChange(of: app.wordLanguage) { app.warmUpDaily() }
        }
        #if DEBUG
        .onAppear(perform: startDebugGameIfRequested)
        #endif
    }

    /// Icon, name and tagline; smaller when the height is short.
    private func hero(compact: Bool) -> some View {
        let icon: CGFloat = compact ? 56 : 84
        return VStack(spacing: compact ? 8 : 14) {
            Image(.homeIcon)
                .resizable()
                .frame(width: icon, height: icon)
                .clipShape(RoundedRectangle(cornerRadius: icon * 0.225, style: .continuous))
                .accessibilityHidden(true)
            Text(verbatim: "Quiet Words")
                .font(.system(compact ? .title : .largeTitle, design: .rounded, weight: .heavy))
                .foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Your 5-minute break.")
                .font(compact ? .subheadline : .body)
                .foregroundStyle(theme.muted)
        }
        .padding(.top, compact ? 4 : 20)
    }

    /// Today's card, Continue (a free game in progress) and New Game.
    private var actions: some View {
        @Bindable var app = app
        return VStack(spacing: 12) {
            DailyCard(language: $app.wordLanguage, onPlay: playToday, onCalendar: { path.append(.daily) })
            if let saved = app.freeInProgress {
                Button {
                    app.continueFree()
                    path.append(.game)
                } label: {
                    Text("Continue · \(app.library.theme(saved.themeID)?.localizedName ?? "") · \(Text(saved.level.title))")
                        .lineLimit(1)
                }
                .buttonStyle(CapsuleButtonStyle(isProminent: false))
                .accessibilityIdentifier("continue")
            }
            Button {
                path.append(app.needsTutorial ? .tutorial : .newGame)
            } label: {
                Text("New Game")
            }
            .buttonStyle(CapsuleButtonStyle())
            .accessibilityIdentifier("newGame")
        }
    }

    /// "Play" on Home goes straight into today's daily in the chosen language (1.1); a day
    /// left halfway asks first, like the calendar. Finishing it returns to the calendar.
    private func playToday() {
        if app.needsTutorial { return path.append(.tutorial) }
        if app.isInProgress(app.todayKey, app.wordLanguage) {
            asksContinue = true
        } else {
            openToday(startOver: false)
        }
    }

    private func openToday(startOver: Bool) {
        let today = app.todayKey, language = app.wordLanguage
        if startOver { app.startOver(today, language: language) }
        Task {
            await app.playDaily(today, language: language)
            if path.last != .game { path.append(.game) }
        }
    }

    private func menuButton(_ image: String, _ label: LocalizedStringKey, _ route: Route) -> some View {
        Button { path.append(route) } label: {
            Label(label, systemImage: image)
        }
        .accessibilityIdentifier("\(route)")
    }

    /// Puzzles · Album (opens it) · Best streak.
    private var stats: some View {
        let album = app.profile.album.total(app.wordLanguage, in: app.library)
        return HStack {
            stat(Text(app.progress.gamesWon, format: .number), "Puzzles")
            Button { path.append(.album) } label: { stat(Text(album.found, format: .number), "Album") }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Opens the album"))
                .accessibilityIdentifier("albumStat")
            stat(Text(app.longestStreak, format: .number), "Best streak")
        }
    }

    private func stat(_ value: Text, _ label: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            value.font(.stat).foregroundStyle(theme.ink)
            Text(label).font(.footnote).foregroundStyle(theme.muted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// Signed in to Game Center (and in `-demo`, for the store captures).
    private var showsGameCenter: Bool {
        #if DEBUG
        if DemoData.isActive { return true }
        #endif
        return app.gameCenter.isAuthenticated
    }

    /// The floating access point stays off: Home has a Game Center toolbar item instead.
    private func updateAccessPoint() {
        GKAccessPoint.shared.isActive = false
    }

    #if DEBUG
    /// `-startGame` opens a free game (`-seedKey <text>`, `-level gentle|medium|hard`,
    /// `-theme <id>`, `-words en|es`, `-nearlyWon` leaves one word, `-found <n>` finds n words,
    /// `-hint` lights a hint, `-won` finds the last word); `-open <daily|leaderboards|collection|album|achievements|settings|tutorial|newGame>`;
    /// `-albumTheme <id>` opens one theme's album; `-demo` (`DemoData`) and `-demoClock <seconds>`.
    private func startDebugGameIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        func value(after flag: String) -> String? {
            guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
            return arguments[i + 1]
        }
        if let name = value(after: "-open"), path.isEmpty {
            let routes: [String: Route] = ["daily": .daily, "leaderboards": .leaderboards, "collection": .collection, "album": .album, "achievements": .achievements,
                                           "settings": .settings, "tutorial": .tutorial, "newGame": .newGame]
            if let route = routes[name] { return path = [route] }
        }
        if let id = value(after: "-albumTheme"), app.library.theme(id) != nil, path.isEmpty {
            return path = [.collection, .themeAlbum(id)]
        }
        guard arguments.contains("-startGame"), path.isEmpty else { return }
        let level = value(after: "-level").flatMap(Level.init) ?? .medium
        let themeID = value(after: "-theme") ?? "ocean"
        let language = app.wordLanguage
        guard let words = app.library.theme(themeID)?.words(language),
              let board = Generator.board(key: value(after: "-seedKey") ?? "debug-\(UInt64.random(in: .min ... .max))", pool: words.all,
                                          hidden: words.hidden, language: language, level: level,
                                          blocklist: app.library.blocklist[language] ?? [])
        else { return }
        var found: [Int] = []
        if arguments.contains("-nearlyWon") { found = Array(board.placements.indices.dropLast()) }
        if let n = value(after: "-found").flatMap(Int.init) { found = Array(board.placements.indices.prefix(n)) }
        let session = GameSession(mode: .free, themeID: themeID, level: level, board: board, found: found, elapsedSeconds: DemoData.clock ?? 134)
        let model = GameModel(session: session)
        app.start(model, as: .free)
        if arguments.contains("-hint") { model.requestHint() }
        // `-won`: finds the last word (with `-nearlyWon`), for the summary.
        if arguments.contains("-won"), let last = board.placements.indices.first(where: { !session.isFound($0) }) {
            let cells = board.placements[last].cells(side: board.side)
            model.tap(cells.first!)
            model.tap(cells.last!)
        }
        path = [.game]
    }
    #endif
}

/// Today's challenge on Home: theme, level, the EN · ES pill (a check on a language done
/// today), "See calendar" and Play, which opens the game itself; once today's is done in
/// this language, only "See calendar" (1.1).
private struct DailyCard: View {
    @Binding var language: WordLanguage
    let onPlay: () -> Void
    let onCalendar: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.quietTheme) private var theme
    /// The EN · ES pill's width: Play takes the same, aligned under it.
    @State private var pillWidth: CGFloat = 100

    var body: some View {
        let today = app.todayKey
        let done = Set(WordLanguage.allCases.filter { app.isCompleted(today, $0) })
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Daily challenge")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .opacity(0.8)
                    Text("\(app.theme(forDay: today)?.localizedName ?? "") · \(Text(DailyChallenge.level(forDayKey: today).title))")
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                    status(done)
                        .font(.footnote)
                        .opacity(0.85)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 4) {
                        Image(systemName: "flame.fill")
                        Text(app.currentStreak, format: .number)
                    }
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(app.currentStreak)-day streak"))
                    LanguagePill(language: $language, done: done, onPrimary: true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pillWidth = $0 }
                }
            }
            // Not done today in this language: "See calendar" (secondary, the rest of the
            // row) and "Play" (primary, as wide as the EN · ES pill, right under it). Done:
            // only "See calendar", the whole row (1.1, 2026-12-04).
            HStack(spacing: 10) {
                calendarButton
                if !done.contains(language) { playButton }
            }
        }
        .foregroundStyle(theme.onPrimary)
        .padding(18)
        .background(theme.primaryFill, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// Secondary: the translucent track of the pill, text in `onPrimary`.
    private var calendarButton: some View {
        Button(action: onCalendar) {
            Text("See calendar")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(theme.onPrimary.opacity(0.18), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeCalendar")
    }

    /// Primary: filled in `onPrimary`, Play or Continue (a day left halfway).
    private var playButton: some View {
        let today = app.todayKey
        return Button(action: onPlay) {
            Group {
                if app.isPreparing {
                    ProgressView().tint(theme.primaryFill)
                } else {
                    Text(app.isInProgress(today, language) ? "Continue" : "Play")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .font(.headline)
            .foregroundStyle(theme.primaryFill)
            .padding(.horizontal, 6)
            .frame(width: pillWidth)
            .frame(minHeight: 46)
            .background(theme.onPrimary, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(app.isPreparing)
        .accessibilityIdentifier("homePlay")
    }

    private func status(_ done: Set<WordLanguage>) -> Text {
        if done.count == 2 { return Text("Done in both languages") }
        if let one = done.first, let other = WordLanguage.allCases.first(where: { $0 != one }) {
            return Text("\(Text(one.name)) done · \(Text(other.name)) to go")
        }
        return Text(language.wordsTitle)
    }
}

/// The game `AppModel` has on screen.
private struct ActiveGameView: View {
    @Environment(AppModel.self) private var app
    let onNewGame: () -> Void
    let onHome: () -> Void

    var body: some View {
        if let game = app.activeGame, let kind = app.activeKind {
            GameView(model: game, kind: kind, bestScore: app.bestAtStart, unlocked: app.unlockedThisGame,
                     newAlbumWords: app.newAlbumWords, onNewGame: onNewGame, onRestart: { app.restart() }, onHome: onHome)
                .id(ObjectIdentifier(game))
                .onDisappear { app.leftGame() }
                .overlay(alignment: .top) {
                    if let achievement = app.pendingUnlocks.first, !game.session.isWon {
                        UnlockBanner(achievement: achievement)
                            .id(achievement)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .task(id: achievement) {
                                try? await Task.sleep(for: .seconds(2.5))
                                withAnimation(.quiet) { app.dismissUnlock(achievement) }
                            }
                    }
                }
                .animation(.quiet, value: app.pendingUnlocks)
                .onChange(of: game.session.isWon) { _, won in
                    if won { app.pendingUnlocks.forEach(app.dismissUnlock) }
                }
        }
    }
}

/// "Achievement unlocked" during play.
private struct UnlockBanner: View {
    let achievement: Achievement
    @Environment(\.quietTheme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: achievement.systemImage)
                .foregroundStyle(theme.onPrimary)
                .frame(width: 36, height: 36)
                .background(theme.primaryFill, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Achievement unlocked").font(.caption).foregroundStyle(theme.muted)
                Text(achievement.title).font(.headline).foregroundStyle(theme.ink)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(theme.surface, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }
}
