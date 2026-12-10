import Testing
@testable import VinylForAppleTV

struct SettingsMarkupTests {
    typealias Run = SettingsMarkup.Run

    @Test func plainTextIsOneRun() {
        #expect(SettingsMarkup.runs("The background stays still.") == [.plain("The background stays still.")])
        #expect(SettingsMarkup.runs("") == [])
    }

    @Test func doubleAsterisksMarkAName() {
        #expect(SettingsMarkup.runs("**Grid**") == [.name("Grid")])
        #expect(SettingsMarkup.runs("In the **Grid**, the wall dims.") == [.plain("In the "), .name("Grid"), .plain(", the wall dims.")])
    }

    @Test func backticksMarkAValue() {
        #expect(SettingsMarkup.runs("`15 seconds`") == [.value("15 seconds")])
        #expect(SettingsMarkup.runs("It says `HALO ON`.") == [.plain("It says "), .value("HALO ON"), .plain(".")])
    }

    @Test func namesAndValuesMix() {
        #expect(SettingsMarkup.runs("**Starts after** is `15 seconds`, **Gallery** is `On`") == [
            .name("Starts after"), .plain(" is "), .value("15 seconds"), .plain(", "), .name("Gallery"), .plain(" is "), .value("On"),
        ])
    }

    @Test func aMarkerWithoutItsPartnerStaysAsTyped() {
        #expect(SettingsMarkup.runs("Two ** stars") == [.plain("Two ** stars")])
        #expect(SettingsMarkup.runs("A ` tick") == [.plain("A ` tick")])
        #expect(SettingsMarkup.runs("**Grid** and **more") == [.name("Grid"), .plain(" and **more")])
        #expect(SettingsMarkup.runs("`On` or `Off") == [.value("On"), .plain(" or `Off")])
        #expect(SettingsMarkup.runs("One * star") == [.plain("One * star")])
    }

    @Test func emptyMarksStayAsTyped() {
        #expect(SettingsMarkup.runs("****") == [.plain("****")])
        #expect(SettingsMarkup.runs("``") == [.plain("``")])
    }

    @Test func voiceOverReadsThePlainWords() {
        #expect(SettingsMarkup.plain("The **Gallery** waits `15 seconds`.") == "The Gallery waits 15 seconds.")
        #expect(SettingsMarkup.plain("Two ** stars") == "Two ** stars")
    }

    @Test func aValueIsALittleSmallerButNeverUnderTheSmallestSize() {
        #expect(SettingsMarkup.valueSize(beside: Theme.Size.control) == 27)
        #expect(SettingsMarkup.valueSize(beside: Theme.Size.small) == Theme.Size.small)
    }
}
