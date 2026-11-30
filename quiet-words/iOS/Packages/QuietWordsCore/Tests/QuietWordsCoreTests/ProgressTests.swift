import Foundation
import Testing
@testable import QuietWordsCore

@Suite struct ProgressTests {
    func summary(level: Level = .gentle, seconds: Int = 200, guessed: Bool = false, hints: Int = 0) -> GameSummary {
        GameSummary(score: 500, seconds: seconds, level: level, words: 10, wordPoints: 400, timeBonus: 0, hiddenGuessed: guessed,
                    hintsUsed: hints, language: .es, themeID: "ocean", foundLetters: [])
    }

    @Test func achievementsUnlockOnce() {
        var p = PlayerProgress()
        #expect(p.record(.won(summary(guessed: true), isFree: true)) == [.firstPuzzle, .inPlainSight])
        #expect(p.record(.won(summary(), isFree: true)).isEmpty)
        #expect(p.bestScore(.gentle, .es) == 500)
        #expect(p.record(.won(summary(level: .hard, seconds: 599), isFree: false)) == [.steadyHand])
        #expect(p.record(.wordsFound(99)) == [])
        #expect(p.record(.wordsFound(1)) == [.words100])
        #expect(p.record(.dailyCompleted(longestStreak: 7)) == [.habit])
        #expect(p.record(.bothLanguages) == [.bilingual])
        #expect(p.progress(of: .words1000) == 0.1)
    }

    /// "Two Weeks" (1.1): a 14-day streak, between Habit (7) and Consistency (30).
    @Test func twoWeeksAtFourteen() {
        var p = PlayerProgress()
        #expect(p.record(.dailyCompleted(longestStreak: 13)) == [.habit])
        #expect(p.progress(of: .twoWeeks) == 13.0 / 14.0)
        #expect(p.record(.dailyCompleted(longestStreak: 14)) == [.twoWeeks])
        #expect(p.record(.dailyCompleted(longestStreak: 30)) == [.consistency])
        #expect(Achievement.twoWeeks.target == 14 && !Achievement.twoWeeks.isHidden)
        #expect(Achievement.allCases.count == 12)
        #expect(Achievement(rawValue: "twoWeeks") == .twoWeeks)
    }

    /// A 1.0 profile with a best streak of 15 and no Two Weeks (it didn't exist): unlocked at
    /// launch, once; a merge bringing a longer streak does the same.
    @Test func reachedAchievementsUnlockRetroactively() throws {
        var p = try progress(bestStreak: 15, unlocked: ["habit"])
        #expect(p.bestStreak == 15 && !p.unlocked.contains(.twoWeeks))
        #expect(p.unlockReached() == [.twoWeeks])
        #expect(p.unlocked.contains(.twoWeeks) && p.unlockReached().isEmpty)
        var short = PlayerProgress()
        _ = short.record(.dailyCompleted(longestStreak: 5))
        var merged = short.merged(with: try progress(bestStreak: 31, unlocked: []))
        #expect(merged.unlockReached() == [.habit, .twoWeeks, .consistency])
    }

    /// The calendar's longest run counts too (Home's "Best streak" 14 means Two Weeks).
    @Test func calendarStreakUnlocksToo() throws {
        var p = try progress(bestStreak: 5, unlocked: [])
        #expect(p.unlockReached(longestStreak: 14) == [.habit, .twoWeeks])
        #expect(p.bestStreak == 14 && p.unlockReached(longestStreak: 3).isEmpty)
    }

    /// A saved progress (as a 1.0 device would have it): this best streak, these unlocked.
    func progress(bestStreak: Int, unlocked: [String]) throws -> PlayerProgress {
        var base = PlayerProgress()
        _ = base.record(.dailyCompleted(longestStreak: bestStreak))
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base)) as! [String: Any]
        json["unlocked"] = unlocked
        return try JSONDecoder().decode(PlayerProgress.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @Test func mergeKeepsTheMost() {
        var a = PlayerProgress(), b = PlayerProgress()
        _ = a.record(.wordsFound(50))
        _ = b.record(.wordsFound(120))
        _ = a.record(.won(summary(), isFree: true))
        let merged = a.merged(with: b)
        #expect(merged.wordsFound == 120 && merged.unlocked.contains(.firstPuzzle) && merged.unlocked.contains(.words100))
    }

    @Test func albumCountsByBoardFormPerLanguage() {
        let ocean = ThemeLibrary.shared.theme("ocean")!
        var album = Album()
        #expect(album.add(["CORAL", "OLA", "NOTAWORD"], theme: "ocean", language: .es) == 3)
        #expect(album.add(["CORAL"], theme: "ocean", language: .es) == 0)
        #expect(album.count(ocean, .es).found == 2)          // only words still in the list count
        #expect(album.count(ocean, .en).found == 0)
        let all = ocean.words(.en)!.all.map(\.letters)
        album.add(all, theme: "ocean", language: .en)
        #expect(album.isComplete(ocean, .en) && !album.isComplete(ocean, .es))
        #expect(album.total(.en, in: .shared).badges == 1)
        var other = Album()
        other.add(["MAREA"], theme: "ocean", language: .es)
        #expect(album.merged(with: other).count(ocean, .es).found == 2)
    }

    @Test func inTheRedIsHidden() {
        var p = PlayerProgress()
        #expect(p.record(.scoreChanged(0)).isEmpty)
        #expect(p.record(.scoreChanged(-30)) == [.inTheRed])
        #expect(p.record(.scoreChanged(-60)).isEmpty)
        #expect(Achievement.inTheRed.isHidden && Achievement.bilingual.isHidden && !Achievement.habit.isHidden)
    }

    @Test func mostAdvancedTheme() {
        var album = Album()
        #expect(album.bestThemeFraction(in: .shared) == 0)
        let ocean = ThemeLibrary.shared.theme("ocean")!
        let all = ocean.words(.es)!.all.map(\.letters)
        album.add(Array(all.prefix(all.count / 2)), theme: "ocean", language: .es)
        album.add(["STAR"], theme: "space", language: .en)
        let c = album.count(ocean, .es)
        #expect(album.bestThemeFraction(in: .shared) == Double(c.found) / Double(c.total))
    }
}
