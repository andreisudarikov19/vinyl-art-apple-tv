import Foundation
import Testing
@testable import VinylFlow

struct UserAgentTests {
    @Test func namesTheVersionAndTheSupportPage() {
        let userAgent = UserAgent.string(infoDictionary: ["CFBundleShortVersionString": "0.18.2"])
        #expect(userAgent == "VinylFlow/0.18.2 ( https://andreisudarikov19.github.io/vinylflow/support.html )")
    }

    @Test func leavesOutAMissingVersion() {
        let expected = "VinylFlow ( https://andreisudarikov19.github.io/vinylflow/support.html )"
        #expect(UserAgent.string(infoDictionary: [:]) == expected)
        #expect(UserAgent.string(infoDictionary: ["CFBundleShortVersionString": ""]) == expected)
        #expect(UserAgent.string(infoDictionary: nil) == expected)
    }

    @Test func appBundleSuppliesAVersion() {
        #expect(UserAgent.app.hasPrefix("VinylFlow/"))
    }
}
