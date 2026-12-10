import Foundation
import SwiftData
import Testing
@testable import VinylForAppleTV

/// Finds the test bundle, where the fixture store is.
private final class BundleMarker {}

struct UserPreferencesTests {
    private func makeTemporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test func libraryBelongsOnlyToTheAccountThatBuiltIt() {
        let built = UserPreferences(discogsUsername: "tester", lastSyncDate: .now)
        #expect(built.hasLibrary(for: "tester"))
        #expect(!built.hasLibrary(for: "someone-else"))
    }

    @Test func neverBuiltLibraryBelongsToNobody() {
        let fresh = UserPreferences()
        #expect(!fresh.hasLibrary(for: "tester"))
        #expect(!fresh.hasLibrary(for: ""))
    }

    // MARK: - The record the collection was last on

    @Test func aNewInstallHasNoRecordToOpenOn() {
        #expect(UserPreferences().lastBrowsedReleaseID == nil)
    }

    /// The same store written by an older build as in `HaloSettingsTests`:
    /// its row has no column for the record. It must open as it is, with no
    /// record stored and everything else kept; were the migration to fail,
    /// `makeContainer` would start a fresh store.
    @Test func aStoreFromBeforeTheRecordWasKeptOpensWithNoneAndKeepsEverythingElse() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")
        let fixture = try #require(
            Bundle(for: BundleMarker.self).url(forResource: "HaloSettingsBeforeWait", withExtension: "store")
        )
        try FileManager.default.copyItem(at: fixture, to: url)

        let context = ModelContext(PersistenceController.makeContainer(at: url))
        let prefs = try #require(try context.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(prefs.lastBrowsedReleaseID == nil)
        #expect(prefs.discogsUsername == "tester")
        #expect(prefs.scaleStyle == .glassLens)
        #expect(prefs.haloSettings.trackList == .on)
        #expect(GalleryOpening(prefs).recordID == nil)

        // And the record can then be stored and kept.
        prefs.lastBrowsedReleaseID = 1396906
        prefs.gallerySort = .artist
        try context.save()
        let again = ModelContext(PersistenceController.makeContainer(at: url))
        let reread = try #require(try again.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(reread.lastBrowsedReleaseID == 1396906)
        #expect(GalleryOpening(reread) == GalleryOpening(layout: reread.galleryLayout, sort: .artist, recordID: 1396906))
        #expect(reread.discogsUsername == "tester")
    }

    @Test func erasingTheLibraryForgetsTheRecordAndKeepsTheViewAndTheOrder() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "x.store")

        do {
            let context = ModelContext(PersistenceController.makeContainer(at: url))
            let prefs = UserPreferences(
                discogsUsername: "tester", lastSyncDate: .now, galleryLayout: .grid, gallerySort: .album
            )
            prefs.lastBrowsedReleaseID = 7
            context.insert(prefs)
            try context.save()
            try context.eraseLibrary()
        }

        let context = ModelContext(PersistenceController.makeContainer(at: url))
        let prefs = try #require(try context.fetch(FetchDescriptor<UserPreferences>()).first)
        #expect(prefs.lastBrowsedReleaseID == nil)
        #expect(prefs.galleryLayout == .grid)
        #expect(prefs.gallerySort == .album)
    }
}
