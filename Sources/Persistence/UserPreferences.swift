import Foundation
import SwiftData

enum GalleryLayout: String, Codable, CaseIterable, Sendable {
    case grid
    // Stored rawValue stays "carousel" so preferences saved before the
    // CoverFlow rename still decode.
    case coverFlow = "carousel"
}

enum GallerySort: String, Codable, CaseIterable, Sendable {
    case recentlyAdded
    case artist
    case album
    case year
    case genre
}

/// The look of the scale under the cover. Settings picks it (spec 03); the
/// first beta ships two of the five styles in spec 01.
enum ScaleStyle: String, Codable, CaseIterable, Sendable {
    case slideRule
    case glassLens
}

/// Single-row settings store for the install. Discogs credentials live in
/// the Keychain; this holds the non-secret state the app needs across
/// launches.
@Model
final class UserPreferences {
    var discogsUsername: String

    /// Timestamp of the last successful collection sync for
    /// `discogsUsername`; nil means no library has been built since install
    /// or the last erase. Drives delta refresh.
    var lastSyncDate: Date?

    var galleryLayout: GalleryLayout
    var gallerySort: GallerySort

    /// The record the collection was last on, as its Discogs release id, so
    /// the next launch opens there. Nil until a record has been highlighted,
    /// for a row written before this existed, and after the library is erased.
    var lastBrowsedReleaseID: Int?

    /// When true, the halo engages on its own after a per-mode idle period.
    /// When false, the user controls it manually via the pill on the
    /// cover-focused screen (and CoverFlow shows no halo at all).
    var haloAutoEngage: Bool = true

    /// The scale style once it has been stored. Nil for a row written before
    /// `ScaleStyle` existed: SwiftData leaves the new column empty for it, and
    /// a non-optional enum cannot read that. Use `scaleStyle`, not this.
    var storedScaleStyle: ScaleStyle?

    /// The look of the scale under the Gallery cover. Slide rule until the
    /// user picks another in Settings.
    var scaleStyle: ScaleStyle {
        get { storedScaleStyle ?? .slideRule }
        set { storedScaleStyle = newValue }
    }

    /// The halo settings once they have been stored. Nil for a row written
    /// before `HaloSettings` existed, and until the user changes a halo
    /// setting; `haloSettings` then follows `haloAutoEngage`. Use
    /// `haloSettings`, not this.
    var storedHaloSettings: HaloSettings?

    /// The three ambient-light switches. Until they are stored, this is the
    /// migration of `haloAutoEngage`, so a store from before the change
    /// reads what its user had. Setting it stores the value.
    var haloSettings: HaloSettings {
        get { storedHaloSettings ?? .migrated(fromAutoEngage: haloAutoEngage) }
        set { storedHaloSettings = newValue }
    }

    init(
        discogsUsername: String = "",
        lastSyncDate: Date? = nil,
        galleryLayout: GalleryLayout = .coverFlow,
        gallerySort: GallerySort = .recentlyAdded,
        haloAutoEngage: Bool = true
    ) {
        self.discogsUsername = discogsUsername
        self.lastSyncDate = lastSyncDate
        self.galleryLayout = galleryLayout
        self.gallerySort = gallerySort
        self.haloAutoEngage = haloAutoEngage
    }
}

extension UserPreferences {
    /// Fetches the single preferences row, creating and inserting it on
    /// first access.
    static func current(in context: ModelContext) -> UserPreferences {
        if let existing = try? context.fetch(FetchDescriptor<UserPreferences>()).first {
            return existing
        }
        let prefs = UserPreferences()
        context.insert(prefs)
        return prefs
    }

    /// Whether the cached library was built for `username`. A library kept
    /// by "Sign out (keep library)" belongs only to the account that built
    /// it; any other account must rebuild from scratch.
    func hasLibrary(for username: String) -> Bool {
        lastSyncDate != nil && discogsUsername == username
    }
}

extension ModelContext {
    /// Deletes every cached release and forgets which account they belonged
    /// to and which record the collection was on, keeping display settings
    /// such as layout and sort. Saves at once.
    func eraseLibrary() throws {
        try delete(model: CachedRelease.self)
        let prefs = UserPreferences.current(in: self)
        prefs.lastSyncDate = nil
        prefs.discogsUsername = ""
        prefs.lastBrowsedReleaseID = nil
        try save()
    }
}
