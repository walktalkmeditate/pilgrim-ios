import SwiftUI

/// The one painted land behind Path and Journal.
@MainActor
final class InkWorld {
    let journal: InkJournal
    let path: InkPath
    /// For Settings.
    let views: InkViews
    let controller: InkLandController
    var onBegin: (WalkMode) -> Void = { _ in }
    /// The lantern of another year was touched.
    /// With a walk or without one, when Path itself is wanted.
    var onRemember: ((UUID?) -> Void)? {
        didSet {
            guard let waiting, let onRemember else { return }
            self.waiting = nil
            onRemember(waiting)
        }
    }
    private var waiting: UUID?

    /// Opens a walk on Path, or as soon as Path is there: a touch on the widget may have started the app.
    func remember(_ walk: UUID?) { if let onRemember { onRemember(walk) } else { waiting = walk } }

    /// The years, or a summary opened from Path. Nothing else can open until it is gone.
    private(set) var hasSheet = false
    var onSheetGone: () -> Void = {}

    func open(sheet isOpen: Bool) {
        hasSheet = isOpen
        if !isOpen { onSheetGone() }
    }

    init(studio: EmakiStudio = .shared) {
        journal = InkJournal(studio: studio)
        path = InkPath(journal: journal, studio: studio)
        views = InkViews(studio: studio)
        let relay = Relay()
        let choices = UIHostingController(rootView: InkPathChoices(path: path, onTop: { relay.world?.controller.choicesTop = $0 }, onBegin: { relay.world?.onBegin($0) },
            onRemember: { relay.world?.remember($0) }))
        // It fills the screen and knows by itself what lies over it.
        choices.safeAreaRegions = []
        controller = InkLandController(journal: journal, path: path, choices: choices)
        relay.world = self
    }

    /// The choices are made before the world that they speak to.
    private final class Relay { weak var world: InkWorld? }

    /// `before` is the tab that was on the screen until now.
    func go(from before: MainTab, to tab: MainTab) {
        // Walks may have come in or gone there.
        if before == .settings, tab != .settings { Task { await journal.open() } }
        switch tab {
        case .path, .journal: controller.go(to: tab == .path ? .path : .journal, isSeen: before != .settings)
        // Nobody looks at the land, and nothing needs to be painted.
        case .settings: rest()
        }
    }

    func rest() {
        journal.rest()
        path.rest()
    }

    /// Nothing is painted during a walk, and afterward there is one more.
    func walk(_ isOn: Bool) {
        controller.calm.isWalking = isOn
        controller.asker.day()
        if isOn {
            journal.rest()
            path.shrink()
            views.forget()
        } else {
            Task {
                await journal.open()
                path.refresh()
            }
        }
    }

    /// The views that speak to it hold it, and it holds what they said.
    fileprivate func close() {
        rest()
        onBegin = { _ in }
        onRemember = nil
        onSheetGone = {}
        controller.onArrive = { _ in }
        controller.onOpenWalk = { _ in }
        controller.onOpenYears = { _ in }
        controller.onOpenSeals = {}
        controller.asker.day()
        controller.stroller.stop()
        controller.ambience.stop()
        controller.stroller.recordings = { _ in [] }
    }
}

/// Has a world only while Ink is on. Otherwise nothing of it is kept, read or painted.
@MainActor
final class InkWorldKeeper: ObservableObject {
    private(set) var made: InkWorld?

    var world: InkWorld {
        if let made { return made }
        let world = InkWorld()
        made = world
        return world
    }

    func close() {
        made?.close()
        made = nil
    }
}

/// A place for the land in one of the tabs. The system keeps a page for each tab, so the land moves into whichever is about to
/// show.
struct InkWorldView: UIViewControllerRepresentable {
    let world: InkWorld

    func makeUIViewController(context: Context) -> Host { Host(world.controller) }
    func updateUIViewController(_ host: Host, context: Context) {}

    final class Host: UIViewController {
        private let land: InkLandController

        init(_ land: InkLandController) {
            self.land = land
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { nil }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            guard land.parent !== self else { return }
            UIView.performWithoutAnimation {
                land.willMove(toParent: nil)
                land.view.removeFromSuperview()
                land.removeFromParent()
                addChild(land)
                land.view.frame = view.bounds
                land.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                view.addSubview(land.view)
                land.didMove(toParent: self)
                view.layoutIfNeeded()
            }
        }
    }
}

/// Tells the land about the theme and the size of its words, whichever tab it is in.
struct InkWorldReader: ViewModifier {
    let world: InkWorld
    @EnvironmentObject private var appearance: AppearanceManager
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize

    private var paper: InkPaper { InkPaper(appearance, scheme) }

    func body(content: Content) -> some View {
        content
            .modifier(PaperBehindTheBar(paper: paper))
            .onChange(of: paper, initial: true) {
                world.journal.use(paper, stretch: stretch)
                world.path.use(paper)
            }
            .onChange(of: textSize) { world.journal.use(paper, stretch: stretch) }
    }

    private var stretch: Double {
        switch textSize {
        case .accessibility1: 1.15
        case .accessibility2: 1.3
        case .accessibility3: 1.5
        case .accessibility4: 1.65
        case .accessibility5: 1.8
        default: 1
        }
    }
}

/// Before iOS 26 the bar is clear until it notices something passing under it, which it does not here. Later it is glass.
private struct PaperBehindTheBar: ViewModifier {
    let paper: InkPaper

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
        } else {
            content
                .toolbarBackground(Color(uiColor: InkColors.paper(paper)), for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
        }
    }
}

/// Tells the land when nothing should move on it.
struct InkCalmReader: ViewModifier {
    let world: InkWorld?
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var isStill

    func body(content: Content) -> some View {
        content
            .onChange(of: phase == .active, initial: true) { world?.controller.calm.isInFront = phase == .active }
            .onChange(of: isStill, initial: true) { world?.controller.calm.isStill = isStill }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in save() }
            .onChange(of: world == nil, initial: true) {
                world?.controller.calm.isInFront = phase == .active
                world?.controller.calm.isStill = isStill
                save()
            }
    }

    private func save() { world?.controller.calm.isSaving = ProcessInfo.processInfo.isLowPowerModeEnabled }
}
