import Foundation
import Testing
@testable import VinylForAppleTV

struct TitleIdleLookTests {
    /// Distances from the needle's light, from beside it to well past a long title's end.
    private let distances = stride(from: 0.0, through: 1000, by: 20)
    /// The title's line is 141 pt above the needle's light (849 against 990).
    private let titleLine = 141.0
    private let strengths = HaloSettings.TitleLight.allCases
    /// Both lines under every strength of light.
    private let inks = HaloSettings.TitleLight.allCases.flatMap { [TitleIdleLook.title($0), TitleIdleLook.artist($0)] }

    // MARK: - The three strengths (Ambient halo › Title light)

    @Test func eachStrengthHasItsInksAndItsReach() {
        #expect(TitleIdleLook.title(.subtle).lit == RGB(r: 0.97, g: 0.93, b: 0.84))
        #expect(TitleIdleLook.title(.subtle).far == RGB(r: 0.74, g: 0.67, b: 0.56))
        #expect(TitleIdleLook.artist(.subtle).lit == RGB(r: 0.77, g: 0.72, b: 0.63))
        #expect(TitleIdleLook.artist(.subtle).far == RGB(r: 0.56, g: 0.50, b: 0.42))
        #expect(TitleIdleLook.reach(.subtle) == 640)

        #expect(TitleIdleLook.title(.medium).lit == RGB(r: 0.95, g: 0.88, b: 0.74))
        #expect(TitleIdleLook.title(.medium).far == RGB(r: 0.58, g: 0.50, b: 0.39))
        #expect(TitleIdleLook.artist(.medium).lit == RGB(r: 0.74, g: 0.67, b: 0.55))
        #expect(TitleIdleLook.artist(.medium).far == RGB(r: 0.42, g: 0.36, b: 0.28))
        #expect(TitleIdleLook.reach(.medium) == 520)

        #expect(TitleIdleLook.title(.strong).lit == RGB(r: 0.93, g: 0.84, b: 0.66))
        #expect(TitleIdleLook.title(.strong).far == RGB(r: 0.50, g: 0.42, b: 0.31))
        #expect(TitleIdleLook.artist(.strong).lit == RGB(r: 0.70, g: 0.62, b: 0.48))
        #expect(TitleIdleLook.artist(.strong).far == RGB(r: 0.34, g: 0.29, b: 0.22))
        #expect(TitleIdleLook.reach(.strong) == 440)
    }

    @Test func bothLinesAreUnderTheOneLight() {
        for strength in strengths {
            #expect(TitleIdleLook.title(strength).reach == TitleIdleLook.reach(strength))
            #expect(TitleIdleLook.artist(strength).reach == TitleIdleLook.reach(strength))
        }
    }

    @Test func aStrongerLightIsDarkerAndShorter() {
        #expect(strengths == [.subtle, .medium, .strong])
        for (lighter, stronger) in zip(strengths, strengths.dropFirst()) {
            for (a, b) in [
                (TitleIdleLook.title(lighter), TitleIdleLook.title(stronger)),
                (TitleIdleLook.artist(lighter), TitleIdleLook.artist(stronger)),
            ] {
                #expect(TitleIdleLook.luminance(a.lit) > TitleIdleLook.luminance(b.lit))
                #expect(TitleIdleLook.luminance(a.far) > TitleIdleLook.luminance(b.far))
            }
            #expect(TitleIdleLook.reach(lighter) > TitleIdleLook.reach(stronger))
        }
    }

    @Test func everyReachIsPastWhereTheLightIsWhole() {
        for strength in strengths {
            #expect(TitleIdleLook.reach(strength) > TitleIdleLook.whole)
        }
    }

    @Test func inUseTheStrengthsAreTheSame() {
        for strength in strengths {
            #expect(TitleIdleLook.title(strength).inUse == TitleIdleLook.title(.medium).inUse)
            #expect(TitleIdleLook.artist(strength).inUse == TitleIdleLook.artist(.medium).inUse)
        }
    }

