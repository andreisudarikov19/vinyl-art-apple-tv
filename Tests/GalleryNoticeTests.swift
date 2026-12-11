import SwiftUI
import Testing
@testable import VinylForAppleTV

struct GalleryNoticeTests {
    @Test func leftAndRightOnTheCoversBrowse() {
        #expect(GalleryNotice.move(.left, from: .covers) == .browse(-1))
        #expect(GalleryNotice.move(.right, from: .covers) == .browse(1))
    }

    @Test func upFromTheCoversStillGoesToTheToolbar() {
        #expect(GalleryNotice.move(.up, from: .covers) == .toolbar)
        #expect(GalleryNotice.move(.up, from: .covers, isEmpty: true) == .toolbar)
    }

    @Test func downFromTheCoversGoesToTheDiscogsLine() {
        #expect(GalleryNotice.move(.down, from: .covers) == .focus(.notice))
    }

    @Test func anEmptyListHasNoLineToGoTo() {
        #expect(GalleryNotice.move(.down, from: .covers, isEmpty: true) == .nothing)
    }

    @Test func upAndRightFromTheLineReturnToTheCovers() {
        #expect(GalleryNotice.move(.up, from: .notice) == .focus(.covers))
        #expect(GalleryNotice.move(.right, from: .notice) == .focus(.covers))
    }

    @Test func theLineNeverMovesTheCovers() {
        #expect(GalleryNotice.move(.left, from: .notice) == .nothing)
        #expect(GalleryNotice.move(.down, from: .notice) == .nothing)
    }

    @Test func theHaloWaitsOnlyWhileTheCoversHaveFocusAndThePanelIsClosed() {
        #expect(GalleryNotice.haloMayStart(coversFocused: true, panelShown: false))
        #expect(!GalleryNotice.haloMayStart(coversFocused: false, panelShown: false))
        #expect(!GalleryNotice.haloMayStart(coversFocused: false, panelShown: true))
        #expect(!GalleryNotice.haloMayStart(coversFocused: true, panelShown: true))
    }

    @Test func theLineGoesTheWayOfTheCountAtIdleUnlessItHasFocus() {
        #expect(GalleryNotice.opacity(idle: false, focused: false) == 1)
        #expect(GalleryNotice.opacity(idle: true, focused: false) == ScaleIdleLook.count)
        #expect(GalleryNotice.opacity(idle: true, focused: true) == 1)
    }

    @Test func thePanelClearsTheScalesRow() {
        #expect(GalleryNotice.panelTop + GalleryNotice.panelSize.height < 944)
    }
}
