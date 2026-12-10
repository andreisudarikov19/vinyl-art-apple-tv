import Foundation

extension GallerySort {
    var displayName: String {
        switch self {
        case .recentlyAdded: return "Recently added"
        case .artist: return "Artist"
        case .album: return "Album"
        case .year: return "Year"
        case .genre: return "Genre"
        }
    }
}

/// What the gallery shows: a broad genre, or a style within that genre.
/// A style is never a sort; it only narrows the list.
struct GalleryFilter: Equatable {
    var genre: String
    var style: String?

    func matches(_ release: CachedRelease) -> Bool {
        guard release.genres.contains(genre) else { return false }
        guard let style else { return true }
        return release.styles.contains(style)
    }
}

/// One row of the genre menu: a genre in the collection, how many records
/// carry it, and the styles found on those records.
struct GenreOption: Identifiable, Equatable {
    let name: String
    let count: Int
    let styles: [StyleOption]
    var id: String { name }
}

/// One row of a genre's style column: a style found on records of that
/// genre, and how many of those records carry it.
struct StyleOption: Identifiable, Equatable {
    let name: String
    let count: Int
    var id: String { name }
}

/// How the collection opens at launch: the view, the order and the record
/// the last session left in the preferences. The genre filter is not kept:
/// one left on from an earlier day could make the collection look incomplete.
struct GalleryOpening: Equatable {
    var layout: GalleryLayout = .coverFlow
    var sort: GallerySort = .recentlyAdded
    /// The record to open on. Nil, or a record no longer in the collection,
    /// opens at the start: see `GalleryArranger.index(of:in:)`.
    var recordID: Int?
}

extension GalleryOpening {
    /// What `preferences` holds, or the defaults when there is no row yet.
    init(_ preferences: UserPreferences?) {
        guard let preferences else { return }
        layout = preferences.galleryLayout
        sort = preferences.gallerySort
        recordID = preferences.lastBrowsedReleaseID
    }
}

/// The order and the filter the browsed list is in. While it stays the same,
/// a change in the list comes from the library: a refresh added or removed
/// records, or found a year.
struct GalleryArrangement: Equatable {
    var sort: GallerySort
    var filter: GalleryFilter?
}

/// One place of the browsed list: the record, and the group it sits under
/// on the scale (a year, a letter or a genre).
struct GalleryEntry {
    let release: CachedRelease
    let group: String
}

/// Pure sort/filter logic for the gallery, kept separate from the view so it
/// can be unit-tested without SwiftData or UI.
enum GalleryArranger {
    /// The genre menu's rows: the genres the collection contains, A to Z,
    /// each with its styles. Discogs does not tie a style to a genre, so a
    /// genre's styles are the styles found on its records.
    static func genreOptions(_ releases: [CachedRelease]) -> [GenreOption] {
        var counts: [String: Int] = [:]
        var styleCounts: [String: [String: Int]] = [:]
        for release in releases {
            for genre in Set(release.genres) where !genre.isEmpty {
                counts[genre, default: 0] += 1
                for style in Set(release.styles) where !style.isEmpty {
                    styleCounts[genre, default: [:]][style, default: 0] += 1
                }
            }
        }
        return counts.keys
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { genre in
                let styles = (styleCounts[genre] ?? [:])
                    .map { StyleOption(name: $0.key, count: $0.value) }
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                return GenreOption(name: genre, count: counts[genre] ?? 0, styles: styles)
            }
    }

    static func arrange(
        _ releases: [CachedRelease],
        sort: GallerySort,
        filter: GalleryFilter?
    ) -> [CachedRelease] {
        entries(releases, sort: sort, filter: filter).map(\.release)
    }

