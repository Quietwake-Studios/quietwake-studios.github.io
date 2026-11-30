import Testing
@testable import QuietWordsCore

@Suite struct SessionTests {
    func session(_ level: Level = .medium) -> GameSession {
        let words = ThemeLibrary.shared.theme("ocean")!.words(.en)!
        let board = Generator.board(key: "session", pool: words.all, hidden: words.hidden, language: .en, level: level,
                                    blocklist: ThemeLibrary.shared.blocklist[.en]!)!
        return GameSession(mode: .free, themeID: "ocean", level: level, board: board)
    }

    func ends(_ s: GameSession, _ i: Int) -> (Int, Int) {
        let cells = s.board.placements[i].cells(side: s.board.side)
        return (cells.first!, cells.last!)
    }

    @Test func findsAWordEitherWay() {
        var s = session()
        let (a, b) = ends(s, 0)
        let points = s.board.placements[0].word.count * 10
        #expect(s.select(from: b, to: a) == [.found(index: 0, points: points)])
        #expect(s.select(from: a, to: b) == [.alreadyFound(index: 0)])
        #expect(s.score == points)
    }

    @Test func missesAndBadLines() {
        var s = session()
        let side = s.board.side
        #expect(s.select(from: 0, to: 2 * side + 1) == nil)          // not straight
        #expect(s.select(from: 0, to: 0) == nil)
        let (a, b) = ends(s, 0)
        let shorter = s.board.line(from: a, to: b)!.dropLast().last!
        #expect(s.select(from: a, to: shorter) == [.miss])
        #expect(s.found.isEmpty)
    }

    @Test func hintsCostEvenBelowZero() {
        var s = session()
        guard case .hint(let index, let cell) = s.hint() else { Issue.record("no hint"); return }
        #expect(cell == s.board.placements[index].cells(side: s.board.side).first)
        #expect(s.hintCells == [cell])
        #expect(s.score == -30)
        let (a, b) = ends(s, index)
        s.select(from: a, to: b)
        #expect(s.hintCells.isEmpty)
        #expect(s.score == s.board.placements[index].word.count * 10 - 30)
    }

    @Test func threeGuessesForTheHiddenWord() {
        var s = session()
        #expect(s.guess("nope") == .guessWrong(triesLeft: 2))
        // Nothing found yet: 30 + 170.
        #expect(s.guess(s.board.hidden.lowercased()) == .guessRight(points: 200))
        #expect(s.score == 200)
        #expect(s.hiddenState == .guessed)
        #expect(s.guess("again") == nil)
        var t = session()
        for left in [2, 1, 0] { #expect(t.guess("x") == .guessWrong(triesLeft: left)) }
        #expect(!t.canGuess)
    }

    @Test func lastWordRevealsAndScores() {
        var s = session(.gentle)
        for _ in 0..<60 { s.tick() }                      // 1 min of a 3 min target
        var last: [GameSession.Event] = []
        for i in s.board.placements.indices {
            let (a, b) = ends(s, i)
            last = s.select(from: a, to: b)!
        }
        #expect(s.isWon && s.hiddenState == .revealed)
        let words = s.board.placements.reduce(0) { $0 + $1.word.count * 10 }
        let bonus = words * 50 * 120 / (180 * 100)
        #expect(s.timeBonus == bonus)
        #expect(s.score == words + bonus + 30)
        guard case .won(let summary) = last.last else { Issue.record("no win"); return }
        #expect(summary.score == s.score && !summary.hiddenGuessed && summary.foundLetters.count == s.board.placements.count)
        s.tick()
        #expect(s.elapsedSeconds == 60)
    }

    @Test func roundTripsThroughCodable() throws {
        var s = session()
        let (a, b) = ends(s, 1)
        s.select(from: a, to: b)
        s.hint()
        let data = try JSONEncoder().encode(s)
        #expect(try JSONDecoder().decode(GameSession.self, from: data) == s)
    }

    /// The guess bonus (2026-11-29): round(30 + 170 × left / total), rounded half up.
    @Test func guessBonusShrinksWithEachWord() {
        let scoring = Scoring.standard
        #expect(scoring.hiddenGuessPoints(left: 20, total: 20) == 200)
        #expect(scoring.hiddenGuessPoints(left: 10, total: 20) == 115)
        #expect(scoring.hiddenGuessPoints(left: 1, total: 20) == 39)      // 38.5 → 39
        #expect(scoring.hiddenGuessPoints(left: 1, total: 17) == 40)
        #expect(scoring.hiddenGuessPoints(left: 0, total: 17) == 30)
        var s = session()
        for i in 0..<5 {
            let (a, b) = ends(s, i)
            s.select(from: a, to: b)
        }
        let total = s.board.placements.count
        let expected = scoring.hiddenGuessPoints(left: total - 5, total: total)
        #expect(s.guessPoints == expected)
        #expect(s.guess(s.board.hidden) == .guessRight(points: expected))
        #expect(s.hiddenPoints == expected)
        // Keeps its value: finding more words doesn't change what the guess earned.
        let (a, b) = ends(s, 6)
        s.select(from: a, to: b)
        #expect(s.hiddenPoints == expected)
    }

    /// One letter of the hidden word every 3 words, in an order fixed by the board, never
    /// more than length − 2 before the end; all of it once revealed.
    @Test func hiddenLettersShowEveryThreeWords() {
        var s = session(.hard)
        let length = s.board.hidden.count
        #expect(s.hiddenRevealOrder == session(.hard).hiddenRevealOrder)
        #expect(Set(s.hiddenRevealOrder) == Set(0..<length))
        #expect(s.hiddenShownPositions.isEmpty && s.hiddenShown == String(repeating: " ", count: length))
        var shown: [Set<Int>] = []
        for i in s.board.placements.indices.dropLast() {
            let (a, b) = ends(s, i)
            s.select(from: a, to: b)
            shown.append(s.hiddenShownPositions)
        }
        for (k, positions) in shown.enumerated() {
            let words = k + 1
            #expect(positions.count == min(words / 3, length - 2))
            #expect(positions == Set(s.hiddenRevealOrder.prefix(positions.count)))
        }
        let partial = s.hiddenShown
        for position in shown.last! {
            let index = s.board.hidden.index(s.board.hidden.startIndex, offsetBy: position)
            #expect(partial[index] == s.board.hidden[index])
        }
        let (a, b) = ends(s, s.board.placements.count - 1)
        s.select(from: a, to: b)
        #expect(s.hiddenState == .revealed && s.hiddenShown == s.board.hidden)
    }

    /// Games saved before 1.1 (a flat 100 for the guess, no stored value) still decode.
    @Test func oldGuessedGamesKeepTheirPoints() throws {
        var s = session()
        s.guess(s.board.hidden)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as! [String: Any]
        json.removeValue(forKey: "hiddenGuessedPoints")
        let old = try JSONDecoder().decode(GameSession.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.hiddenGuessedPoints == nil && old.hiddenPoints == 100)
    }

    /// "In the Red": a hint costs one letter (10) in a game started with `.cheapHints`; the
    /// scoring travels with the saved game.
    @Test func cheapHints() throws {
        let base = session()
        var s = GameSession(mode: .free, themeID: base.themeID, level: base.level, board: base.board, scoring: .cheapHints)
        s.hint()
        s.hint()
        #expect(s.score == -20)
        let decoded = try JSONDecoder().decode(GameSession.self, from: JSONEncoder().encode(s))
        #expect(decoded.scoring == .cheapHints && decoded.score == -20)
        #expect(Scoring.standard.hint == 30)
    }
}

import Foundation
