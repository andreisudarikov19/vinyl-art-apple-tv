import SwiftUI

/// The small markup of the texts in Settings, after the website guide:
/// `**name**` is the name of something on screen, set semibold in the text
/// colour; `` `value` `` is a value shown on screen, set in DM Mono. A marker
/// without its partner stays as typed.
enum SettingsMarkup {
    enum Run: Equatable {
        case plain(String)
        /// The name of a row, button, choice or screen.
        case name(String)
        /// A value as the screen shows it.
        case value(String)

        var words: String {
            switch self {
            case .plain(let words), .name(let words), .value(let words): words
            }
        }
    }

    static func runs(_ source: String) -> [Run] {
        var runs: [Run] = []
        var plain = ""
        var rest = source[...]

        func flush() {
            if !plain.isEmpty { runs.append(.plain(plain)) }
            plain = ""
        }

        while !rest.isEmpty {
            if rest.hasPrefix("**"), let end = rest.dropFirst(2).range(of: "**"), end.lowerBound > rest.dropFirst(2).startIndex {
                flush()
                runs.append(.name(String(rest.dropFirst(2)[..<end.lowerBound])))
                rest = rest[end.upperBound...]
            } else if rest.hasPrefix("`"), let end = rest.dropFirst().firstIndex(of: "`"), end > rest.dropFirst().startIndex {
                flush()
                runs.append(.value(String(rest.dropFirst()[..<end])))
                rest = rest[rest.index(after: end)...]
            } else {
                plain.append(rest.removeFirst())
            }
        }
        flush()
        return runs
    }

    /// The words alone, as VoiceOver reads them.
    static func plain(_ source: String) -> String {
        runs(source).map(\.words).joined()
    }

    /// The size of a value beside text of `size`: a little smaller, as in the
    /// guide, but never under the smallest size the app sets.
    static func valueSize(beside size: CGFloat) -> CGFloat {
        max(Theme.Size.small, size - 2)
    }

    /// The text in Inter at `size`, with its names and values picked out.
    /// The colour of the plain words is the caller's.
    static func text(_ source: String, size: CGFloat) -> Text {
        runs(source).reduce(Text(verbatim: "")) { whole, run in
            switch run {
            case .plain(let words):
                whole + Text(verbatim: words).font(Theme.sans(size))
            case .name(let words):
                whole + Text(verbatim: words).font(Theme.sans(size, .semibold)).foregroundColor(Theme.text)
            case .value(let words):
                whole + Text(verbatim: words).font(Theme.mono(valueSize(beside: size))).foregroundColor(Theme.text)
            }
        }
    }
}

/// A text of Settings with its markup drawn. VoiceOver reads the plain words.
struct SettingsMarkedText: View {
    let source: String
    let size: CGFloat

    init(_ source: String, size: CGFloat) {
        self.source = source
        self.size = size
    }

    var body: some View {
        SettingsMarkup.text(source, size: size)
            .accessibilityLabel(Text(verbatim: SettingsMarkup.plain(source)))
    }
}