    /// The browsed list, each entry with the group it sits under on the
    /// scale. A record with several genres has one entry per genre in the
    /// genre sort, so the list and the scale always have the same length.
    static func entries(
        _ releases: [CachedRelease],
        sort: GallerySort,
        filter: GalleryFilter?
    ) -> [GalleryEntry] {
        let filtered: [CachedRelease]
        if let filter {
            filtered = releases.filter(filter.matches)
        } else {
            filtered = releases
        }

        switch sort {
        case .recentlyAdded:
            return filtered
                .sorted { $0.dateAdded > $1.dateAdded }
                .map { GalleryEntry(release: $0, group: ScaleGroup.year(addedYear($0))) }
        case .artist:
            return filtered
                .sorted { ordered($0.artistDisplayName, $1.artistDisplayName, then: $0.title, $1.title) }
                .map { GalleryEntry(release: $0, group: ScaleGroup.letter(for: $0.artistDisplayName)) }
        case .album:
            return filtered
                .sorted { ordered($0.title, $1.title, then: $0.artistDisplayName, $1.artistDisplayName) }
                .map { GalleryEntry(release: $0, group: ScaleGroup.letter(for: $0.title)) }
        case .year:
            // Records with no year come last, in their own "Unknown" group.
            return filtered
                .sorted {
                    if ($0.shownYear > 0) != ($1.shownYear > 0) { return $0.shownYear > 0 }
                    if $0.shownYear != $1.shownYear { return $0.shownYear < $1.shownYear }
                    return $0.artistDisplayName.localizedStandardCompare($1.artistDisplayName) == .orderedAscending
                }
                .map { GalleryEntry(release: $0, group: ScaleGroup.year($0.shownYear)) }
        case .genre:
            return byGenre(filtered, only: filter?.genre)
        }
    }

    /// The year a record was added, for the recently added sort's scale.
    private static func addedYear(_ release: CachedRelease) -> Int {
        Calendar.current.component(.year, from: release.dateAdded)
    }

    /// Genre sort: genres A to Z, records by artist then album inside each.
    /// A record with several genres appears under each of them. With a genre
    /// filter on, only that genre's group is listed. Records with no genre
    /// come last.
    private static func byGenre(_ releases: [CachedRelease], only genre: String?) -> [GalleryEntry] {
        var entries: [(genre: String, release: CachedRelease)] = []
        for release in releases {
            let groups: [String]
            if let genre {
                groups = [genre]
            } else if release.genres.isEmpty {
                groups = [""]
            } else {
                groups = Array(Set(release.genres))
            }
            entries += groups.map { (genre: $0, release: release) }
        }
        return entries.sorted { lhs, rhs in
            if lhs.genre != rhs.genre {
                if lhs.genre.isEmpty != rhs.genre.isEmpty { return rhs.genre.isEmpty }
                return lhs.genre.localizedStandardCompare(rhs.genre) == .orderedAscending
            }
            return ordered(
                lhs.release.artistDisplayName, rhs.release.artistDisplayName,
                then: lhs.release.title, rhs.release.title
            )
        }
        .map { GalleryEntry(release: $0.release, group: ScaleGroup.genre($0.genre)) }
    }

    /// The releases with each one kept once, at its first place. The grid
    /// identifies its tiles by record, so it shows a repeated record once.
    static func uniqued(_ releases: [CachedRelease]) -> [CachedRelease] {
        var seen: Set<Int> = []
        return releases.filter { seen.insert($0.releaseId).inserted }
    }

    /// Where a record sits in a list, or the first place when it is absent.
    /// Keeps the record under the needle across a sort or filter change, and
    /// from one launch to the next.
    static func index(of releaseID: Int?, in releases: [CachedRelease]) -> Int {
        guard let releaseID else { return 0 }
        return releases.firstIndex { $0.releaseId == releaseID } ?? 0
    }

    /// Where the record at `index` of `old` sits in `new`, so a list that
    /// changes under the cover (a refresh added or removed records) leaves
    /// the same record there. A record listed several times, as in the genre
    /// sort, is followed to its nearest place. Nil when the record has left
    /// the list, or when there was none at `index`.
    static func index(following index: Int, from old: [Int], to new: [Int]) -> Int? {
        guard old.indices.contains(index) else { return nil }
        let releaseID = old[index]
        return new.indices
            .filter { new[$0] == releaseID }
            .min { abs($0 - index) < abs($1 - index) }
    }

    /// Locale-aware comparison of `lhs`/`rhs`, falling back to the secondary
    /// keys on a tie.
    private static func ordered(_ lhs: String, _ rhs: String, then lhs2: String, _ rhs2: String) -> Bool {
        switch lhs.localizedStandardCompare(rhs) {
        case .orderedAscending: return true
        case .orderedDescending: return false
        case .orderedSame: return lhs2.localizedStandardCompare(rhs2) == .orderedAscending
        }
    }
}
