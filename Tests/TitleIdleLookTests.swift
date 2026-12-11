import Foundation
import Testing
@testable import VinylForAppleTV

struct TitleIdleLookTests {
    /// Distances from the needle's light, from beside it to well past a long title's end.
    private let distances = stride(from: 0.0, through: 1000, by: 20)
    /// The title's line is 141 pt above the needle's light (849 against 990).
    private let titleLine = 141.0
    private let inks = [TitleIdleLook.title, TitleIdleLook.artist]

    @Test func inUseEachLineIsItsOwnColourEverywhere() {
        for ink in inks {
            for distance in distances {
                #expect(TitleIdleLook.colour(of: ink, at: distance, idle: 0) == ink.inUse)
            }
            for stop in TitleIdleLook.stops(of: ink, idle: 0) {
                #expect(stop.colour == ink.inUse)
            }
        }
    }

    @Test func inUseTheColoursAreTheThemesTextAndBody() {
        #expect(TitleIdleLook.title.inUse == RGB(r: 250 / 255.0, g: 247 / 255.0, b: 242 / 255.0))
        #expect(TitleIdleLook.artist.inUse == RGB(r: 201 / 255.0, g: 195 / 255.0, b: 184 / 255.0))
    }

    @Test func atIdleTheLightIsWholeNearTheNeedleAndGoneAtItsReach() {
        for ink in inks {
            #expect(TitleIdleLook.colour(of: ink, at: 0, idle: 1) == ink.lit)
            #expect(TitleIdleLook.colour(of: ink, at: TitleIdleLook.whole, idle: 1) == ink.lit)
            #expect(TitleIdleLook.colour(of: ink, at: TitleIdleLook.reach, idle: 1) == ink.far)
            #expect(TitleIdleLook.colour(of: ink, at: TitleIdleLook.reach * 2, idle: 1) == ink.far)
        }
    }

    @Test func atIdleALineNeverBrightensWithDistance() {
        for ink in inks {
            let light = distances.map { TitleIdleLook.luminance(TitleIdleLook.colour(of: ink, at: $0, idle: 1)) }
            #expect(zip(light, light.dropFirst()).allSatisfy { $0 >= $1 })
            #expect(light[0] > light[light.count - 1])
        }
    }

    @Test func atOneDistanceTheTitleIsBrighterThanTheArtist() {
        for idle in [0.0, 0.5, 1] {
            for distance in distances {
                let title = TitleIdleLook.colour(of: TitleIdleLook.title, at: distance, idle: idle)
                let artist = TitleIdleLook.colour(of: TitleIdleLook.artist, at: distance, idle: idle)
                #expect(TitleIdleLook.luminance(title) > TitleIdleLook.luminance(artist))
            }
        }
    }

    @Test func theMiddleOfTheTitleKeepsFourFifthsOfItsLight() {
        let lit = TitleIdleLook.luminance(TitleIdleLook.colour(of: TitleIdleLook.title, at: titleLine, idle: 1))
        let inUse = TitleIdleLook.luminance(TitleIdleLook.title.inUse)
        #expect(lit / inUse >= 0.80)
        #expect(lit / inUse <= 0.85)
    }

    @Test func theFarEndOfALongTitleCanStillBeRead() {
        for distance in distances {
            let colour = TitleIdleLook.colour(of: TitleIdleLook.title, at: distance, idle: 1)
            #expect(TitleIdleLook.contrast(colour) >= 4.5)
        }
    }

    @Test func theLitColoursAreWarmButNotYolk() {
        func saturation(_ c: RGB) -> Double { (max(c.r, c.g, c.b) - min(c.r, c.g, c.b)) / max(c.r, c.g, c.b) }
        for ink in inks {
            for colour in [ink.lit, ink.far] {
                // Warm: red over green over blue.
                #expect(colour.r > colour.g && colour.g > colour.b)
                // Yolk is 0.72 saturated; ivory and warm grey are far below.
                #expect(saturation(colour) < saturation(ScaleIdleLook.readingInUse) / 2)
            }
        }
    }

    @Test func thePathBetweenUseAndIdleIsLinear() {
        let ink = TitleIdleLook.title
        let half = TitleIdleLook.colour(of: ink, at: 300, idle: 0.5)
        let inUse = TitleIdleLook.colour(of: ink, at: 300, idle: 0)
        let idle = TitleIdleLook.colour(of: ink, at: 300, idle: 1)
        #expect(abs(half.r - (inUse.r + idle.r) / 2) < 1e-9)
        #expect(abs(half.g - (inUse.g + idle.g) / 2) < 1e-9)
        #expect(abs(half.b - (inUse.b + idle.b) / 2) < 1e-9)
    }

    @Test func theStopsRunFromTheNeedleToTheReachAndFollowTheFalloff() {
        let stops = TitleIdleLook.stops(of: TitleIdleLook.title, idle: 1)
        #expect(stops.first?.location == 0)
        #expect(stops.last?.location == 1)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.location <= $1.location })
        for stop in stops {
            #expect(stop.colour == TitleIdleLook.colour(of: TitleIdleLook.title, at: stop.location * TitleIdleLook.reach, idle: 1))
        }
        #expect(stops.last?.colour == TitleIdleLook.title.far)
    }

    @Test func theContrastOfTextOnInkIsTheKnownFigure() {
        // White on black is 21:1, and a colour on itself 1:1.
        #expect(abs(TitleIdleLook.contrast(RGB(r: 1, g: 1, b: 1), against: RGB(r: 0, g: 0, b: 0)) - 21) < 1e-9)
        #expect(TitleIdleLook.contrast(TitleIdleLook.ground) == 1)
    }
}
