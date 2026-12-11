import Foundation
import SwiftData
import Testing
@testable import VinylForAppleTV

/// Finds the test bundle, where the fixture store is.
private final class BundleMarker {}

struct HaloSettingsTests {
    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test func newInstallDefaultsMatchTheSpec() {
        let settings = HaloSettings()
        #expect(settings.gallery == .on)
        #expect(settings.trackList == .off)
        #expect(settings.coverView == .manual)
        #expect(settings.manualCoverHaloOn)
        #expect(settings.coverHaloIsOn)
    }

    @Test func upgraderWithAutoEngageOnKeepsTheDefaults() {
        let settings = HaloSettings.migrated(fromAutoEngage: true)
        #expect(settings == HaloSettings())
        #expect(settings.gallery == .on)
        #expect(settings.coverView == .manual)
        #expect(settings.manualCoverHaloOn)
    }

    @Test func upgraderWithAutoEngageOffGetsNoGalleryHaloAndAManualPillOff() {
        let settings = HaloSettings.migrated(fromAutoEngage: false)
        #expect(settings.gallery == .off)
        #expect(settings.trackList == .off)
        #expect(settings.coverView == .manual)
        #expect(!settings.manualCoverHaloOn)
        #expect(!settings.coverHaloIsOn)
    }

    @Test func coverHaloFollowsTheCoverViewChoice() {
        var settings = HaloSettings()
        settings.coverView = .on
        settings.manualCoverHaloOn = false
        #expect(settings.coverHaloIsOn)

        settings.coverView = .off
        settings.manualCoverHaloOn = true
        #expect(!settings.coverHaloIsOn)

        settings.coverView = .manual
        settings.manualCoverHaloOn = false
        #expect(!settings.coverHaloIsOn)
        settings.manualCoverHaloOn = true
        #expect(settings.coverHaloIsOn)
    }

    @Test func selectingACoverViewCyclesOnOffManual() {
        var settings = HaloSettings()
        settings.coverView = .on
        settings.cycleCoverView()
        #expect(settings.coverView == .off)
        settings.cycleCoverView()
        #expect(settings.coverView == .manual)
        settings.cycleCoverView()
        #expect(settings.coverView == .on)
    }

    // MARK: - The wait (#235)

    @Test func theWaitIsFifteenSecondsUntilChanged() {
        #expect(HaloSettings().wait == .fifteenSeconds)
        #expect(HaloSettings().wait.seconds == 15)
        #expect(HaloSettings.migrated(fromAutoEngage: false).wait == .fifteenSeconds)
    }

    @Test func theWaitsAreFiveFifteenThirtyAndSixtySeconds() {
        #expect(HaloSettings.Wait.allCases.map(\.seconds) == [5, 15, 30, 60])
        #expect(HaloSettings.Wait.allCases.map(\.displayName) == ["5 seconds", "15 seconds", "30 seconds", "1 minute"])
    }

    @Test func selectingTheWaitCyclesThroughAllFourAndRoundAgain() {
        var settings = HaloSettings()
        settings.cycleWait()
        #expect(settings.wait == .thirtySeconds)
        settings.cycleWait()
        #expect(settings.wait == .oneMinute)
        settings.cycleWait()
        #expect(settings.wait == .fiveSeconds)
        settings.cycleWait()
        #expect(settings.wait == .fifteenSeconds)
    }

    @Test func changingTheWaitLeavesTheSwitchesAlone() {
        var settings = HaloSettings.migrated(fromAutoEngage: false)
        settings.trackList = .on
        let before = settings
        settings.cycleWait()
        settings.wait = before.wait
        #expect(settings == before)
    }

