import Foundation
import Testing
@testable import Quiet_Words

/// The book next to a found word (2026-12-05, TestFlight 1.1 build 8: no word showed it).
/// A "no" from the system dictionary is not kept for the session: right after launch or while
/// a dictionary downloads it can say "no" to everything. A "yes" is kept.
@MainActor
@Suite(.serialized) struct LookUpTests {
    init() { SystemDictionary.reset() }

    @Test func aNoIsAskedAgainLater() {
        var answers = [false, true]
        var calls = 0
        var clock = Date(timeIntervalSince1970: 0)
        let (lookup, now) = (SystemDictionary.lookup, SystemDictionary.now)
        SystemDictionary.lookup = { _ in calls += 1; return answers.isEmpty ? true : answers.removeFirst() }
        SystemDictionary.now = { clock }
        defer { SystemDictionary.lookup = lookup; SystemDictionary.now = now; SystemDictionary.reset() }
        #expect(!SystemDictionary.hasDefinition("Marea"))
        // Within the short lifetime of a "no", not asked again.
        #expect(!SystemDictionary.hasDefinition("Marea"))
        #expect(calls == 1)
        clock += SystemDictionary.negativeLifetime + 0.1
        #expect(SystemDictionary.hasDefinition("Marea"))
        #expect(calls == 2)
    }

    @Test func aYesIsKept() {
        var calls = 0
        let lookup = SystemDictionary.lookup
        SystemDictionary.lookup = { _ in calls += 1; return true }
        defer { SystemDictionary.lookup = lookup; SystemDictionary.reset() }
        #expect(SystemDictionary.hasDefinition("León marino"))
        #expect(SystemDictionary.hasDefinition("León marino"))
        #expect(calls == 1)
    }
}
