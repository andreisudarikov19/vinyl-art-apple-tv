import Foundation

/// The ambient-light settings: three switches and one wait. The switches
/// replace the single `UserPreferences.haloAutoEngage`.
///
/// - Gallery and track list: on or off. Where a switch is off, the remote
///   cannot turn the light on.
/// - Cover view: on, off, or manual, where Left and Right on the remote turn
///   the halo off and on and the last choice is remembered.
/// - Wait: how long every screen waits without a press before its light
///   appears. One setting for the Gallery, the Grid, the track list and the
///   cover view.
struct HaloSettings: Codable, Equatable, Sendable {
    enum Switch: String, Codable, CaseIterable, Sendable {
        case on, off
    }

    enum CoverMode: String, Codable, CaseIterable, Sendable {
        case on, off, manual
    }

    /// How long a screen waits without a press before its light appears.
    /// The raw value is the wait in seconds.
    enum Wait: Int, Codable, CaseIterable, Sendable {
        case fiveSeconds = 5
        case fifteenSeconds = 15
        case thirtySeconds = 30
        case oneMinute = 60

        var seconds: TimeInterval { TimeInterval(rawValue) }
    }

    /// The tide behind the centre cover. Starts after `wait` without a press.
    var gallery: Switch = .on
    /// The tide from the top left corner. Starts after `wait` without a press.
    var trackList: Switch = .off
    /// The lava-lamp halo. Starts after `wait` in the cover view.
    var coverView: CoverMode = .manual
    /// The last choice made with Left or Right in manual mode. Kept between launches.
    var manualCoverHaloOn = true
    /// The wait before the light, on every screen. 15 seconds until the user
    /// picks another in Settings.
    var wait: Wait = .fifteenSeconds

    init() {}

    /// Settings stored before `wait` existed have no value for it: they open
    /// with 15 seconds and keep their switches. The same goes for a value
    /// this build does not know.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        gallery = try container.decode(Switch.self, forKey: .gallery)
        trackList = try container.decode(Switch.self, forKey: .trackList)
        coverView = try container.decode(CoverMode.self, forKey: .coverView)
        manualCoverHaloOn = try container.decode(Bool.self, forKey: .manualCoverHaloOn)
        wait = (try? container.decodeIfPresent(Wait.self, forKey: .wait)) ?? .fifteenSeconds
    }

    /// Whether the cover view should show its halo right now.
    var coverHaloIsOn: Bool {
        switch coverView {
        case .on: true
        case .off: false
        case .manual: manualCoverHaloOn
        }
    }

    /// The Select action on a Settings row: the next choice in order.
    mutating func cycleCoverView() {
        let all = CoverMode.allCases
        coverView = all[((all.firstIndex(of: coverView) ?? 0) + 1) % all.count]
    }

    /// The Select action on the wait's row: the next wait, and after the
    /// longest the shortest again.
    mutating func cycleWait() {
        let all = Wait.allCases
        wait = all[((all.firstIndex(of: wait) ?? 0) + 1) % all.count]
    }

    /// Settings for someone upgrading. `haloAutoEngage == false` meant
    /// "manual": no halo in the Gallery and a pill in the cover view.
    static func migrated(fromAutoEngage autoEngage: Bool) -> HaloSettings {
        var settings = HaloSettings()
        if !autoEngage {
            settings.gallery = .off
            settings.manualCoverHaloOn = false
        }
        return settings
    }
}