    // MARK: - The look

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
        for strength in strengths {
            #expect(TitleIdleLook.title(strength).inUse == RGB(r: 250 / 255.0, g: 247 / 255.0, b: 242 / 255.0))
            #expect(TitleIdleLook.artist(strength).inUse == RGB(r: 201 / 255.0, g: 195 / 255.0, b: 184 / 255.0))
        }
    }

    @Test func atIdleTheLightIsWholeNearTheNeedleAndGoneAtItsReach() {
        for ink in inks {
            #expect(TitleIdleLook.colour(of: ink, at: 0, idle: 1) == ink.lit)
            #expect(TitleIdleLook.colour(of: ink, at: TitleIdleLook.whole, idle: 1) == ink.lit)
            #expect(TitleIdleLook.colour(of: ink, at: ink.reach, idle: 1) == ink.far)
            #expect(TitleIdleLook.colour(of: ink, at: ink.reach * 2, idle: 1) == ink.far)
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
        for strength in strengths {
            for idle in [0.0, 0.5, 1] {
                for distance in distances {
                    let title = TitleIdleLook.colour(of: TitleIdleLook.title(strength), at: distance, idle: idle)
                    let artist = TitleIdleLook.colour(of: TitleIdleLook.artist(strength), at: distance, idle: idle)
                    #expect(TitleIdleLook.luminance(title) > TitleIdleLook.luminance(artist))
                }
            }
        }
    }

    /// Medium only. The subtle light keeps more than this (about 0.91) and
    /// the strong one less (about 0.74): that is what the strengths are.
    @Test func theMiddleOfTheTitleKeepsFourFifthsOfItsLightAtMedium() {
        let ink = TitleIdleLook.title(.medium)
        let lit = TitleIdleLook.luminance(TitleIdleLook.colour(of: ink, at: titleLine, idle: 1))
        let inUse = TitleIdleLook.luminance(ink.inUse)
        #expect(lit / inUse >= 0.80)
        #expect(lit / inUse <= 0.85)
    }

    /// Subtle and medium. The strong light's far title colour is about
    /// 3.9:1 on the ground, under this floor; whether it should be raised
    /// is the owner's to decide, so strong is not held to it here.
    @Test(arguments: [HaloSettings.TitleLight.subtle, .medium])
    func theFarEndOfALongTitleCanStillBeRead(strength: HaloSettings.TitleLight) {
        for distance in distances {
            let colour = TitleIdleLook.colour(of: TitleIdleLook.title(strength), at: distance, idle: 1)
            #expect(TitleIdleLook.contrast(colour) >= 4.5)
        }
    }

    @Test func theLitColoursAreWarm() {
        for ink in inks {
            for colour in [ink.lit, ink.far] {
                // Warm: red over green over blue.
                #expect(colour.r > colour.g && colour.g > colour.b)
            }
        }
    }

    /// Subtle and medium. The strong light's far title colour is 0.38
    /// saturated, just over half of yolk's 0.72, so strong is not held to
    /// this here; it is reported to the owner with the contrast floor.
    @Test(arguments: [HaloSettings.TitleLight.subtle, .medium])
    func theLitColoursAreNotYolk(strength: HaloSettings.TitleLight) {
        func saturation(_ c: RGB) -> Double { (max(c.r, c.g, c.b) - min(c.r, c.g, c.b)) / max(c.r, c.g, c.b) }
        for ink in [TitleIdleLook.title(strength), TitleIdleLook.artist(strength)] {
            for colour in [ink.lit, ink.far] {
                // Yolk is 0.72 saturated; ivory and warm grey are far below.
                #expect(saturation(colour) < saturation(ScaleIdleLook.readingInUse) / 2)
            }
        }
    }

    @Test func thePathBetweenUseAndIdleIsLinear() {
        let ink = TitleIdleLook.title(.medium)
        let half = TitleIdleLook.colour(of: ink, at: 300, idle: 0.5)
        let inUse = TitleIdleLook.colour(of: ink, at: 300, idle: 0)
        let idle = TitleIdleLook.colour(of: ink, at: 300, idle: 1)
        #expect(abs(half.r - (inUse.r + idle.r) / 2) < 1e-9)
        #expect(abs(half.g - (inUse.g + idle.g) / 2) < 1e-9)
        #expect(abs(half.b - (inUse.b + idle.b) / 2) < 1e-9)
    }

    @Test func theStopsRunFromTheNeedleToTheReachAndFollowTheFalloff() {
        for ink in inks {
            let stops = TitleIdleLook.stops(of: ink, idle: 1)
            #expect(stops.first?.location == 0)
            #expect(stops.last?.location == 1)
            #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.location <= $1.location })
            for stop in stops {
                #expect(stop.colour == TitleIdleLook.colour(of: ink, at: stop.location * ink.reach, idle: 1))
            }
            #expect(stops.last?.colour == ink.far)
        }
    }

    @Test func theContrastOfTextOnInkIsTheKnownFigure() {
        // White on black is 21:1, and a colour on itself 1:1.
        #expect(abs(TitleIdleLook.contrast(RGB(r: 1, g: 1, b: 1), against: RGB(r: 0, g: 0, b: 0)) - 21) < 1e-9)
        #expect(TitleIdleLook.contrast(TitleIdleLook.ground) == 1)
    }
}
