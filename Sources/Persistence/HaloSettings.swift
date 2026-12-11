import Foundation

/// The ambient-light settings: three switches, one wait and the strength of
/// the needle's light on the Gallery's title. The switches
/// replace the single `UserPreferences.haloAutoEngage`.
///
/// - Gallery and track list: on or off. Where a switch is off, the remote
///   cannot turn the light on.
/// - Cover view: on, off, or manual, where Left and Right on the remote turn
///   the halo off and on and the last choice is remembered.
/// - Wait: how long every screen waits without a press before its light
///   appears. One setting for the Gallery, the Grid, the track list and the
///   cover view.
/// - Title light: how strongly the needle lights the title and the artist
///   under the Gallery's cover while the halo is on.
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

    /// How strongly the needle lights the title and the artist under the
    /// Gallery's cover while the halo is on (`TitleIdleLook`). The cases are
    /// in order, from the lightest touch to the deepest.
    enum TitleLight: String, Codable, CaseIterable, Sendable {
        case subtle, medium, strong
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
    /// The needle's light on the Gallery's title. Medium until the user
    /// picks another in Settings.
    var titleLight: TitleLight = .medium

    init() {}

    /// Settings stored before `wait` existed have no value for it: they open
    /// with 15 seconds and keep their switches. The same goes for a value
    /// this build does not know. `titleLight` likewise opens as medium.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        gallery = try container.decode(Switch.self, forKey: .gallery)
        trackList = try container.decode(Switch.self, forKey: .trackList)
        coverView = try container.decode(CoverMode.self, forKey: .coverView)
        manualCoverHaloOn = try container.decode(Bool.self, forKey: .manualCoverHaloOn)
        wait = (try? container.decodeIfPresent(Wait.self, forKey: .wait)) ?? .fifteenSeconds
        titleLight = (try? container.decodeIfPresent(TitleLight.self, forKey: .titleLight)) ?? .medium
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

    /// The Select action on the title light's row: the next strength, and
    /// after the strongest the subtlest again.
    mutating func cycleTitleLight() {
        let all = TitleLight.allCases
        titleLight = all[((all.firstIndex(of: titleLight) ?? 0) + 1) % all.count]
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
