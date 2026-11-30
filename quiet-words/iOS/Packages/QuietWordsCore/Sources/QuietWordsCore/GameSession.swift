import QuietCore

/// Points per action. Values from the brief; kept here so they're easy to tune.
public struct Scoring: Hashable, Codable, Sendable {
    public var perLetter = 10
    /// Before 1.1 a guess was worth a flat 100. Kept so saved games decode; the bonus is now
    /// `hiddenGuessPoints(left:total:)`.
    public var hiddenGuessed = 100
    public var hiddenRevealed = 30
    public var hint = 30
    /// Up to +50 % of the word points, falling linearly to 0 at the level's target time.
    public var maxTimeBonusPercent = 50

    public static let standard = Scoring()
    /// "In the Red" (hidden achievement), free play only: a hint costs one letter instead of
    /// three, the family's 10 → 3 cut rounded to Words' letter value (2026-11-09). Daily
    /// challenges, today's or past, always use `.standard`.
    public static let cheapHints = Scoring(hint: 10)

    public init(hint: Int = 30) {
        self.hint = hint
    }

    public func points(for word: Word) -> Int { perLetter * word.count }

    /// On top of the reveal's 30, a guess earns up to 170 more, shrinking with each word found
    /// (2026-11-29): round(30 + 170 × left / total), ~200 at the start, 30 near the end.
    public static let hiddenGuessExtra = 170

    public func hiddenGuessPoints(left: Int, total: Int) -> Int {
        guard total > 0 else { return hiddenRevealed }
        let left = min(max(left, 0), total)
        // Rounded half up, in integers (the Android port does the same).
        return hiddenRevealed + (2 * Self.hiddenGuessExtra * left + total) / (2 * total)
    }

    public func targetSeconds(_ level: Level) -> Int {
        switch level {
        case .gentle: 180
        case .medium: 300
        case .hard: 480
        case .veryHard: 720
        }
    }

    public func timeBonus(wordPoints: Int, seconds: Int, level: Level) -> Int {
        let target = targetSeconds(level)
        let left = max(0, target - seconds)
        return wordPoints * maxTimeBonusPercent * left / (target * 100)
    }
}

/// A game from the first word to the last: found words, hints, the hidden word and the score.
public struct GameSession: Codable, Hashable, Sendable {
    public enum Mode: Hashable, Codable, Sendable {
        case free
        case daily(dayKey: String)
    }

    public enum HiddenState: String, Hashable, Codable, Sendable {
        /// Still hidden.
        case unknown
        /// Guessed before the last word.
        case guessed
        /// Shown when the last word was found.
        case revealed
    }

    /// Something worth reacting to (feedback, achievements, the album).
    public enum Event: Hashable, Sendable {
        case found(index: Int, points: Int)
        /// A word found before.
        case alreadyFound(index: Int)
        /// A straight line that isn't a word.
        case miss
        case hint(index: Int, cell: Int)
        case guessRight(points: Int)
        case guessWrong(triesLeft: Int)
        case won(GameSummary)
    }

    public static let guessTries = 3

    public let mode: Mode
    public let themeID: String
    public let level: Level
    public let board: Board
    public let scoring: Scoring
    /// Placement indices in the order they were found.
    public private(set) var found: [Int] = []
    /// Placements whose first letter a hint lit (until found).
    public private(set) var hinted: [Int] = []
    public private(set) var hintsUsed = 0
    public private(set) var guessesLeft = GameSession.guessTries
    public private(set) var hiddenState = HiddenState.unknown
    /// What the guess earned (1.1: it depends on the words left). Nil in games saved before.
    public private(set) var hiddenGuessedPoints: Int?
    public private(set) var elapsedSeconds = 0
    /// Set when the game ends.
    public private(set) var timeBonus: Int?

    public init(mode: Mode, themeID: String, level: Level, board: Board, scoring: Scoring = .standard) {
        self.mode = mode
        self.themeID = themeID
        self.level = level
        self.board = board
        self.scoring = scoring
    }

    public var language: WordLanguage { board.language }
    public var isWon: Bool { found.count == board.placements.count }
    public var hasPlayed: Bool { !found.isEmpty || hintsUsed > 0 || guessesLeft < Self.guessTries }
    public var isDaily: Bool { if case .daily = mode { true } else { false } }
    public var dayKey: String? { if case .daily(let key) = mode { key } else { nil } }

    public var wordPoints: Int { found.reduce(0) { $0 + scoring.points(for: board.placements[$1].word) } }
    public var hiddenPoints: Int {
        switch hiddenState {
        case .unknown: 0
        case .guessed: hiddenGuessedPoints ?? scoring.hiddenGuessed
        case .revealed: scoring.hiddenRevealed
        }
    }
    public var hintCost: Int { hintsUsed * scoring.hint }
    /// Can go below zero: hints always cost, like in the rest of the family ("In the Red").
    public var score: Int { wordPoints + hiddenPoints + (timeBonus ?? 0) - hintCost }

    public func isFound(_ index: Int) -> Bool { found.contains(index) }