    @Test func settingsEncodedBeforeTheWaitDecodeWithFifteenSecondsAndTheirSwitches() throws {
        let old = Data(#"{"gallery":"off","trackList":"on","coverView":"off","manualCoverHaloOn":false}"#.utf8)
        let settings = try JSONDecoder().decode(HaloSettings.self, from: old)
        #expect(settings.gallery == .off)
        #expect(settings.trackList == .on)
        #expect(settings.coverView == .off)
        #expect(!settings.manualCoverHaloOn)
        #expect(settings.wait == .fifteenSeconds)
    }

    @Test func aWaitThisBuildDoesNotKnowDecodesAsFifteenSeconds() throws {
        let odd = Data(#"{"gallery":"on","trackList":"on","coverView":"on","manualCoverHaloOn":true,"wait":45}"#.utf8)
        let settings = try JSONDecoder().decode(HaloSettings.self, from: odd)
        #expect(settings.trackList == .on)
        #expect(settings.wait == .fifteenSeconds)
    }

    @Test func theWaitSurvivesEncodingAndDecoding() throws {
        var settings = HaloSettings()
        settings.wait = .oneMinute
        let decoded = try JSONDecoder().decode(HaloSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded == settings)
    }

    @Test func theWaitSurvivesReopeningTheStore() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")

        do {
            let context = ModelContext(PersistenceController.makeContainer(at: url))
            let prefs = UserPreferences()
            prefs.haloSettings.wait = .fiveSeconds
            context.insert(prefs)
            try context.save()
        }

        let context = ModelContext(PersistenceController.makeContainer(at: url))
        let prefs = try #require(try context.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(prefs.haloSettings.wait == .fiveSeconds)
    }

    /// The fixture is a store written by version 0.30.7, before the wait
    /// existed, with the halo settings stored: Gallery off, track list on,
    /// cover view off, and the glass lens scale. Opening it must add the
    /// wait without losing the row, which a failed migration would do, since
    /// `makeContainer` then starts a fresh store.
    @Test func aStoreFromBeforeTheWaitOpensWithFifteenSecondsAndKeepsEverythingElse() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")
        let fixture = try #require(
            Bundle(for: BundleMarker.self).url(forResource: "HaloSettingsBeforeWait", withExtension: "store")
        )
        try FileManager.default.copyItem(at: fixture, to: url)

        let context = ModelContext(PersistenceController.makeContainer(at: url))
        let prefs = try #require(try context.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(prefs.discogsUsername == "tester")
        #expect(prefs.scaleStyle == .glassLens)
        #expect(prefs.storedHaloSettings != nil)
        #expect(prefs.haloSettings.gallery == .off)
        #expect(prefs.haloSettings.trackList == .on)
        #expect(prefs.haloSettings.coverView == .off)
        #expect(!prefs.haloSettings.manualCoverHaloOn)
        #expect(prefs.haloSettings.wait == .fifteenSeconds)
        #expect(prefs.haloSettings.titleLight == .medium)

