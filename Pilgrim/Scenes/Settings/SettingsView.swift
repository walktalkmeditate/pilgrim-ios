import SwiftUI
import CoreStore

struct SettingsView: View {
    /// Nil while Ink is off.
    var world: InkWorld?

    @Environment(\.inkPaper) private var inkPaper
    /// The size of the page, and what the clock and the bar take of it.
    @State private var page: (width: CGFloat, covered: CGFloat) = (0, 0)
    @State private var place = ScrollPosition()
    @State private var depth = InkDepth()
    /// The painting at the top is still behind the clock.
    @State private var isUnderSky = true
    /// The first words have reached the bar. By then the painting behind its title is faint enough to read on.
    @State private var isPastLand = false
    private var isNamed: Bool { inkPaper == nil || isPastLand }
    /// How high the land at the top lies when Ink is on.
    private var landHeight: CGFloat { max(0, page.width * InkSettingsTop.words - page.covered) }
    @StateObject private var permissionVM = PermissionStatusViewModel()
    @EnvironmentObject private var appearanceManager: AppearanceManager
    @State private var walkCount = 0
    @State private var totalDistance: Double = 0
    @State private var totalMeditationSeconds: TimeInterval = 0
    @State private var firstWalkDate: Date?
    @State private var hasAppeared = false
    @State private var aboutBreathing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        return NavigationStack {
            ScrollView {
                VStack(spacing: Constants.UI.Padding.big) {
                    pullToRevealTagline
                    PracticeSummaryHeader(
                        walkCount: walkCount,
                        totalDistanceMeters: totalDistance,
                        totalMeditationSeconds: totalMeditationSeconds,
                        firstWalkDate: firstWalkDate
                    )
                    .cardEntrance(hasAppeared: hasAppeared, delay: 0.0, reduceMotion: reduceMotion)
                    .padding(.top, inkPaper == nil ? 0 : landHeight)
                    PracticeCard()
                        .cardEntrance(hasAppeared: hasAppeared, delay: 0.1, reduceMotion: reduceMotion)
                    AtmosphereCard(inkViews: world?.views)
                        .cardEntrance(hasAppeared: hasAppeared, delay: 0.2, reduceMotion: reduceMotion)
                    VoiceCard()
                        .cardEntrance(hasAppeared: hasAppeared, delay: 0.3, reduceMotion: reduceMotion)
                    PermissionsCard(permissionVM: permissionVM)
                        .cardEntrance(hasAppeared: hasAppeared, delay: 0.4, reduceMotion: reduceMotion)
                    DataCard()
                        .cardEntrance(hasAppeared: hasAppeared, delay: 0.5, reduceMotion: reduceMotion)
                    ConnectCard()
                        .cardEntrance(hasAppeared: hasAppeared, delay: 0.6, reduceMotion: reduceMotion)
                    aboutLink
                        .cardEntrance(hasAppeared: hasAppeared, delay: 0.7, reduceMotion: reduceMotion)
                }
                .padding(.horizontal, Constants.UI.Padding.normal)
                .padding(.bottom, Constants.UI.Padding.breathingRoom)
                .background(alignment: .top) { if let inkPaper, let world { InkSettingsTop(views: world.views, depth: depth, paper: inkPaper, covered: page.covered) } }
                // Force the card stack to rebuild on appearance flip — each
                // card uses Color.parchmentSecondary etc that don't observe
                // the theme themselves. .id() inside the ScrollView keeps
                // scroll position; .id() outside ScrollView would reset it.
                .id(appearanceManager.themeID)
            }
            .coordinateSpace(name: "scroll")
            .scrollPosition($place)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: {
                depth.down = $1
                isUnderSky = $1 <= page.width * InkSettingsTop.height - page.covered * 2
                isPastLand = $1 > landHeight
            }
            // The land comes and goes above, and the switch stays under the finger.
            .onChange(of: inkPaper == nil) { place.scrollTo(y: max(0, depth.down + ($1 ? -landHeight : landHeight))) }
            .onGeometryChange(for: [CGFloat].self) { [$0.size.width, $0.safeAreaInsets.top] } action: { page = ($0[0], $0[1]) }
            .task(id: InkLook(paper: inkPaper, land: world?.journal.land?.height, edition: world?.journal.roll?.edition, isRead: world?.journal.state != .opening)) {
                if let world, let inkPaper { await world.views.paint(inkPaper, of: world.journal) }
            }
            .overlay(alignment: .top) { InkPaperBehindTheClock(paper: inkPaper, isNeeded: !isUnderSky) }
            .canvasBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    // The sky needs no name over it. The name is only not seen there: a bar without anything in it is lower,
                    // and the page would move when Ink is turned off.
                    Text("Settings")
                        .font(Constants.Typography.heading)
                        .foregroundColor(.ink)
                        .opacity(isNamed ? 1 : 0)
                        .animation(.easeInOut(duration: 0.2), value: isNamed)
                        .accessibilityHidden(!isNamed)
                }
            }
            .onAppear {
                permissionVM.refresh()
                loadStats()
                if !hasAppeared {
                    if reduceMotion {
                        hasAppeared = true
                    } else {
                        withAnimation(.easeOut(duration: Constants.UI.Motion.appear)) {
                            hasAppeared = true
                        }
                    }
                }
                if !reduceMotion {
                    aboutBreathing = true
                }
            }
            .onDisappear {
                aboutBreathing = false
            }
        }
    }

    // MARK: - Pull-to-Reveal Tagline

    private var pullToRevealTagline: some View {
        GeometryReader { geo in
            let offset = geo.frame(in: .named("scroll")).minY
            if offset > 40 {
                Text("Every walk is a small pilgrimage.")
                    .font(Constants.Typography.caption)
                    .italic()
                    .foregroundColor(inkPaper.map { Color(uiColor: InkColors.ink(world?.views.today?.isDarkAbove == true ? .dark : $0)) } ?? .fog)
                    .opacity(min(Double(offset - 40) / 60, 1.0))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 0)
    }

    // MARK: - About

    private var aboutLink: some View {
        NavigationLink {
            AboutView()
        } label: {
            HStack {
                PilgrimLogoView(size: 24, animated: !reduceMotion, breathing: $aboutBreathing)
                Text("About Pilgrim")
                    .font(Constants.Typography.body)
                    .foregroundColor(.ink)
                Spacer()
                Text(appVersion)
                    .font(Constants.Typography.caption)
                    .foregroundColor(.fog)
                Image(systemName: "chevron.right")
                    .font(Constants.Typography.caption)
                    .foregroundColor(.fog)
            }
        }
        .settingsCard()
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    // MARK: - Stats

    private func loadStats() {
        do {
            let walks = try DataManager.dataStack.fetchAll(
                From<Walk>().orderBy(.ascending(\._startDate))
            )
            walkCount = walks.count
            totalDistance = walks.reduce(0.0) { $0 + $1.distance }
            totalMeditationSeconds = walks.reduce(0.0) { $0 + $1.meditateDuration }
            firstWalkDate = walks.first?.startDate
        } catch {
            walkCount = 0
            totalDistance = 0
            totalMeditationSeconds = 0
            firstWalkDate = nil
        }
    }
}

/// What the painting at the top depends on.
private struct InkLook: Equatable {
    let paper: InkPaper?
    let land: Double?
    let edition: Int?
    let isRead: Bool
}

// MARK: - Card Entrance Animation

private struct CardEntranceModifier: ViewModifier {
    let hasAppeared: Bool
    let delay: Double
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || hasAppeared ? 1 : 0)
            .offset(y: reduceMotion || hasAppeared ? 0 : 20)
            .animation(
                reduceMotion ? nil : .easeOut(duration: Constants.UI.Motion.appear).delay(delay),
                value: hasAppeared
            )
    }
}

private extension View {
    func cardEntrance(hasAppeared: Bool, delay: Double, reduceMotion: Bool) -> some View {
        modifier(CardEntranceModifier(hasAppeared: hasAppeared, delay: delay, reduceMotion: reduceMotion))
    }
}
