import SwiftUI

/// The idle look of the album title and the artist under the cover (issue
/// #244). In use they are plain text and body colour. While the ambient halo
/// is on they stop shining by themselves and are lit by the needle: a warm
/// ivory where the needle's light is whole, falling to a deeper warm grey
/// with distance. The two lines are two inks under one light, so at any one
/// distance the title is the brighter. Nothing else changes: no yolk, no
/// glow behind the letters, no tint from the sleeve, no movement.
///
/// The light has three strengths, chosen under Ambient halo › Title light
/// (`HaloSettings.TitleLight`). A stronger light is warmer, darker away from
/// the needle and shorter in reach. In use the strengths are the same.
enum TitleIdleLook {
    /// One line's colours: its own in use, and under the needle's light.
    struct Ink: Equatable, Sendable {
        /// The colour in use.
        let inUse: RGB
        /// At idle, where the needle's light is whole.
        let lit: RGB
        /// At idle, at the light's reach and past it.
        let far: RGB
        /// Where the light falls to the far colour, in points from the
        /// needle's light.
        let reach: Double
    }

    /// The album title's colour in use (`Theme.text`).
    static let titleInUse = RGB(r: 0xFA / 255.0, g: 0xF7 / 255.0, b: 0xF2 / 255.0)
    /// The artist's colour in use (`Theme.body`).
    static let artistInUse = RGB(r: 0xC9 / 255.0, g: 0xC3 / 255.0, b: 0xB8 / 255.0)

    /// The album title under a light of `strength`.
    static func title(_ strength: HaloSettings.TitleLight) -> Ink {
        let reach = reach(strength)
        return switch strength {
        case .subtle:
            Ink(inUse: titleInUse, lit: RGB(r: 0.97, g: 0.93, b: 0.84), far: RGB(r: 0.74, g: 0.67, b: 0.56), reach: reach)
        case .medium:
            Ink(inUse: titleInUse, lit: RGB(r: 0.95, g: 0.88, b: 0.74), far: RGB(r: 0.58, g: 0.50, b: 0.39), reach: reach)
        case .strong:
            Ink(inUse: titleInUse, lit: RGB(r: 0.93, g: 0.84, b: 0.66), far: RGB(r: 0.50, g: 0.42, b: 0.31), reach: reach)
        }
    }

    /// The artist under a light of `strength`.
    static func artist(_ strength: HaloSettings.TitleLight) -> Ink {
        let reach = reach(strength)
        return switch strength {
        case .subtle:
            Ink(inUse: artistInUse, lit: RGB(r: 0.77, g: 0.72, b: 0.63), far: RGB(r: 0.56, g: 0.50, b: 0.42), reach: reach)
        case .medium:
            Ink(inUse: artistInUse, lit: RGB(r: 0.74, g: 0.67, b: 0.55), far: RGB(r: 0.42, g: 0.36, b: 0.28), reach: reach)
        case .strong:
            Ink(inUse: artistInUse, lit: RGB(r: 0.70, g: 0.62, b: 0.48), far: RGB(r: 0.34, g: 0.29, b: 0.22), reach: reach)
        }
    }

    /// Where a light of `strength` falls to the far colour, in points from
    /// the needle's light. Both lines are under the one light.
    static func reach(_ strength: HaloSettings.TitleLight) -> Double {
        switch strength {
        case .subtle: 640
        case .medium: 520
        case .strong: 440
        }
    }

    /// The light is whole out to here, in points from the needle's light.
    /// The title's line stands about 140 pt above it, so the middle of the
    /// title takes the lit colour and the falloff runs along the line.
    static let whole: Double = 140
    /// The ground the letters stand on (`Theme.ink`).
    static let ground = RGB(r: 0x0B / 255.0, g: 0x0A / 255.0, b: 0x08 / 255.0)

    /// How far a light that reaches `reach` points has fallen at `distance`
    /// points from the needle: 0 where it is whole, 1 at its reach and past
    /// it. It falls quickly at first and slowly at the end, as light does.
    static func falloff(at distance: Double, reach: Double) -> Double {
        guard reach > whole else { return distance > whole ? 1 : 0 }
        let t = min(1, max(0, (distance - whole) / (reach - whole)))
        return 1 - (1 - t) * (1 - t)
    }