        // And the wait can then be changed and kept.
        prefs.haloSettings.wait = .oneMinute
        try context.save()
        let again = ModelContext(PersistenceController.makeContainer(at: url))
        let reread = try #require(try again.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(reread.haloSettings.wait == .oneMinute)
        #expect(reread.haloSettings.trackList == .on)
    }

    // MARK: - The title light (#244)

    @Test func theTitleLightIsMediumUntilChanged() {
        #expect(HaloSettings().titleLight == .medium)
        #expect(HaloSettings.migrated(fromAutoEngage: false).titleLight == .medium)
        #expect(HaloSettings.migrated(fromAutoEngage: true).titleLight == .medium)
    }

    @Test func theTitleLightsAreSubtleMediumAndStrong() {
        #expect(HaloSettings.TitleLight.allCases == [.subtle, .medium, .strong])
        #expect(HaloSettings.TitleLight.allCases.map(\.displayName) == ["Subtle", "Medium", "Strong"])
    }

    @Test func selectingTheTitleLightCyclesThroughAllThreeAndRoundAgain() {
        var settings = HaloSettings()
        settings.cycleTitleLight()
        #expect(settings.titleLight == .strong)
        settings.cycleTitleLight()
        #expect(settings.titleLight == .subtle)
        settings.cycleTitleLight()
        #expect(settings.titleLight == .medium)
    }

    @Test func changingTheTitleLightLeavesTheSwitchesAndTheWaitAlone() {
        var settings = HaloSettings.migrated(fromAutoEngage: false)
        settings.trackList = .on
        settings.wait = .oneMinute
        let before = settings
        settings.cycleTitleLight()
        settings.titleLight = before.titleLight
        #expect(settings == before)
    }

    @Test func settingsEncodedBeforeTheTitleLightDecodeWithMediumAndTheirWait() throws {
        let old = Data(#"{"gallery":"off","trackList":"on","coverView":"off","manualCoverHaloOn":false,"wait":60}"#.utf8)
        let settings = try JSONDecoder().decode(HaloSettings.self, from: old)
        #expect(settings.gallery == .off)
        #expect(settings.trackList == .on)
        #expect(settings.coverView == .off)
        #expect(!settings.manualCoverHaloOn)
        #expect(settings.wait == .oneMinute)
        #expect(settings.titleLight == .medium)
    }

    @Test func aTitleLightThisBuildDoesNotKnowDecodesAsMedium() throws {
        for odd in [#""off""#, #""blinding""#, "3", "null"] {
            let data = Data(#"{"gallery":"on","trackList":"on","coverView":"on","manualCoverHaloOn":true,"wait":30,"titleLight":\#(odd)}"#.utf8)
            let settings = try JSONDecoder().decode(HaloSettings.self, from: data)
            #expect(settings.trackList == .on)
            #expect(settings.wait == .thirtySeconds)
            #expect(settings.titleLight == .medium)
        }
    }

    @Test func theTitleLightSurvivesEncodingAndDecoding() throws {
        for light in HaloSettings.TitleLight.allCases {
            var settings = HaloSettings()
            settings.titleLight = light
            let decoded = try JSONDecoder().decode(HaloSettings.self, from: JSONEncoder().encode(settings))
            #expect(decoded == settings)
        }
    }

    @Test func theTitleLightSurvivesReopeningTheStore() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")

        do {
            let context = ModelContext(PersistenceController.makeContainer(at: url))
            let prefs = UserPreferences()
            prefs.haloSettings.titleLight = .strong
            context.insert(prefs)
            try context.save()
        }

        let context = ModelContext(PersistenceController.makeContainer(at: url))
        let prefs = try #require(try context.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(prefs.haloSettings.titleLight == .strong)
    }

    /// The fixture is a store written by version 0.30.7 with the wait and
    /// before the title light, with the halo settings stored: Gallery off,
    /// track list on, cover view off, a wait of one minute, and the glass
    /// lens scale. Opening it must add the title light without losing the row.
    @Test func aStoreFromBeforeTheTitleLightOpensWithMediumAndKeepsEverythingElse() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")
        let fixture = try #require(
            Bundle(for: BundleMarker.self).url(forResource: "HaloSettingsBeforeTitleLight", withExtension: "store")
        )
        try FileManager.default.copyItem(at: fixture, to: url)

        let context = ModelContext(PersistenceController.makeContainer(at: url))
        let prefs = try #require(try context.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(prefs.discogsUsername == "tester")
        #expect(prefs.scaleStyle == .glassLens)
        #expect(prefs.storedHaloSettings != nil)
        #expect(prefs.haloSettings.gallery == .off)
        #expect(prefs.haloSettings.trackList == .on)
        #expect(prefs.haloSettings.coverView == .off)
        #expect(!prefs.haloSettings.manualCoverHaloOn)
        #expect(prefs.haloSettings.wait == .oneMinute)
        #expect(prefs.haloSettings.titleLight == .medium)

        // And the title light can then be changed and kept.
        prefs.haloSettings.titleLight = .subtle
        try context.save()
        let again = ModelContext(PersistenceController.makeContainer(at: url))
        let reread = try #require(try again.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(reread.haloSettings.titleLight == .subtle)
        #expect(reread.haloSettings.wait == .oneMinute)
    }

    @Test func existingStoreOpensWithTheMigratedValuesFromAutoEngageOff() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")

        // A row as an older build wrote it: only haloAutoEngage, no halo settings.
        do {
            let container = PersistenceController.makeContainer(at: url)
            let context = ModelContext(container)
            context.insert(UserPreferences(discogsUsername: "tester", haloAutoEngage: false))
            try context.save()
        }

        let reopened = PersistenceController.makeContainer(at: url)
        let rows = try ModelContext(reopened).fetch(FetchDescriptor<UserPreferences>())
        #expect(rows.count == 1)
        #expect(rows.first?.storedHaloSettings == nil)
        #expect(rows.first?.haloSettings == HaloSettings.migrated(fromAutoEngage: false))
        #expect(rows.first?.haloSettings.gallery == .off)
        #expect(rows.first?.haloSettings.coverHaloIsOn == false)
    }

    @Test func existingStoreOpensWithTheMigratedValuesFromAutoEngageOn() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")

        do {
            let context = ModelContext(PersistenceController.makeContainer(at: url))
            context.insert(UserPreferences(discogsUsername: "tester", haloAutoEngage: true))
            try context.save()
        }

        let reopened = PersistenceController.makeContainer(at: url)
        let rows = try ModelContext(reopened).fetch(FetchDescriptor<UserPreferences>())
        #expect(rows.first?.haloSettings == HaloSettings.migrated(fromAutoEngage: true))
    }

    @Test func storedHaloSettingsSurviveReopeningAndOverrideHaloAutoEngage() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")

        do {
            let context = ModelContext(PersistenceController.makeContainer(at: url))
            let prefs = UserPreferences(haloAutoEngage: false)
            prefs.haloSettings.trackList = .on
            prefs.haloSettings.coverView = .off
            context.insert(prefs)
            try context.save()
        }

        let reopened = PersistenceController.makeContainer(at: url)
        let context = ModelContext(reopened)
        let prefs = try #require(try context.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(prefs.haloSettings.trackList == .on)
        #expect(prefs.haloSettings.coverView == .off)
        // The stored value is kept, so the old switch no longer changes it.
        prefs.haloAutoEngage = true
        #expect(prefs.haloSettings.gallery == .off)
        #expect(prefs.haloSettings.coverView == .off)
    }
}
