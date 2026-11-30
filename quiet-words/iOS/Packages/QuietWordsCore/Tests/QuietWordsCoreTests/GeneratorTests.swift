import Foundation
import Testing
@testable import QuietWordsCore

@Suite struct GeneratorTests {
    let library = ThemeLibrary.shared

    func board(_ i: Int, _ level: Level, _ language: WordLanguage) -> Board? {
        let theme = library.themes[i % library.themes.count]
        let words = theme.words(language)!
        return Generator.board(key: "test-\(i)", pool: words.all, hidden: words.hidden, language: language, level: level,
                               blocklist: library.blocklist[language]!)
    }

    @Test func sameKeySameBoard() {
        for level in Level.allCases {
            #expect(board(7, level, .es) == board(7, level, .es))
            #expect(board(7, level, .es) != board(8, level, .es))
        }
    }

    @Test func boardsFollowTheLevel() {
        for level in Level.allCases {
            for language in WordLanguage.allCases {
                for i in 0..<20 {
                    let b = try! #require(board(i, level, language))
                    #expect(problems(b, level: level, blocklist: library.blocklist[language]!).isEmpty)
                    let range = switch level {
                    case .gentle: 8...20
                    case .medium: 13...24
                    case .hard: 14...28
                    case .veryHard: 18...36
                    }
                    #expect(range.contains(b.placements.count), "\(level) \(b.placements.count) words")
                    if level >= .hard { #expect(b.placements.filter { $0.word.group != .common }.count >= 3) }
                    if level == .gentle { #expect(b.placements.allSatisfy { $0.word.group == .common }) }
                }
            }
        }
    }

    /// 10,000 boards: none fails, every word reads once, no blocked word, the leftover
    /// letters spell the hidden word. Run with `swift test -c release`. In Debug (the Xcode
    /// scheme) it checks the first 1,000: all 10,000 took ~10 min there and hung app runs.
    @Test func tenThousandBoards() {
        #if DEBUG
        let count = 1_000
        #else
        let count = 10_000
        #endif
        var failures: [String] = []
        for i in 0..<count {
            let level = Level.allCases[i % 3]
            let language = WordLanguage.allCases[(i / 3) % 2]
            guard let b = board(i, level, language) else { failures.append("\(i) \(level) \(language): no board"); continue }
            let issues = problems(b, level: level, blocklist: library.blocklist[language]!)
            if !issues.isEmpty { failures.append("\(i): \(issues)") }
        }
        #expect(failures.isEmpty, "\(failures.prefix(10))")
    }

    /// Very Hard (2026-11-29, free play only): 1,000 boards, 14×14, every rule; reports the
    /// words per board and the time. In Debug (the Xcode scheme), 100.
    @Test func aThousandVeryHardBoards() {
        #if DEBUG
        let count = 100
        #else
        let count = 1_000
        #endif
        var failures: [String] = []
        var words: [Int] = []
        let start = Date()
        for i in 0..<count {
            let language = WordLanguage.allCases[i % 2]
            guard let b = board(i, .veryHard, language) else { failures.append("\(i) \(language): no board"); continue }
            let issues = problems(b, level: .veryHard, blocklist: library.blocklist[language]!)
            if !issues.isEmpty { failures.append("\(i): \(issues)") }
            if b.placements.filter({ $0.word.group != .common }).count < 3 { failures.append("\(i): fewer than 3 crafted/rare") }
            words.append(b.placements.count)
        }
        let ms = Date().timeIntervalSince(start) * 1000 / Double(count)
        let sorted = words.sorted()
        print("Very Hard: \(count) boards, \(String(format: "%.1f", ms)) ms per board, words min \(sorted.first ?? 0) median \(sorted.isEmpty ? 0 : sorted[sorted.count / 2]) max \(sorted.last ?? 0)")
        #expect(failures.isEmpty, "\(failures.prefix(10))")
    }

    /// Free play (2026-11-29): album words are picked with weight 1, new ones with 4. Same key
    /// and album → same board; with half the theme already found, boards show fewer of them.
    @Test func albumWordsArePickedLess() {
        let theme = library.theme("ocean")!
        let words = theme.words(.en)!
        let eligible = Generator.eligible(words.all, level: .medium, language: .en)
        let known = Set(eligible.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element.letters))
        func free(_ i: Int, _ known: Set<String>) -> Board? {
            Generator.board(key: "album-\(i)", pool: words.all, hidden: words.hidden, language: .en, level: .medium,
                            blocklist: library.blocklist[.en]!, known: known)
        }
        #expect(free(1, known) == free(1, known))
        let pool = Generator.weightedPool(eligible, known: known, size: 68, key: "k")
        #expect(pool == Generator.weightedPool(eligible, known: known, size: 68, key: "k"))
        #expect(Set(pool.map(\.letters)).count == pool.count)
        var withAlbum = 0, without = 0, total = 0
        for i in 0..<200 {
            let a = free(i, known)!, b = free(i, [])!
            #expect(problems(a, level: .medium, blocklist: library.blocklist[.en]!).isEmpty)
            withAlbum += a.placements.filter { known.contains($0.word.letters) }.count
            without += b.placements.filter { known.contains($0.word.letters) }.count
            total += a.placements.count
        }
        // Half the list is known: unweighted boards pick about half of them; weighted, about a fifth.
        let share = Double(withAlbum) / Double(total)
        print("Album weighting: known words \(withAlbum) of \(total) (\(String(format: "%.0f", share * 100)) %), unweighted \(without)")
        #expect(share < 0.32)
        #expect(withAlbum * 3 < without * 2)
    }

    /// The daily never passes the album: its boards don't depend on it (`DailyTests` keeps
    /// the references).
    @Test func emptyAlbumIsTheUnweightedBoard() {
        let words = library.theme("space")!.words(.es)!
        let a = Generator.board(key: "x", pool: words.all, hidden: words.hidden, language: .es, level: .hard,
                                blocklist: library.blocklist[.es]!)
        let b = Generator.board(key: "x", pool: words.all, hidden: words.hidden, language: .es, level: .hard,
                                blocklist: library.blocklist[.es]!, known: [])
        #expect(a == b)
    }

    /// Goal: under 30 ms per board on an old iPhone. A Mac in release does a Hard board in a
    /// few ms; this fails above 20 ms on average (150 ms in Debug, e.g. from the Xcode scheme).
    @Test func generationTime() {
        #if DEBUG
        let limit = 150.0
        #else
        let limit = 20.0
        #endif
        for level in Level.allCases {
            let start = Date()
            for i in 0..<100 { _ = board(i, level, .es) }
            let ms = Date().timeIntervalSince(start) * 10
            // Very Hard (14×14, free play only, built off the main thread): ~12 ms on a Mac in
            // release, so three times the limit.
            let levelLimit = level == .veryHard ? limit * 3 : limit
            #expect(ms < levelLimit, "\(level): \(ms) ms per board")
        }
    }
}
