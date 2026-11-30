import Foundation
import QuietCore
import QuietWordsCore
import Testing
@testable import Quiet_Words

/// The Rainbow marker (1.1): earned with "Two Weeks", seven colours in the order words are
/// found, filled behind the letters, which stay readable on every palette.
@Suite struct RainbowTests {
    @Test func earnedWithTwoWeeks() {
        #expect(Marker.rainbow.achievement == .twoWeeks)
        #expect(Achievement.twoWeeks.gameCenterID == "qw_daily_14")
        #expect(Achievement.twoWeeks.reward != nil)
        var progress = PlayerProgress()
        #expect(!Marker.rainbow.isUnlocked(in: progress))
        _ = progress.record(.dailyCompleted(longestStreak: 14))
        #expect(Marker.rainbow.isUnlocked(in: progress))
        // Every marker but the default needs an achievement, and no two share one.
        let earned = Marker.allCases.compactMap(\.achievement)
        #expect(earned.count == Marker.allCases.count - 1 && Set(earned).count == earned.count)
    }

    /// Red, orange, yellow, green, blue, indigo, violet, then red again; a new board starts at red.
    @Test func coloursCycleInFindingOrder() {
        let light = (0..<15).map { Marker.rainbowHex(order: $0, dark: false) }
        #expect(light[0] == "#C62828" && light[6] == "#8E24AA")
        #expect(light[7] == light[0] && light[14] == light[0])
        #expect(Set(light.prefix(7)).count == 7)
        #expect(Marker.rainbowHex(order: 2, dark: true) == "#FFD54F")
    }

    /// The letters stay legible on every fill: the colour at `rainbowFillOpacity` over the
    /// palette's background, against the palette's `ink`, at least 4.5:1 in light and dark.
    @Test func lettersReadOnEveryFill() {
        func blend(_ colour: String, _ background: String, _ alpha: Double) -> String {
            let (r, g, b) = Contrast.components(colour), (br, bg, bb) = Contrast.components(background)
            let mix = [(r, br), (g, bg), (b, bb)].map { Int(((alpha * $0.0 + (1 - alpha) * $0.1) * 255).rounded()) }
            return String(format: "#%02X%02X%02X", mix[0], mix[1], mix[2])
        }
        for palette in Palette.allCases {
            let background = palette.hex(.background), ink = palette.hex(.ink)
            for (index, colour) in Marker.rainbowHex.enumerated() {
                let light = Contrast.ratio(ink.light, blend(colour.light, background.light, Marker.rainbowFillOpacity(dark: false)))
                let dark = Contrast.ratio(ink.dark, blend(colour.dark, background.dark, Marker.rainbowFillOpacity(dark: true)))
                #expect(light >= 4.5, "\(palette) colour \(index) light \(light)")
                #expect(dark >= 4.5, "\(palette) colour \(index) dark \(dark)")
            }
        }
    }

    /// 1.1: a profile from 1.0 with a best streak of 15 and no Two Weeks gets it when the app
    /// opens: unlocked, saved, its banner pending once (and reported to Game Center on sync).
    @MainActor
    @Test func twoWeeksUnlocksAtLaunchForLongStreaks() throws {
        var base = PlayerProgress()
        _ = base.record(.dailyCompleted(longestStreak: 15))
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base)) as! [String: Any]
        json["unlocked"] = ["habit"]
        let old = try JSONDecoder().decode(PlayerProgress.self, from: JSONSerialization.data(withJSONObject: json))
        let persistence = PersistenceService(store: .inMemory)
        persistence.saveProfile(Profile(progress: old, album: Album()))
        let app = AppModel(persistence: persistence)
        #expect(app.progress.unlocked.contains(.twoWeeks))
        #expect(app.pendingUnlocks == [.twoWeeks])
        #expect(app.isUnlocked(Marker.rainbow))
        #expect(persistence.loadProfile().progress.unlocked.contains(.twoWeeks))
        // Next launch: nothing new.
        #expect(AppModel(persistence: persistence).pendingUnlocks.isEmpty)
    }
}
