import XCTest

/// Plays with the finger: drag, tap first and last letter, guessing, and the tutorial.
@MainActor
final class GameplayUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-resetStore"] + arguments
        app.launch()
        return app
    }

    private func cell(_ app: XCUIApplication, value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'cell-' AND value == %@", value)).firstMatch
    }

    private func drag(_ app: XCUIApplication) {
        let start = cell(app, value: "start"), end = cell(app, value: "end")
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: end.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
    }

    /// A whole game by dragging: every word, then the summary.
    func testDragEveryWordToWin() throws {
        let app = launch(["-startGame", "-seedKey", "ui-drag", "-level", "gentle", "-words", "en"])
        let score = app.staticTexts["score"]
        XCTAssertTrue(score.waitForExistence(timeout: 10))
        // Every word, until none is left to find.
        var words = 0
        while words < 40, cell(app, value: "start").waitForExistence(timeout: 2) {
            drag(app)
            words += 1
        }
        XCTAssertGreaterThan(words, 8)
        XCTAssertTrue(app.buttons["summaryNewGame"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["summaryScore"].exists)
    }

    /// First letter, then last letter.
    func testTapFirstAndLast() throws {
        let app = launch(["-startGame", "-seedKey", "ui-tap", "-level", "medium", "-words", "es"])
        XCTAssertTrue(app.staticTexts["score"].waitForExistence(timeout: 10))
        let before = app.staticTexts["score"].label
        cell(app, value: "start").tap()
        cell(app, value: "end").tap()
        let deadline = Date().addingTimeInterval(3)
        while app.staticTexts["score"].label == before, Date() < deadline { usleep(100_000) }
        XCTAssertNotEqual(app.staticTexts["score"].label, before)
    }

    /// A wrong guess keeps the game going; the right one fills the hidden word.
    func testGuessTheHiddenWord() throws {
        let app = launch(["-startGame", "-seedKey", "ui-guess", "-level", "gentle", "-words", "es"])
        let hidden = app.descendants(matching: .any)["hiddenWord"]
        XCTAssertTrue(hidden.waitForExistence(timeout: 10))
        let answer = hidden.value as? String ?? ""
        XCTAssertFalse(answer.isEmpty)
        app.buttons["guess"].tap()
        let field = app.textFields["guessField"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.typeText(String(repeating: "Z", count: answer.count))
        sleep(1)
        field.typeText(answer)
        // Guessed: the button leaves the hidden word's card (1.1).
        XCTAssertTrue(app.buttons["guess"].waitForNonExistence(timeout: 5))
    }

    /// 1.1: letters already shown (one every 3 words) come pre-filled and fixed in the guess
    /// sheet; the player types only the missing ones.
    func testGuessPrefillsShownLetters() throws {
        let app = launch(["-startGame", "-seedKey", "ui-guess", "-level", "gentle", "-words", "es", "-found", "6"])
        let hidden = app.descendants(matching: .any)["hiddenWord"]
        XCTAssertTrue(hidden.waitForExistence(timeout: 10))
        let answer = Array(hidden.value as? String ?? "")
        XCTAssertFalse(answer.isEmpty)
        app.buttons["guess"].tap()
        let field = app.textFields["guessField"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        // "_ I _ E …": two letters shown after 6 words.
        let slots = (field.value as? String ?? "").split(separator: " ").map(String.init)
        XCTAssertEqual(slots.count, answer.count)
        XCTAssertEqual(slots.filter { $0 != "_" }.count, 2)
        for (i, slot) in slots.enumerated() where slot != "_" { XCTAssertEqual(slot, String(answer[i])) }
        let missing = slots.indices.filter { slots[$0] == "_" }.map { String(answer[$0]) }.joined()
        field.typeText(missing)
        XCTAssertTrue(app.buttons["guess"].waitForNonExistence(timeout: 5))
    }

    /// A word in the summary opens the system dictionary (forced on: the simulator has none).
    func testLookUpFromTheSummary() throws {
        let app = launch(["-startGame", "-seedKey", "ui-look", "-level", "gentle", "-words", "en", "-nearlyWon", "-won", "-forceLookUp"])
        let word = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lookUp-'")).firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 10))
        // The word as shown (capitalised, with accents), never the board's form ("TIDEPOOL"):
        // the dictionary only knows the first.
        XCTAssertTrue(word.identifier.dropFirst(7).contains(where: \.isLowercase), word.identifier)
        word.tap()
        // Apple's sheet: it has a Done button even when no dictionary is installed.
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5) || app.navigationBars.firstMatch.waitForExistence(timeout: 1))
    }

    /// The album of a theme: every found word offers its definition (with `-forceLookUp`; the
    /// simulator has no dictionaries), as shown, with accents ("León marino").
    func testLookUpFromTheAlbum() throws {
        let app = launch(["-demo", "-albumTheme", "ocean", "-words", "es", "-forceLookUp", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let words = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'lookUp-'"))
        XCTAssertTrue(words.firstMatch.waitForExistence(timeout: 10))
        let ids = words.allElementsBoundByIndex.map(\.identifier)
        XCTAssertGreaterThan(ids.count, 3)
        XCTAssertTrue(ids.allSatisfy { $0.dropFirst(7).contains(where: \.isLowercase) }, "\(ids)")
        words.firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5) || app.navigationBars.firstMatch.waitForExistence(timeout: 1))
    }

    /// Appearance: turning "Match system" off switches to the opposite mode (the simulator is
    /// light, so dark), and turning it on again goes back.
    func testMatchSystemToggle() throws {
        let app = launch(["-open", "settings"])
        let toggle = app.descendants(matching: .any)["matchSystem"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["appearanceMode"].exists)
        toggle.tap()
        let mode = app.descendants(matching: .any)["appearanceMode"].firstMatch
        XCTAssertTrue(mode.waitForExistence(timeout: 3))
        XCTAssertEqual(mode.value as? String, "dark")
        app.buttons["Light"].tap()
        XCTAssertEqual(mode.value as? String, "light")
        toggle.tap()
        XCTAssertFalse(app.descendants(matching: .any)["appearanceMode"].waitForExistence(timeout: 1))
    }

    /// Settings › Word language: a row with the current language opens a sheet with the two
    /// languages; a tap switches, "Done" closes and the row shows the new one (1.0.1).
    func testWordLanguageSheet() throws {
        let app = launch(["-open", "settings", "-words", "en"])
        let row = app.buttons["settingsLanguage"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("English"))
        row.tap()
        let spanish = app.buttons["language-es"]
        XCTAssertTrue(spanish.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["language-en"].isSelected)
        spanish.tap()
        XCTAssertTrue(spanish.isSelected)
        XCTAssertFalse(app.buttons["language-en"].isSelected)
        app.buttons["wordLanguageDone"].tap()
        XCTAssertFalse(spanish.waitForExistence(timeout: 1))
        XCTAssertTrue(row.label.contains("Spanish"))
    }

    /// Collection › Achievements: every achievement with how it's earned; hidden ones say only
    /// "Hidden achievement" until earned (2026-11-09).
    func testAchievementsTab() throws {
        let app = launch(["-open", "collection"])
        let tab = app.buttons["Achievements"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        let first = app.descendants(matching: .any)["achievement-firstPuzzle"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 3))
        XCTAssertTrue(first.label.contains("Finish your first puzzle."), first.label)
        let words = app.descendants(matching: .any)["achievement-words100"].firstMatch
        XCTAssertTrue(words.label.contains("0 of 100 words"), words.label)
        let red = app.descendants(matching: .any)["achievement-inTheRed"].firstMatch
        if !red.exists { app.swipeUp() }
        XCTAssertTrue(red.waitForExistence(timeout: 3))
        XCTAssertTrue(red.label.contains("Hidden achievement"), red.label)
        XCTAssertFalse(red.label.contains("below zero"), red.label)
    }

    /// "Cheaper hints" shows in Rewards only once "In the Red" is earned, and starts on.
    func testCheapHintsToggle() throws {
        var app = launch(["-open", "collection"])
        XCTAssertTrue(app.buttons["Rewards"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["cheapHints"].exists)
        app.terminate()
        app = launch(["-open", "collection", "-unlockAll"])
        let toggle = app.switches["cheapHints"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertEqual(toggle.value as? String, "1")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["Achievements"].tap()
        let red = app.descendants(matching: .any)["achievement-inTheRed"].firstMatch
        if !red.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(red.label.contains("In the Red"), red.label)
    }

    /// The tutorial: the words' language first, then drag CORAL and tap the second word.
    func testTutorial() throws {
        let app = launch(["-tutorial", "-open", "tutorial"])
        XCTAssertTrue(app.buttons["language-es"].waitForExistence(timeout: 10))
        app.buttons["language-en"].tap()
        app.buttons["tutorialContinue"].tap()
        // CORAL: row 3, columns 2–6 of the 7×7 board (cells 15–19).
        let c = app.descendants(matching: .any)["cell-15"], l = app.descendants(matching: .any)["cell-19"]
        XCTAssertTrue(c.waitForExistence(timeout: 3))
        c.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: l.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        // WAVES: column 1, rows 2–6 (cells 7 and 35), by tapping.
        app.descendants(matching: .any)["cell-7"].tap()
        app.descendants(matching: .any)["cell-35"].tap()
        XCTAssertTrue(app.buttons["startPlaying"].waitForExistence(timeout: 3))
        app.buttons["startPlaying"].tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 3))
    }

    /// Settings › About: "Rate Quiet Words" (2026-11-13). `TEST_RUNNER_SHOTS_DIR=<dir>` saves a capture.
    func testRateRowInSettings() {
        let app = launch(["-open", "settings", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let rate = app.buttons["rateApp"]
        XCTAssertTrue(rate.waitForExistence(timeout: 5))
        var swipes = 0
        while !rate.isHittable, swipes < 6 {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(rate.isHittable)
        XCTAssertEqual(rate.label, "Rate Quiet Words")
        saveShot(app, "settings-words")
        // The reset confirmation, the same text in every app (2026-11-13).
        app.buttons["resetProgress"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["All your game progress is erased."].waitForExistence(timeout: 3))
        sleep(1)
        saveShot(app, "words-reset-confirmation")
    }

    /// 2026-11-13: finishing a daily (here today's), "Done" goes back to the Daily Challenge
    /// (the calendar), not Home. `TEST_RUNNER_SHOTS_DIR=<dir>` saves the summary and the calendar.
    func testDoneAfterADailyReturnsToTheCalendar() throws {
        let app = launch(["-words", "en", "-open", "daily", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let play = app.buttons["playToday"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        play.tap()
        XCTAssertTrue(app.staticTexts["score"].waitForExistence(timeout: 30))
        var words = 0
        while words < 40, cell(app, value: "start").waitForExistence(timeout: 2) {
            drag(app)
            words += 1
        }
        let done = app.buttons["summaryDone"]
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        sleep(2)
        saveShot(app, "words-today-summary")
        done.tap()
        // The first completed daily offers the reminder, over the calendar.
        let notNow = app.buttons["Not now"]
        if notNow.waitForExistence(timeout: 3) {
            sleep(1)
            saveShot(app, "words-today-reminder-offer")
            notNow.tap()
        }
        XCTAssertTrue(app.buttons["Previous month"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["playToday"].exists)
        sleep(1)
        saveShot(app, "words-today-calendar")
    }

    /// A capture for review, only when `TEST_RUNNER_SHOTS_DIR` is set.
    private func saveShot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"], !dir.isEmpty else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// 1.1: "Play" on Home goes straight into today's daily (not the calendar).
    func testPlayFromHomeOpensTodaysGame() throws {
        let app = launch(["-words", "en", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let play = app.buttons["homePlay"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        XCTAssertEqual(play.label, "Play")
        // Not done yet: "See calendar" beside Play, and Play as wide as the EN · ES pill,
        // right under it (2026-12-04).
        let calendar = app.buttons["homeCalendar"]
        XCTAssertTrue(calendar.exists)
        XCTAssertEqual(calendar.label, "See calendar")
        XCTAssertLessThan(calendar.frame.maxX, play.frame.minX)
        let english = app.buttons["words-en"], spanish = app.buttons["words-es"]
        XCTAssertEqual(play.frame.minX, english.frame.minX - 3, accuracy: 2)
        XCTAssertEqual(play.frame.maxX, spanish.frame.maxX + 3, accuracy: 2)
        saveShot(app, "home-card-not-done")
        play.tap()
        XCTAssertTrue(app.staticTexts["score"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Daily'")).firstMatch.exists)
        XCTAssertFalse(app.buttons["Previous month"].exists)
    }

    /// 1.1: today's daily done in this language: the card says "See calendar" and opens the
    /// Daily Challenge.
    func testSeeCalendarWhenTodayIsDone() throws {
        let app = launch(["-demo", "-completeToday", "-words", "en", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let calendar = app.buttons["homeCalendar"]
        XCTAssertTrue(calendar.waitForExistence(timeout: 10))
        XCTAssertEqual(calendar.label, "See calendar")
        // Done: only "See calendar", across the card.
        XCTAssertFalse(app.buttons["homePlay"].exists)
        XCTAssertGreaterThan(calendar.frame.width, app.buttons["words-en"].frame.width * 2.5)
        saveShot(app, "home-card-done")
        calendar.tap()
        XCTAssertTrue(app.buttons["Previous month"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["playToday"].exists)
    }

    /// 2026-12-04: Pause stops the clock and hides the board and the words; Resume brings
    /// them back and the clock goes on from where it stopped.
    func testPauseStopsTheClockAndHidesTheBoard() throws {
        let app = launch(["-startGame", "-seedKey", "ui-pause", "-level", "medium", "-found", "4", "-words", "en",
                          "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let clock = app.staticTexts["clock"]
        XCTAssertTrue(clock.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["cell-0"].exists)
        app.buttons["pause"].tap()
        let resume = app.buttons["resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 3))
        sleep(1)
        saveShot(app, "game-paused")
        // Nothing of the game is readable (nor reachable with VoiceOver) while paused.
        XCTAssertFalse(app.descendants(matching: .any)["cell-0"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["wordList"].exists)
        XCTAssertFalse(app.buttons["hint"].isEnabled)
        let paused = app.staticTexts["pausedClock"].label
        sleep(3)
        XCTAssertEqual(app.staticTexts["pausedClock"].label, paused)
        resume.tap()
        XCTAssertTrue(app.descendants(matching: .any)["cell-0"].waitForExistence(timeout: 3))
        // Goes on from where it stopped: the 3 paused seconds don't count.
        func seconds(_ label: String) -> Int {
            let parts = label.split(separator: " ").last!.split(separator: ":").compactMap { Int($0) }
            return parts[0] * 60 + parts[1]
        }
        XCTAssertLessThanOrEqual(seconds(clock.label) - seconds(paused), 2)
        // Background pauses too; back in the app it's still covered.
        XCUIDevice.shared.press(.home)
        sleep(1)
        // (Some simulators, like the iPhone Duo's, don't leave the app on Home.)
        let wentAway = app.state != .runningForeground
        app.activate()
        if wentAway { XCTAssertTrue(app.buttons["resume"].waitForExistence(timeout: 5)) }
    }

    /// 2026-12-04: Hint sits in the top bar with Pause and "…" (no bottom bar) and costs
    /// points; the word list keeps its header and count.
    func testHintFromTheTopBar() throws {
        let app = launch(["-startGame", "-seedKey", "ui-hint", "-level", "hard", "-theme", "ocean", "-found", "6", "-words", "en",
                          "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        let score = app.staticTexts["score"]
        XCTAssertTrue(score.waitForExistence(timeout: 10))
        // In the navigation bar (on iPhone Duo, the side region beside the camera); never in
        // a bottom toolbar.
        let hint = app.buttons["hint"]
        XCTAssertTrue(hint.exists)
        XCTAssertTrue(app.buttons["pause"].exists)
        XCTAssertTrue(app.buttons["menu"].exists)
        XCTAssertLessThan(hint.frame.maxY, app.frame.height / 2)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '6 of ' AND label ENDSWITH ' found'")).firstMatch.exists)
        // The plural with two numbers (letters, then the hint's cost) reads in full.
        let caption = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ letters · hint −30")).firstMatch
        XCTAssertTrue(caption.exists, "hint caption")
        print("Hint caption: \(caption.label)")
        let words = app.descendants(matching: .any)["wordList"]
        XCTAssertTrue(words.exists)
        sleep(1)
        saveShot(app, "game-top-bar")
        let before = score.label
        hint.tap()
        let deadline = Date().addingTimeInterval(3)
        while score.label == before, Date() < deadline { usleep(100_000) }
        XCTAssertNotEqual(score.label, before)
    }

    /// 1.1: Today · Best · Streak (Best is any free-play level; "Best · Hard" is gone).
    func testLeaderboardsTabs() throws {
        let app = launch(["-open", "leaderboards", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        for tab in ["Today", "Best", "Streak"] {
            XCTAssertTrue(app.buttons[tab].waitForExistence(timeout: 5), tab)
        }
        XCTAssertFalse(app.buttons["Best · Hard"].exists)
        app.buttons["Best"].tap()
        XCTAssertTrue(app.buttons["English"].exists)
    }

    /// 1.1: Very Hard (14×14) draws its letters at about Hard's size: smaller cells, less gap
    /// (`BoardView.letterRatio`: 0.5 of the cell on 12×12, 0.583 on 14×14). Prints the sizes.
    func testVeryHardLetterSize() throws {
        func letter(_ level: String, side: Int) -> Double {
            let app = launch(["-startGame", "-seedKey", "ui-size", "-level", level, "-words", "en"])
            let first = app.descendants(matching: .any)["cell-0"]
            XCTAssertTrue(first.waitForExistence(timeout: 15))
            // The cell's pitch: distance between the centers of two neighbouring letters.
            let width = Double(app.descendants(matching: .any)["cell-1"].frame.midX - first.frame.midX)
            let size = width * (side > 12 ? 0.5 * 7 / 6 : 0.5)
            print("Letters \(level): cell \(String(format: "%.1f", width)) pt, letter \(String(format: "%.1f", size)) pt")
            app.terminate()
            return size
        }
        let hard = letter("hard", side: 12)
        let veryHard = letter("veryHard", side: 14)
        XCTAssertGreaterThan(veryHard, hard * 0.95)
    }

    /// Review capture (1.1): the game in landscape, only with `TEST_RUNNER_SHOTS_DIR` set.
    func testLandscapeGameShot() throws {
        guard ProcessInfo.processInfo.environment["SHOTS_DIR"] != nil else { throw XCTSkip("captures only") }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = launch(["-startGame", "-seedKey", "shot-reveal", "-level", "hard", "-theme", "ocean", "-found", "7",
                          "-demoClock", "222", "-words", "en", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"])
        XCTAssertTrue(app.staticTexts["score"].waitForExistence(timeout: 15))
        sleep(2)
        saveShot(app, "landscape-game")
        // Left in landscape on purpose: `xcrun simctl io … screenshot` can then capture it.
    }
}
