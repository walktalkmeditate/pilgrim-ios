import SwiftUI

enum MainTab {
    case path, journal, settings
}

struct MainTabView: View {

    @State private var selectedTab: MainTab = .path
    @State private var sealShareURL: URL?
    @StateObject private var coordinator = MainCoordinator()
    @EnvironmentObject private var appearanceManager: AppearanceManager
    @State private var isInk = UserPreferences.inkEnabled.value
    @StateObject private var keeper = InkWorldKeeper()
    /// Goes up when a walk may have been added, changed or deleted.
    @State private var renewals = 0

    var body: some View {
        // Touch themeID so the body re-evaluates on appearance flip and
        // .tint(.stone) below recomputes to the new mode's accent color.
        // selectedTab + coordinator @State survive a body re-eval (only
        // identity change resets @State).
        _ = appearanceManager.themeID
        let world = isInk ? keeper.world : nil
        return TabView(selection: $selectedTab) {
            Tab("Path", systemImage: "figure.walk", value: .path) {
                if let world {
                    InkPathView(
                        world: world, walk: { coordinator.homeViewModel.walk(for: $0) }, onWalkAgain: coordinator.walkAgain,
                        onSummaryDismiss: coordinator.homeViewModel.loadWalks, renewals: renewals)
                } else {
                    WalkStartView(onStartWalk: begin)
                }
            }
            .accessibilityIdentifier("tab_path")

            Tab("Journal", systemImage: "book", value: .journal) {
                MainCoordinatorView(coordinator: coordinator, world: world, renewals: renewals)
            }
            .accessibilityIdentifier("tab_journal")

            Tab("Settings", systemImage: "gearshape", value: .settings) {
                SettingsView(world: world)
                    .modifier(InkPaperHere(isOn: world != nil))
            }
            .accessibilityIdentifier("tab_settings")
        }
        .modifier(InkTabs(
            isInk: $isInk, renewals: $renewals, tab: $selectedTab, keeper: keeper, world: world, walks: coordinator.homeViewModel,
            isWalking: coordinator.activeWalkViewModel != nil, isCovered: isLandCovered, onBegin: begin,
            onSheetGone: coordinator.promotePendingHonorWay))
        .onAppear { coordinator.hasInkSheet = { [weak keeper] in keeper?.made?.hasSheet ?? false } }
        .fullScreenCover(item: $coordinator.activeWalkViewModel, onDismiss: {
            coordinator.handleActiveWalkDismiss()
        }) { vm in
            ActiveWalkView(viewModel: vm, onCancel: { coordinator.cancelWalk() })
                .constellationDecorated(nebulae: false)
                .modifier(LinkToastOverlay(coordinator: coordinator))
        }
        .sheet(item: $coordinator.completedSnapshot, onDismiss: {
            coordinator.handleSummaryDismiss()
        }) { snapshot in
            WalkSummaryView(walk: snapshot, isNew: true)
                // The painting at its top has stars of its own.
                .constellationDecorated(nebulae: false, isOn: !isInk)
        }
        .sheet(isPresented: $coordinator.honorWaysPresented, onDismiss: coordinator.promotePendingHonorWay) {
            HonorWaysSheet(
                ownWalks: coordinator.homeViewModel.walks,
                importState: coordinator.honorImportState,
                onChoose: { coordinator.openOverview(for: $0) },
                onPaste: { text in
                    if let link = HonorLink.parse(text: text) { coordinator.open(link) }
                }
            )
            .modifier(LinkToastOverlay(coordinator: coordinator))
        }
        .sheet(item: $coordinator.honorOverviewWay, onDismiss: coordinator.handleOverviewDismiss) { way in
            NavigationStack {
                HonorOverviewView(
                    way: way,
                    importState: coordinator.honorImportState,
                    onBegin: { coordinator.startHonor(way: way) },
                    onClose: { coordinator.honorOverviewWay = nil },
                    onRetryMedia: { coordinator.retryMedia(for: way) },
                    onWalkWithoutMissing: coordinator.walkWithoutMissingVoices
                )
            }
            .modifier(LinkToastOverlay(coordinator: coordinator))
        }
        .sheet(item: $coordinator.honorRouteLink, onDismiss: coordinator.promotePendingHonorWay) { link in
            NavigationStack {
                PilgrimageRouteView(entry: link.entry, release: link.release,
                                    onChoose: { coordinator.openOverview(for: $0) }, focusStage: link.focus)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { coordinator.honorRouteLink = nil }
                                .font(Constants.Typography.button)
                                .foregroundColor(.stone)
                        }
                    }
            }
            .modifier(LinkToastOverlay(coordinator: coordinator))
        }
        .onReceive(NotificationCenter.default.publisher(for: .pilgrimOpenWay)) { note in
            guard let link = note.userInfo?["link"] as? HonorLinkDestination else { return }
            // Consumed here too so a warm-launch link (this view already
            // mounted) doesn't sit in `pendingLink` for a later onAppear to
            // replay a second time.
            PilgrimApp.pendingLink = nil
            open(link)
        }
        .onAppear {
            // A link tapped on a cold launch posted before this view existed
            // to receive it (see `PilgrimApp.route`) — claim it exactly once.
            if let link = PilgrimApp.pendingLink {
                PilgrimApp.pendingLink = nil
                open(link)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pilgrimOpenHome)) { _ in openFromHome() }
        .onAppear(perform: openFromHome)
        .alert("Save Failed", isPresented: $coordinator.showSaveError) {
            Button("Dismiss") {
                coordinator.activeWalkViewModel = nil
            }
        } message: {
            Text("Your walk could not be saved. Please try again.")
        }
        .alert("Location Required", isPresented: $coordinator.showLocationDenied) {
            Button("Settings", action: coordinator.openSettings)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Pilgrim needs location access to track your route. Please enable it in Settings.")
        }
        .overlay {
            if coordinator.showSealReveal, let walk = coordinator.sealRevealWalk {
                SealRevealView(
                    walk: walk,
                    onDismiss: {
                        coordinator.handleSealRevealDismiss()
                    },
                    onShareSeal: { image in
                        let url = WalkSharingButtons.writeToTemp(image: image, name: "pilgrim-seal-\(walk.uuid?.uuidString.prefix(8) ?? "share")")
                        // AF60: dismiss the seal and hold the snapshot; the
                        // summary is presented only after the share sheet
                        // closes, so the two sheets never race.
                        coordinator.handleSealShare()
                        sealShareURL = url
                    }
                )
                .transition(.opacity)
                .zIndex(100)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: coordinator.showSealReveal)
        .sheet(item: $sealShareURL, onDismiss: {
            coordinator.handleSealShareDismiss()
        }) { url in
            ShareSheet(items: [url])
        }
        .overlay(alignment: .top) {
            VStack(spacing: Constants.UI.Padding.xs) {
                if let date = coordinator.recoveredWalkDate {
                    RecoveryBanner(date: date)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                if let toast = coordinator.pendingLinkToast {
                    HonorLinkToast(text: toast)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
        }
        .animation(.easeInOut, value: coordinator.recoveredWalkDate != nil)
        .animation(.easeInOut, value: coordinator.pendingLinkToast)
        // Last, so every cover and sheet this chain attaches inherits it. Set
        // on the TabView alone, the Honor and summary sheets sat outside it
        // and their back buttons fell to the asset-catalog accent, which has
        // no constellation variant.
        .tint(.stone)
    }

    private var isLandCovered: Bool {
        coordinator.completedSnapshot != nil || coordinator.honorWaysPresented || coordinator.honorOverviewWay != nil
            || coordinator.honorRouteLink != nil || coordinator.showSealReveal
    }

    private func begin(_ mode: WalkMode) {
        if mode == .honor {
            coordinator.chooseWay()
        } else {
            coordinator.startWalk(mode: mode)
        }
    }

    /// A touch on the widget. During a walk the walk is what one sees, and nothing opens over it.
    private func openFromHome() {
        let walk = InkHomeShelf.standard.wished, begins = WalkIntent.take()
        guard PilgrimApp.isHomePending || walk != nil || begins else { return }
        PilgrimApp.isHomePending = false
        InkHomeShelf.standard.wished = nil
        guard coordinator.activeWalkViewModel == nil else { return }
        selectedTab = .path
        if walk != nil { WalkActivityManager.shared.welcomeBack() }
        if begins {
            Task { await beginWhenNothingIsOpen() }
        } else if isInk {
            keeper.world.remember(walk)
        }
    }

    /// A walk cannot come up over a sheet, and would then go on behind it unseen. What closes by itself is given a moment, and over anything
    /// else no walk begins.
    private func beginWhenNothingIsOpen() async {
        for _ in 0..<8 {
            let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
            if let window, window.rootViewController?.presentedViewController == nil, !isLandCovered { return coordinator.startWalk() }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    /// Mid-walk the coordinator refuses and says so with a toast, so the tab
    /// must not switch out from under the walker for a link that is about to
    /// go nowhere. A link this build can't read goes nowhere either.
    private func open(_ link: HonorLinkDestination) {
        if coordinator.activeWalkViewModel == nil, link != .unrecognised { selectedTab = .path }
        coordinator.open(link)
    }
}

/// Keeps the painted land and the tabs together while Ink is on.
private struct InkTabs: ViewModifier {
    @Binding var isInk: Bool
    @Binding var renewals: Int
    @Binding var tab: MainTab
    let keeper: InkWorldKeeper
    let world: InkWorld?
    let walks: HomeViewModel
    let isWalking, isCovered: Bool
    let onBegin: (WalkMode) -> Void
    let onSheetGone: () -> Void
    @EnvironmentObject private var appearance: AppearanceManager
    @State private var home = InkHomeKeeper()

    /// By day, and with the phone in the dark.
    private var papers: (InkPaper, InkPaper) {
        if appearance.isConstellation { return (.constellation, .constellation) }
        return switch appearance.resolvedScheme {
        case .light: (.light, .light)
        case .dark: (.dark, .dark)
        default: (.light, .dark)
        }
    }

    private func refreshHome() {
        guard let journal = world?.journal, let roll = journal.roll, let land = journal.land else { return }
        home.refresh(roll, on: land, papers: papers)
    }

    /// The moon, the season or the walks may be others by now, or a painting was cut short.
    private func renewHome() {
        guard let journal = world?.journal, !isWalking else { return }
        Task {
            await journal.open()
            refreshHome()
        }
    }

    private func restHome() {
        guard !isInk else { return }
        home.turnOff(isSouthern: Hemisphere.current == .southern, near: MapCameraSeed.lastWalkEndCoordinate())
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: isInk, initial: true) {
                restHome()
                guard let world else { return keeper.close() }
                world.onBegin = onBegin
                world.onSheetGone = onSheetGone
                // Ink can be turned on in the Journal, by its invitation.
                if tab == .journal { world.controller.go(to: .journal, isSeen: false) }
                world.controller.onArrive = {
                    // A throw may end after somebody went to Settings.
                    if tab != .settings { tab = $0 == .path ? .path : .journal }
                }
            }
            .onReceive(UserPreferences.inkEnabled.publisher.receive(on: DispatchQueue.main)) { isInk = $0 }
            .onReceive(walks.$walks) { _ in renewals += 1 }
            // The first walk says where in the world they are.
            .onChange(of: renewals) { restHome() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in InkSwitch.finish() }
            .modifier(InkCalmReader(world: world))
            .onChange(of: tab) { before, now in world?.go(from: before, to: now) }
            .onChange(of: isWalking) { world?.walk($1) }
            .onChange(of: isWalking, initial: true) {
                home.walk(isWalking)
                renewHome()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in renewHome() }
            .onReceive(NotificationCenter.default.publisher(for: EmakiShelf.forgot).receive(on: DispatchQueue.main)) { _ in renewHome() }
            .onChange(of: appearance.themeID) { refreshHome() }
            .onReceive(NotificationCenter.default.publisher(for: .inkHomeAsked)) { _ in
                home.ask()
                refreshHome()
            }
            .onChange(of: isCovered) { world?.controller.calm.cover(.tabSheet, $1) }
            // The paintings have their own stars, and the app's would dim the words.
            .onChange(of: isInk, initial: true) { appearance.isOverPainting = $1 }
            .task(id: isInk ? renewals : -1) {
                guard let world else { return }
                await world.journal.open()
                world.path.refresh()
                refreshHome()
            }
    }
}

/// A cover or sheet sits above the tab view's own overlay, so a stage link's
/// answer ("finish this walk first", "this route isn't in Pilgrim yet") has to
/// be repeated inside each one or it is never seen.
private struct LinkToastOverlay: ViewModifier {
    @ObservedObject var coordinator: MainCoordinator

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let toast = coordinator.pendingLinkToast {
                    HonorLinkToast(text: toast)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.easeInOut, value: coordinator.pendingLinkToast)
    }
}
