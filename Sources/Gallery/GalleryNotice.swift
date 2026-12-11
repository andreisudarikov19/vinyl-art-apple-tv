import SwiftUI

/// The Discogs line in the collection's two views. The Discogs API terms
/// require "Data provided by Discogs" beside its data, so it is on the
/// Gallery and the Grid as well as on the record screen.
///
/// In the Gallery it is the record screen's button, on the scale's row at
/// the left margin, across from the count; pressing it shows the panel with
/// the QR code for the record in view. In the Grid it is a small line on the
/// card of the record in focus, and not a control. The rules are here, free of views, so they
/// can be tested.
enum GalleryNotice {
    /// What can have focus in the Gallery, under the toolbar.
    enum Stop: Equatable {
        case covers, notice
    }

    /// What a swipe does in the Gallery.
    enum Move: Equatable {
        /// The covers move by one: -1 to the previous record, 1 to the next.
        case browse(Int)
        /// Focus goes up to the toolbar.
        case toolbar
        /// Focus goes to the covers, or to the Discogs line.
        case focus(Stop)
        case nothing
    }

    /// Where a swipe leads from `stop`. From the covers, Left and Right
    /// browse, Up goes to the toolbar and Down to the Discogs line. From the
    /// line, Up and Right go back to the covers, and Left and Right never
    /// move them. An empty list has no line to go to.
    static func move(_ direction: MoveCommandDirection, from stop: Stop, isEmpty: Bool = false) -> Move {
        switch (stop, direction) {
        case (.covers, .left): .browse(-1)
        case (.covers, .right): .browse(1)
        case (.covers, .up): .toolbar
        case (.covers, .down): isEmpty ? .nothing : .focus(.notice)
        case (.notice, .up), (.notice, .right): .focus(.covers)
        default: .nothing
        }
    }

    /// The halo counts down only while the covers have focus and the panel
    /// is closed: never behind the Discogs line or its panel.
    static func haloMayStart(coversFocused: Bool, panelShown: Bool) -> Bool {
        coversFocused && !panelShown
    }

    /// The line's brightness in the Gallery. While the halo is on it goes
    /// the way of the count across from it; in focus it is always lit.
    static func opacity(idle: Bool, focused: Bool) -> Double {
        focused ? 1 : ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.count, idle: idle ? 1 : 0)
    }

    /// The scale's tape keeps this much clear at each end of its 1200 pt box,
    /// which starts at 360 pt: the line in focus is a pill that ends at
    /// 436 pt, and the tape starts 8 pt past it. Without this a label of the
    /// tape runs under the line's last word.
    static let scaleClearance: CGFloat = 84

    /// The panel over the Gallery: as wide as on the record screen, and as
    /// tall as fits between the top margin and the scale's row, so the line
    /// in focus stays in view under it.
    static let panelSize = CGSize(width: 1140, height: 860)
    static let panelTop: CGFloat = Theme.safeTopBottom
    /// Ink over the Gallery while the panel is open.
    static let scrim = 0.82
    static let panelFade: TimeInterval = 0.3
}
