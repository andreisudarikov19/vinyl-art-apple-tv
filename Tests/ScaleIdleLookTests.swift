import Foundation
import Testing
@testable import VinylForAppleTV

struct ScaleIdleLookTests {
    @Test func theTapeFadesOverTheOuterTenthWhenNothingStandsAtItsEnds() {
        let reach = ScaleEndFade.reach(clear: 0, width: 1200)
        #expect(reach.gone == 0)
        #expect(reach.whole == 0.1)
    }

    @Test func theTapeIsGoneUnderTheDiscogsLineAndWholeSoonAfter() {
        let reach = ScaleEndFade.reach(clear: Double(GalleryNotice.scaleClearance), width: 1200)
        // The box starts at 360 pt; the line in focus ends at 436 pt.
        #expect(360 + reach.gone * 1200 >= 436)
        #expect(abs(reach.whole - reach.gone - ScaleEndFade.rise) < 1e-9)
        #expect(reach.whole < 0.15)
    }

    @Test func fullyInUseEverythingIsFullBright() {
        #expect(ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.tape, idle: 0) == 1)
        #expect(ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.reading, idle: 0) == 1)
        #expect(ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.needle, idle: 0) == 1)
    }

    @Test func idleDropsTheTapeToThirtyAndTheReadingToSeventyAndKeepsTheNeedleLit() {
        #expect(abs(ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.tape, idle: 1) - 0.3) < 1e-9)
        #expect(abs(ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.reading, idle: 1) - 0.7) < 1e-9)
        #expect(ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.needle, idle: 1) == 1)
    }

    @Test func theNeedlesOwnGlowStaysAtIdle() {
        #expect(ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.glow, idle: 1) == 1)
    }

    @Test func inUseTheReadingIsPlainYolkEverywhere() {
        for stop in ScaleIdleLook.readingColours(idle: 0) {
            #expect(stop.colour == ScaleIdleLook.readingInUse)
        }
    }

    @Test func atIdleTheReadingDimsWithDistanceFromTheNeedle() {
        let stops = ScaleIdleLook.readingColours(idle: 1)
        #expect(stops.first?.location == 0)
        #expect(stops.last?.location == 1)
        // Each stop is darker than the one nearer the needle.
        let brightness = stops.map { $0.colour.r + $0.colour.g + $0.colour.b }
        #expect(zip(brightness, brightness.dropFirst()).allSatisfy { $0 > $1 })
        // Beside the needle it is lighter than yolk; far away, much darker.
        let yolk = ScaleIdleLook.readingInUse
        #expect(brightness[0] > yolk.r + yolk.g + yolk.b)
        #expect(brightness[brightness.count - 1] < (yolk.r + yolk.g + yolk.b) / 2)
    }

    @Test func thePathBetweenUseAndIdleIsLinear() {
        // Halfway through the 0.8 s change, a level sits halfway between its two ends.
        #expect(abs(ScaleIdleLook.opacity(idleLevel: ScaleIdleLook.reading, idle: 0.5) - 0.85) < 1e-9)
    }

    @Test func inUseTheTapeRunsTheWholeBox() {
        for x in [0.0, 100, 600, 1100, 1200] {
            #expect(ScaleIdleLook.tapeReach(at: x, width: 1200, idle: 0) == 1)
        }
    }

    @Test func idleDrawsTheTapeInTowardTheNeedle() {
        // Gone within 20% of the box from either end (240 pt of 1200).
        #expect(ScaleIdleLook.tapeReach(at: 0, width: 1200, idle: 1) == 0)
        #expect(ScaleIdleLook.tapeReach(at: 240, width: 1200, idle: 1) == 0)
        #expect(ScaleIdleLook.tapeReach(at: 960, width: 1200, idle: 1) == 0)
        // Whole from 42% (504 pt), and at the needle.
        #expect(abs(ScaleIdleLook.tapeReach(at: 504, width: 1200, idle: 1) - 1) < 1e-9)
        #expect(ScaleIdleLook.tapeReach(at: 600, width: 1200, idle: 1) == 1)
        // Half way through the fade (31%, 372 pt), half is left.
        #expect(abs(ScaleIdleLook.tapeReach(at: 372, width: 1200, idle: 1) - 0.5) < 1e-9)
        #expect(abs(ScaleIdleLook.tapeReach(at: 828, width: 1200, idle: 1) - 0.5) < 1e-9)
    }
}