    /// The colour of `ink` at `distance` points from the needle's light, for
    /// `idle` 0...1: its own colour in use, the lit falloff when the halo is
    /// on, and a straight blend between.
    static func colour(of ink: Ink, at distance: Double, idle: Double) -> RGB {
        let lit = blend(ink.lit, ink.far, t: falloff(at: distance, reach: ink.reach))
        return blend(ink.inUse, lit, t: idle)
    }

    /// A straight blend whose two ends are the colours themselves, to the
    /// last digit: where the light is whole the line is exactly its lit
    /// colour, and at its reach exactly its far one.
    private static func blend(_ a: RGB, _ b: RGB, t: Double) -> RGB {
        if t <= 0 { return a }
        if t >= 1 { return b }
        return RGB.lerp(a, b, t: t)
    }

    /// The falloff as gradient stops from the needle's light (0) to its
    /// reach (1): enough of them to follow the curve.
    static func stops(of ink: Ink, idle: Double) -> [(location: Double, colour: RGB)] {
        let steps = 8
        let reach = ink.reach
        let start = min(whole, reach) / reach
        var stops = [(location: 0.0, colour: colour(of: ink, at: 0, idle: idle))]
        for step in 0...steps {
            let location = start + (1 - start) * Double(step) / Double(steps)
            stops.append((location, colour(of: ink, at: location * reach, idle: idle)))
        }
        return stops
    }

    /// The fill of a line `size` large: the falloff centred on the needle's
    /// light, which is at `light` in the line's own coordinates.
    static func fill(of ink: Ink, idle: Double, light: CGPoint, in size: CGSize) -> RadialGradient {
        RadialGradient(
            stops: stops(of: ink, idle: idle).map { Gradient.Stop(color: $0.colour.color, location: $0.location) },
            center: UnitPoint(
                x: size.width > 0 ? light.x / size.width : 0.5,
                y: size.height > 0 ? light.y / size.height : 0.5
            ),
            startRadius: 0,
            endRadius: ink.reach
        )
    }

    /// WCAG relative luminance of an sRGB colour, 0...1.
    static func luminance(_ colour: RGB) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(colour.r) + 0.7152 * linear(colour.g) + 0.0722 * linear(colour.b)
    }

    /// WCAG contrast of `colour` against `ground`, 1...21.
    static func contrast(_ colour: RGB, against ground: RGB = ground) -> Double {
        let a = luminance(colour), b = luminance(ground)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

extension View {
    /// Lights a line of the title block from the needle while `idle` is true.
    /// `light` is the needle's light on the screen, in points. With Increase
    /// Contrast on, the line stays as in use.
    func litByNeedle(_ ink: TitleIdleLook.Ink, idle: Bool, light: CGPoint) -> some View {
        modifier(NeedleLitLine(ink: ink, idle: idle, light: light))
    }
}

/// Draws the line's letters in the needle's light. The line is laid out
/// once, as in use, and the light is painted over it only where its letters
/// are, so there is nothing behind them and their edges are the text's own.
private struct NeedleLitLine: ViewModifier {
    let ink: TitleIdleLook.Ink
    let idle: Bool
    let light: CGPoint

    @Environment(\.colorSchemeContrast) private var contrast

    /// Room around the line for letters that reach past its box.
    private static let overhang: CGFloat = 24

    func body(content: Content) -> some View {
        let lit = idle && contrast != .increased
        content
            .overlay {
                NeedleLight(ink: ink, idle: lit ? 1 : 0, light: light)
                    .padding(-Self.overhang)
                    .blendMode(.sourceAtop)
                    // Up with the needle's glow, out with it on the first press.
                    .animation(
                        .easeInOut(duration: lit ? ScaleNeedleGlow.glowIn : ScaleNeedleGlow.glowOut),
                        value: lit
                    )
                    .allowsHitTesting(false)
            }
            // The light is cut by this line's letters alone, not by what is under them.
            .compositingGroup()
    }
}

/// The needle's light over one line's box, blended frame by frame.
private struct NeedleLight: View {
    let ink: TitleIdleLook.Ink
    var idle: Double
    /// The needle's light on the screen.
    let light: CGPoint

    var body: some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: .global)
            Rectangle().fill(TitleIdleLook.fill(
                of: ink,
                idle: idle,
                light: CGPoint(x: light.x - frame.minX, y: light.y - frame.minY),
                in: frame.size
            ))
        }
    }
}

extension NeedleLight: @MainActor Animatable {
    var animatableData: Double {
        get { idle }
        set { idle = newValue }
    }
}
