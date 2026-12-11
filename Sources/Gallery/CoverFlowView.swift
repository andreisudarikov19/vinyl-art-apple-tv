import Nuke
import NukeUI
import SwiftData
import SwiftUI

/// Moves the cover to a place in the list (a sort or filter change, a
/// suggestion, the return from a record). `takesFocus` also puts focus on
/// the cover. Each request is new, so the same place can be asked for again.
struct CoverReveal: Equatable {
    let index: Int
    let takesFocus: Bool
    private let token = UUID()

    init(index: Int, takesFocus: Bool) {
        self.index = index
        self.takesFocus = takesFocus
    }
}

/// Classic Cover Flow browse mode: a 3D carousel of album covers with mirror
/// reflections over black, with the tide behind the centered cover (spec 06).
/// The carousel is one focusable control — left/right move through
/// covers, center-click opens the record. Only a window of covers around the
/// selection renders, so it scales to large collections. The one other
/// control is the Discogs line on the scale's row, a swipe down from the
/// covers (`GalleryNotice`).
struct CoverFlowView: View {
    let releases: [CachedRelease]
    var onOpen: (CachedRelease) -> Void
    /// Called on swipe-up. This view's onMoveCommand consumes the up gesture,
    /// so the parent uses this to move focus to the toolbar explicitly.
    var onMoveUp: () -> Void = {}
    /// A place to move the cover to; see `CoverReveal`.
    var reveal: CoverReveal?
    /// Reports the record under the needle, so the gallery can keep it there
    /// when the sort or filter changes.
    var onBrowse: (Int) -> Void = { _ in }
    /// The scale under the cover: one group per entry of `releases`.
    var tape = ScaleTape(groups: [])
    /// The order and filter `releases` is in. While it stays the same and
    /// the list changes, the cover stays on its record.
    var arrangement: GalleryArrangement?
    /// True while the tide moves. The gallery toolbar fades with it, so the
    /// gallery owns the flag and the toolbar reads it.
    @Binding var tideEngaged: Bool
    /// True while the Discogs panel is open. The gallery owns the flag: the
    /// toolbar goes away under the panel.
    @Binding var noticePanelShown: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedIndex: Int
    @State private var didGrabInitialFocus = false
    @FocusState private var focused: Bool
    /// The Discogs line has focus.
    @FocusState private var noticeFocused: Bool

    @Query private var preferences: [UserPreferences]
    @State private var tidePalette: HaloPalette = .placeholder
    /// Runs only while the tide moves, so it resumes where it stopped.
    @State private var tideClock = TideClock()
    /// The tide's fade: in over three seconds when it starts, out when a press stops it.
    @State private var tideOpacity: Double = 0
    @State private var haloIdleTask: Task<Void, Never>?

    /// The Gallery's switch, Ambient halo › Gallery. On by default.
    private var isAutoHalo: Bool {
        (preferences.first?.haloSettings ?? HaloSettings()).gallery == .on
    }

    /// Seconds without a press before the tide, Ambient halo › Starts after.
    private var haloWait: TimeInterval {
        (preferences.first?.haloSettings ?? HaloSettings()).wait.seconds
    }

    /// How strongly the needle lights the title, Ambient halo › Title light.
    private var titleLight: HaloSettings.TitleLight {
        (preferences.first?.haloSettings ?? HaloSettings()).titleLight
    }

    /// `landingID` is the record the cover flow opens on, at launch and when
    /// the Grid gives way to it. It is read once, when the view is made: the
    /// cover is there from the first frame, with no glide from the first
    /// record. Nil, or a record not in `releases`, opens at the start.
    init(
        releases: [CachedRelease],
        onOpen: @escaping (CachedRelease) -> Void,
        onMoveUp: @escaping () -> Void = {},
        landingID: Int? = nil,
        reveal: CoverReveal? = nil,
        onBrowse: @escaping (Int) -> Void = { _ in },
        tape: ScaleTape = ScaleTape(groups: []),
        arrangement: GalleryArrangement? = nil,
        tideEngaged: Binding<Bool>,
        noticePanelShown: Binding<Bool> = .constant(false)
    ) {
        self.releases = releases
        self.onOpen = onOpen
        self.onMoveUp = onMoveUp
        self.reveal = reveal
        self.onBrowse = onBrowse
        self.tape = tape
        self.arrangement = arrangement
        _tideEngaged = tideEngaged
        _noticePanelShown = noticePanelShown
        _selectedIndex = State(initialValue: GalleryArranger.index(of: landingID, in: releases))
    }