    /// Cells of every found word (the marker layer).
    public var foundCells: Set<Int> {
        Set(found.flatMap { board.placements[$0].cells(side: board.side) })
    }

    /// First letters lit by hints, for words not found yet.
    public var hintCells: [Int] {
        hinted.filter { !isFound($0) }.compactMap { board.placements[$0].cells(side: board.side).first }
    }

    /// What a right guess earns now: less with every word found.
    public var guessPoints: Int {
        scoring.hiddenGuessPoints(left: board.placements.count - found.count, total: board.placements.count)
    }

    // MARK: Progressive reveal (2026-11-29)

    /// Every 3 words found, one more letter of the hidden word shows in its slot.
    public static let wordsPerHiddenLetter = 3

    /// The order the letters show in: fixed by the board (its letters + "#hidden"), so a
    /// daily shows them in the same order for everyone.
    public var hiddenRevealOrder: [Int] {
        var rng = SeededRandom(seed: FNV1a.hash(board.letters.joined() + "#hidden"))
        return Generator.shuffled(Array(0..<board.hidden.count), &rng)
    }

    /// Positions of the hidden word shown so far: every one once guessed or revealed; before,
    /// one per 3 words found, never more than length − 2.
    public var hiddenShownPositions: Set<Int> {
        let length = board.hidden.count
        guard hiddenState == .unknown else { return Set(0..<length) }
        let count = min(found.count / Self.wordsPerHiddenLetter, max(0, length - 2))
        return Set(hiddenRevealOrder.prefix(count))
    }

    /// The hidden word with the letters not shown yet as spaces.
    public var hiddenShown: String {
        let shown = hiddenShownPositions
        return String(board.hidden.enumerated().map { shown.contains($0.offset) ? $0.element : " " })
    }

    public mutating func tick() {
        guard !isWon else { return }
        elapsedSeconds += 1
    }

    // MARK: Playing

    /// A stroke from `start` to `end` (either way round). Nil if it isn't a straight line.
    @discardableResult
    public mutating func select(from start: Int, to end: Int) -> [Event]? {
        guard !isWon, start != end, board.line(from: start, to: end) != nil else { return nil }
        guard let index = board.placement(from: start, to: end) else { return [.miss] }
        guard !isFound(index) else { return [.alreadyFound(index: index)] }
        found.append(index)
        var events: [Event] = [.found(index: index, points: scoring.points(for: board.placements[index].word))]
        if isWon { events.append(finish()) }
        return events
    }

    /// Lights the first letter of a word not found yet. Costs points even below zero (the
    /// game's `scoring`: dailies always `.standard`).
    @discardableResult
    public mutating func hint() -> Event? {
        guard !isWon else { return nil }
        let candidates = board.placements.indices.filter { !isFound($0) && !hinted.contains($0) }
        guard let index = candidates.first else { return nil }
        hinted.append(index)
        hintsUsed += 1
        return .hint(index: index, cell: board.placements[index].cells(side: board.side)[0])
    }

    /// Guesses the hidden word: 3 tries per game, a miss costs nothing.
    @discardableResult
    public mutating func guess(_ text: String) -> Event? {
        guard !isWon, hiddenState == .unknown, guessesLeft > 0 else { return nil }
        if WordText.normalize(text, language: language) == board.hidden {
            let points = guessPoints
            hiddenGuessedPoints = points
            hiddenState = .guessed
            return .guessRight(points: points)
        }
        guessesLeft -= 1
        return .guessWrong(triesLeft: guessesLeft)
    }

    public var canGuess: Bool { !isWon && hiddenState == .unknown && guessesLeft > 0 }

    private mutating func finish() -> Event {
        if hiddenState == .unknown { hiddenState = .revealed }
        timeBonus = scoring.timeBonus(wordPoints: wordPoints, seconds: elapsedSeconds, level: level)
        return .won(GameSummary(score: score, seconds: elapsedSeconds, level: level, words: board.placements.count,
                                wordPoints: wordPoints, timeBonus: timeBonus ?? 0, hiddenGuessed: hiddenState == .guessed,
                                hintsUsed: hintsUsed, language: language, themeID: themeID,
                                foundLetters: board.placements.map(\.word.letters)))
    }

    // MARK: Test and screenshot support

    /// A game with these words already found (tests, demo, tutorial).
    public init(mode: Mode, themeID: String, level: Level, board: Board, found: [Int], elapsedSeconds: Int = 0) {
        self.init(mode: mode, themeID: themeID, level: level, board: board)
        self.found = found
        self.elapsedSeconds = elapsedSeconds
    }
}

/// How a game ended, for the summary, achievements and the album.
public struct GameSummary: Hashable, Codable, Sendable {
    public let score: Int
    public let seconds: Int
    public let level: Level
    public let words: Int
    public let wordPoints: Int
    public let timeBonus: Int
    public let hiddenGuessed: Bool
    public let hintsUsed: Int
    public let language: WordLanguage
    public let themeID: String
    /// Board form of every word on the board (all found by then).
    public let foundLetters: [String]
}