    // Tuning knobs
    // The vertical budget is spec 01 (design-handoff/specs/01-gallery-and-scale.md),
    // in points from the top of a 1080 pt screen. The cover is 552 pt square.
    private let coverSize: CGFloat = 552
    /// Cover (166 to 718) and its reflection (to 801): 15% of the cover's height.
    private var reflectionHeight: CGFloat { coverSize * 0.15 }
    private let coverTop: CGFloat = 166
    /// The album title starts 20 pt under the reflection.
    private let titleGap: CGFloat = 20
    /// The scale's box, 944 to 1016. The count and the Discogs line are
    /// centred on it, one at each margin.
    private let scaleBoxTop: CGFloat = 944
    private let scaleBoxHeight: CGFloat = 72
    /// The screen in points; the layout above is placed on it directly.
    private let screenSize = CGSize(width: 1920, height: 1080)
    private let windowRadius = 6
    private let sideAngle: Double = 58
    private let sideScale: CGFloat = 0.84

    var body: some View {
        ZStack(alignment: .top) {
            background
            fades
            // The layout is placed from the top of the screen, not the safe
            // area, so the numbers in spec 01 apply directly.
            carousel
                .padding(.top, releases.isEmpty ? 0 : coverTop)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if !releases.isEmpty {
                countLabel
                scale
                noticeScrim
                noticePanel
                // Over the ink, so the line in focus stays lit under its panel.
                discogsNotice
            }
        }
        .ignoresSafeArea()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: selectedIndex) { await refreshBackdrop() }
        .onChange(of: tideEngaged) { _, engaged in
            if engaged {
                tideClock.start(at: Date())
                withAnimation(.easeInOut(duration: TideTiming.galleryFadeIn)) { tideOpacity = 1 }
            } else {
                tideClock.stop(at: Date())
                withAnimation(.easeInOut(duration: TideTiming.galleryFadeOut)) { tideOpacity = 0 }
            }
        }
        .onChange(of: focused) { _, isFocused in
            // When focus leaves CoverFlow (e.g. up to the toolbar), the user
            // is no longer browsing here; cancel the idle timer so the halo
            // doesn't engage behind the scenes. When focus returns, re-arm.
            if isFocused {
                restartHaloIdleTimer()
            } else {
                cancelHaloIdleTimer()
            }
        }
        .onChange(of: noticeFocused) { _, isFocused in
            // Moving off the line closes its panel, so the covers are never
            // steered behind it.
            if !isFocused { setNoticePanel(false) }
        }
        .onDisappear { noticePanelShown = false }
        .onChange(of: reveal) { _, request in
            guard let request else { return }
            selectedIndex = min(max(request.index, 0), max(releases.count - 1, 0))
            // A pushed record hands focus back only after its pop settles, so
            // the cover takes focus a moment later, not at once.
            if request.takesFocus {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(1000))
                    focused = true
                }
            }
        }
        .onChange(of: BrowsedList(ids: releases.map(\.releaseId), arrangement: arrangement)) { old, new in
            // A refresh added or removed records, or moved one: the cover
            // stays on its record, at once and with focus where it is. A new
            // order or filter is not handled here: the gallery asks for the
            // place with `reveal`, and the cover glides to it.
            guard old.arrangement == new.arrangement,
                  let place = GalleryArranger.index(following: selectedIndex, from: old.ids, to: new.ids),
                  place != selectedIndex else { return }
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { selectedIndex = place }
        }
        .onChange(of: selectedIndex, initial: true) { _, index in
            guard releases.indices.contains(index) else { return }
            onBrowse(releases[index].releaseId)
        }
        .suppressesScreensaver(tideEngaged)
    }

    /// The focusable carousel: the cover row and the centred record's title
    /// block. Left and right move through covers, centre-click opens the
    /// record, and down moves focus to the Discogs line.
    private var carousel: some View {
        Button {
            if releases.indices.contains(selectedIndex) {
                onOpen(releases[selectedIndex])
            }
        } label: {
            Group {
                if releases.isEmpty {
                    Text("No matches")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.5))
                } else {
                    VStack(spacing: 0) {
                        flow
                            .frame(height: coverSize + reflectionHeight)
                        metadata
                            .padding(.top, titleGap)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: releases.isEmpty ? .infinity : nil)
        }
        .buttonStyle(PlainNoFocusStyle())
        .focusEffectDisabled()
        .focused($focused)
        // One control for the whole carousel, so it takes the centred
        // record's name, worded as the mosaic words its tiles.
        .accessibilityLabel(current?.galleryAccessibilityLabel ?? String(localized: "No matches"))
        .accessibilityHint(releases.isEmpty ? "" : "Swipe left or right to move through your records. Swipe down for the Discogs line.")
        .onMoveCommand { direction in
            switch GalleryNotice.move(direction, from: .covers, isEmpty: releases.isEmpty) {
            case .browse(let step):
                move(step)
                restartHaloIdleTimer()
            case .toolbar: onMoveUp() // onMoveCommand consumes up; hand focus to the toolbar
            case .focus(.notice): focusNotice() // and down: hand focus to the Discogs line
            case .focus(.covers), .nothing: break
            }
        }
        // Grab focus only on the first appearance — not when the view
        // re-appears after a toolbar menu closes (that would steal focus back
        // from the toolbar).
        .onAppear {
            guard !didGrabInitialFocus else { return }
            didGrabInitialFocus = true
            focused = true
        }
    }

    // MARK: - Pieces

    /// The tide behind the centre cover (design-handoff/specs/06-ambient-tide.md):
    /// the still low-tide glow, and the moving tide over it while the switch is
    /// on and the tide has started.
    private var background: some View {
        ZStack {
            Theme.ink
            TideGlow(shape: .gallery, main: tidePalette.main, reach: 0)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !tideEngaged)) { context in
                TideGlow(shape: .gallery, main: tidePalette.main, reach: tideReach(at: context.date))
            }
            .opacity(tideOpacity)
        }
        .ignoresSafeArea()
    }

    /// How far in the tide is at `date`: 0 at low tide, 1 at high tide.
    private func tideReach(at date: Date) -> Double {
        reduceMotion
            ? Tide.reducedMotionReach
            : Tide.reach(running: TideTiming.galleryHeadStart + tideClock.running(at: date))
    }

    /// The tide's light on the side covers (GalleryIdle.jpg). The covers fill
    /// the row, so the glow behind them is hidden; here the same glow is drawn
    /// again over the side covers and under the centre one, at half strength.
    /// The side covers sink into the colour and the centre cover stands out.
    /// A view of no size carries it, so the carousel's layout is untouched.
    private var tideSpill: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .overlay {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !tideEngaged)) { context in
                    TideGlow(shape: .gallery, main: tidePalette.main, reach: tideReach(at: context.date))
                }
                .frame(width: screenSize.width, height: screenSize.height)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .white, location: 0),
                            .init(color: .white, location: TideLight.spillFadeStart),
                            .init(color: .clear, location: TideLight.spillFadeEnd),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .offset(y: tideSpillOffset)
                .opacity(TideLight.spill * tideOpacity)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// Moves the spill so its glow is centred where the background's is:
    /// on the centre cover. The carrier sits at the middle of the cover and
    /// its reflection; the glow's origin sits above the middle of its frame.
    private var tideSpillOffset: CGFloat {
        (0.5 - TideShape.gallery.origin.y) * screenSize.height - reflectionHeight / 2
    }

    /// A rim of light around the centre cover while the tide moves: a
    /// cover-sized patch of the sleeve's lifted colour, blurred, behind it.
    private var tideRim: some View {
        Rectangle()
            .fill(TideLight.rimColour(main: tidePalette.main).rgb.color)
            .frame(
                width: coverSize * CGFloat(TideLight.rimScale),
                height: coverSize * CGFloat(TideLight.rimScale)
            )
            .blur(radius: TideLight.rimBlur)
            .opacity(TideLight.rimStrength * tideOpacity)
            .offset(y: -reflectionHeight / 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The ink fades (spec 01): the glow darkens to ink toward the left and
    /// right edges, ink sits behind the toolbar's top 160 pt, and behind the
    /// title and scale's bottom 270 pt, so yolk and white keep their contrast.
    private var fades: some View {
        ZStack {
            LinearGradient(
                stops: [
                    .init(color: Theme.ink.opacity(0.9), location: 0),
                    .init(color: Theme.ink.opacity(0), location: 0.22),
                    .init(color: Theme.ink.opacity(0), location: 0.78),
                    .init(color: Theme.ink.opacity(0.9), location: 1),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            // While the tide moves, most of the ink at the sides gives way.
            .opacity(1 - TideLight.sideFadeLift * tideOpacity)
            VStack(spacing: 0) {
                LinearGradient(
                    stops: [
                        .init(color: Theme.ink.opacity(0.95), location: 0),
                        .init(color: Theme.ink.opacity(0.85), location: 0.5),
                        .init(color: Theme.ink.opacity(0), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 160)
                // The toolbar's ink goes with the toolbar. While the tide moves,
                // the glow above the cover shows (GalleryIdle.jpg). This departs
                // from spec 06's "ink fades at every state": see the PR.
                .opacity(1 - tideOpacity)
                Spacer(minLength: 0)
                LinearGradient(
                    stops: [
                        .init(color: Theme.ink.opacity(0), location: 0),
                        .init(color: Theme.ink.opacity(0.95), location: 0.3),
                        .init(color: Theme.ink.opacity(0.95), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 270)
            }
        }
        .ignoresSafeArea()
    }

    /// The scale under the cover, 944 to 1016 pt. It goes to its idle look
    /// while the halo is on.
    private var scale: some View {
        Group {
            switch preferences.first?.scaleStyle ?? .slideRule {
            case .slideRule:
                SlideRuleScale(
                    tape: tape, current: selectedIndex, total: releases.count, idle: tideEngaged,
                    clearEnds: GalleryNotice.scaleClearance
                )
            case .glassLens:
                GlassLensScale(
                    tape: tape, current: selectedIndex, total: releases.count, idle: tideEngaged,
                    clearEnds: GalleryNotice.scaleClearance
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .padding(.top, scaleBoxTop)
    }

    /// "214 / 612", DM Mono 25 in quiet, right-aligned at the 80 pt margin and
    /// centred on the scale's box. Counts the browsed list, so a genre filter
    /// shows its own total. VoiceOver hears the count from the scale. Idle
    /// hides it, as in GalleryIdle.jpg; the first press brings it back.
    private var countLabel: some View {
        HStack {
            Spacer(minLength: 0)
            Text("\(selectedIndex + 1) / \(releases.count)")
                .font(Theme.mono(Theme.Size.small))
                .foregroundStyle(Theme.quiet)
                .opacity(tideEngaged ? ScaleIdleLook.count : 1)
                .animation(.easeInOut(duration: 0.8), value: tideEngaged)
        }
        .padding(.trailing, Theme.safeSide)
        .frame(height: scaleBoxHeight)
        .frame(maxWidth: .infinity, alignment: .top)
        .padding(.top, scaleBoxTop)
        .accessibilityHidden(true)
    }

    /// The Discogs attribution, which Discogs' API terms require beside its
    /// data: the record screen's button, on the scale's row at the left
    /// margin, across from the count. Selecting it shows a QR code of the
    /// page of the record in view, as tvOS cannot open links. While the halo
    /// is on it is hidden with the count, unless it has focus.
    private var discogsNotice: some View {
        Button {
            // A press here is a press: the halo's count starts again.
            restartHaloIdleTimer()
            setNoticePanel(!noticePanelShown)
        } label: {
            DiscogsNoticeLabel()
        }
        .buttonStyle(DiscogsNoticeButtonStyle())
        // Turns off tvOS's system focus block so only the label's own pill shows.
        .focusEffectDisabled()
        .focused($noticeFocused)
        .accessibilityHint("Shows a QR code for this release on discogs.com.")
        // Focus stays on the line while its panel is open, as nothing on the
        // panel takes focus. Menu closes the panel and leaves focus here;
        // with the panel closed, Menu calls the toolbar as it does on the covers.
        .onExitCommand(perform: noticePanelShown ? { setNoticePanel(false) } : nil)
        .onMoveCommand { direction in
            // Up and Right go back to the covers. Left and Down are taken
            // too, so focus does not wander off the screen.
            if GalleryNotice.move(direction, from: .notice) == .focus(.covers) {
                focused = true
            }
        }
        .opacity(GalleryNotice.opacity(idle: tideEngaged, focused: noticeFocused))
        .animation(.easeInOut(duration: 0.8), value: tideEngaged)
        // The label keeps room for its focus pill at the sides; pull it back
        // so the icon sits on the margin.
        .padding(.leading, Theme.safeSide - DiscogsNoticeLabel.sidePadding)
        .frame(height: scaleBoxHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, scaleBoxTop)
    }

    /// Ink over the whole Gallery while the Discogs panel is open.
    private var noticeScrim: some View {
        Theme.ink
            .opacity(noticePanelShown ? GalleryNotice.scrim : 0)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The Discogs panel for the record in view, centred over the dimmed
    /// Gallery above the scale's row. Nothing on it takes focus.
    @ViewBuilder
    private var noticePanel: some View {
        if noticePanelShown, let current {
            DiscogsReleasePanel(releaseId: current.releaseId)
                .frame(width: GalleryNotice.panelSize.width, height: GalleryNotice.panelSize.height)
                .padding(.top, GalleryNotice.panelTop)
                .transition(.opacity)
        }
    }

    private var flow: some View {
        ZStack {
            ForEach(visibleIndices, id: \.self) { index in
                let d = index - selectedIndex
                CoverFlowCard(
                    release: releases[index],
                    coverSize: coverSize,
                    prominent: d == 0,
                    lit: d == 0 ? tideOpacity : 0
                )
                    .scaleEffect(d == 0 ? 1 : sideScale)
                    .rotation3DEffect(
                        .degrees(rotation(for: d)),
                        axis: (x: 0, y: 1, z: 0),
                        anchor: .center,
                        perspective: 0.55
                    )
                    .offset(x: xOffset(for: d))
                    .zIndex(Double(-abs(d)))
                    .opacity(opacity(for: d))
            }
            // Between the side covers (-1 and below) and the centre cover (0).
            tideSpill
                .zIndex(-0.5)
            tideRim
                .zIndex(-0.25)
        }
        .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.82), value: selectedIndex)
    }

    /// The album title leads (Fraunces 52/56, text colour) and the artist
    /// follows (Inter 29/36, body colour): title 821 to 877, artist 883 to 919.
    /// While the halo is on, the needle lights both (`TitleIdleLook`), as
    /// strongly as Settings says.
    private var metadata: some View {
        VStack(spacing: 6) {
            Text(current?.title ?? "")
                .font(Theme.serif(Theme.Size.albumTitle))
                .tracking(-Theme.Size.albumTitle * 0.02)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .frame(height: 56)
                .litByNeedle(TitleIdleLook.title(titleLight), idle: tideEngaged, light: needleLight)
            Text(current?.artistDisplayName ?? "")
                .font(Theme.sans(Theme.Size.control))
                .foregroundStyle(Theme.body)
                .lineLimit(1)
                .frame(height: 36)
                .litByNeedle(TitleIdleLook.artist(titleLight), idle: tideEngaged, light: needleLight)
        }
        .padding(.horizontal, Theme.safeSide)
    }

    /// The needle's light on the screen: the middle of the scale's box, just
    /// under the needle's tip.
    private var needleLight: CGPoint {
        CGPoint(x: screenSize.width / 2, y: scaleBoxTop + ScaleIdleLook.lightBelowBoxTop)
    }

    // MARK: - Layout math

    private var visibleIndices: [Int] {
        let lo = max(0, selectedIndex - windowRadius)
        let hi = min(releases.count - 1, selectedIndex + windowRadius)
        return lo <= hi ? Array(lo...hi) : []
    }

    private var current: CachedRelease? {
        guard releases.indices.contains(selectedIndex) else { return nil }
        return releases[selectedIndex]
    }

    private func rotation(for d: Int) -> Double {
        d == 0 ? 0 : (d > 0 ? -sideAngle : sideAngle)
    }

    private func xOffset(for d: Int) -> CGFloat {
        guard d != 0 else { return 0 }
        let centerGap = coverSize * 0.60
        let sideStep = coverSize * 0.26
        let magnitude = centerGap + CGFloat(abs(d) - 1) * sideStep
        return d > 0 ? magnitude : -magnitude
    }

    private func opacity(for d: Int) -> Double {
        let fadeFrom = windowRadius - 2
        guard abs(d) > fadeFrom else { return 1 }
        let extra = Double(abs(d) - fadeFrom)
        return max(0.15, 1 - extra * 0.4)
    }

    // MARK: - Behavior

    /// Moves focus from the covers to the Discogs line. Asked for a moment
    /// later, not inside the remote's own move, which tvOS is still settling
    /// and would otherwise win. The halo stops first: it hides the line, and
    /// tvOS gives no focus to what cannot be seen.
    private func focusNotice() {
        restartHaloIdleTimer()
        Task { @MainActor in
            noticeFocused = true
        }
    }

    /// Shows or hides the Discogs panel over the Gallery.
    private func setNoticePanel(_ shown: Bool) {
        guard shown != noticePanelShown else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: GalleryNotice.panelFade)) {
            noticePanelShown = shown
        }
    }

    private func move(_ delta: Int) {
        let next = max(0, min(releases.count - 1, selectedIndex + delta))
        guard next != selectedIndex else { return }
        selectedIndex = next
    }

    /// Refreshes the tide's colour when the focused cover changes. It does not
    /// touch the idle countdown: that counts from the last press (Left, Right)
    /// or focus change, not from when a cover image arrives. A slow image
    /// used to push the countdown back by its whole load time.
    private func refreshBackdrop() async {
        guard let url = current?.preferredCoverURL,
              let image = try? await ImagePipeline.shared.image(for: url) else {
            return
        }
        tidePalette = HaloPalette.sleeve(from: image) ?? .placeholder
    }

    /// Cancels any in-flight idle countdown and starts a fresh wait.
    /// The tide stops immediately; it starts again after the wait set in
    /// Settings, read when the count starts.
    /// No-op when the Gallery's switch is off.
    private func restartHaloIdleTimer() {
        haloIdleTask?.cancel()
        tideEngaged = false
        guard isAutoHalo, focused else { return }
        haloIdleTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(haloWait))
            guard !Task.isCancelled,
                  GalleryNotice.haloMayStart(coversFocused: focused, panelShown: noticePanelShown) else { return }
            tideEngaged = true
        }
    }

    private func cancelHaloIdleTimer() {
        haloIdleTask?.cancel()
        haloIdleTask = nil
        tideEngaged = false
    }
}

/// The list under the cover and the order it is in, watched as one value.
private struct BrowsedList: Equatable {
    let ids: [Int]
    let arrangement: GalleryArrangement?
}

/// A single Cover Flow card: the cover with a faded mirror reflection beneath.
private struct CoverFlowCard: View {
    let release: CachedRelease
    let coverSize: CGFloat
    let prominent: Bool
    /// 0 in use, 1 while the tide's rim of light is behind this cover: its
    /// dark shadow gives way, or it would ring the cover inside the light.
    var lit: Double = 0

    var body: some View {
        VStack(spacing: 0) {
            coverImage
                .shadow(color: .black.opacity(0.55 * (1 - lit)), radius: prominent ? 32 : 14, y: 14)
            coverImage
                .scaleEffect(x: 1, y: -1)
                .frame(width: coverSize, height: coverSize * 0.15, alignment: .top)
                .clipped()
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.4), location: 0),
                            .init(color: .clear, location: 0.95),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        }
    }

    private var coverImage: some View {
        FittedSleeve(url: release.preferredCoverURL)
            .frame(width: coverSize, height: coverSize)
    }
}

/// Renders only the label — no focus ring or scale. The Cover Flow is one
/// full-screen control, so any default focus chrome just frames the screen.
private struct PlainNoFocusStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}
