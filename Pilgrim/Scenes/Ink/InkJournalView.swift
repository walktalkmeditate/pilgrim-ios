import SwiftUI

/// The Journal with Ink on.
struct InkJournalView: View {
    /// The walk itself, with its recordings.
    let walk: (UUID) -> Walk?
    /// Opens the whole summary of a walk.
    let onOpenWalk: (UUID) -> Void
    let onOpenSeals: () -> Void
    let latestWalk: Walk?
    /// Goes up when a walk may have been added, changed or deleted.
    let renewals: Int

    @State private var journal = InkJournal()
    @State private var opened: UUID?
    @Environment(\.accessibilityReduceMotion) private var isStill
    @EnvironmentObject private var appearance: AppearanceManager
    @Environment(\.colorScheme) private var scheme

    @Environment(\.dynamicTypeSize) private var textSize

    private var paper: InkPaper { appearance.isConstellation ? .constellation : (scheme == .dark ? .dark : .light) }

    var body: some View {
        ZStack {
            Color(uiColor: InkColors.paper(paper)).ignoresSafeArea()
            switch journal.state {
            case .opening: EmptyView()
            case .open: 
                InkLandView(journal: journal, latestWalk: latestWalk, onOpenWalk: open, onOpenSeals: onOpenSeals)
                    .ignoresSafeArea()
                    .accessibilityHidden(page != nil)
            case .empty: words("Your first walk will be painted here.")
            case .failed:
                words("The Journal could not be opened. Your walks are safe.")
                // Without the land there is no branch, and the seals must stay within reach.
                GoshuinFAB(latestWalk: latestWalk, action: onOpenSeals)
                    .padding(.trailing, Constants.UI.Padding.normal)
                    .padding(.bottom, Constants.UI.Padding.big)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .overlay {
            // Gone from the land means closed, too: it may have been released or deleted from its summary.
            if let page {
                InkWalkView(scene: page.scene, walk: page.walk, journal: journal, renewals: renewals, onClose: close) { onOpenWalk(page.id) }
                    .id(page.id)
                    .transition(isStill ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .toolbar(page == nil ? .automatic : .hidden, for: .navigationBar)
        .modifier(PaperBehindTheBar(paper: paper))
        .onChange(of: paper, initial: true) { journal.use(paper, stretch: stretch) }
        .onChange(of: textSize) { journal.use(paper, stretch: stretch) }
        .task(id: renewals) { await journal.open() }
        .onDisappear { journal.rest() }
    }

    /// The opened walk, as long as it is on the land.
    private var page: (id: UUID, scene: InkScene, walk: Walk)? {
        guard let opened, let scene = journal.scene(of: opened), let walk = walk(opened) else { return nil }
        return (opened, scene, walk)
    }

    private func open(_ walk: UUID) { withAnimation(.easeOut(duration: 0.45)) { opened = walk } }

    private func close() { withAnimation(.easeOut(duration: 0.35)) { opened = nil } }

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

    private func words(_ text: String) -> some View {
        Text(text)
            .font(Constants.Typography.body)
            .foregroundStyle(Color(uiColor: InkColors.ink(paper)))
            .multilineTextAlignment(.center)
            .padding(Constants.UI.Padding.big)
    }
}

private struct InkLandView: UIViewControllerRepresentable {
    let journal: InkJournal
    let latestWalk: Walk?
    let onOpenWalk: (UUID) -> Void
    let onOpenSeals: () -> Void

    func makeUIViewController(context: Context) -> InkLandController { InkLandController(journal: journal) }

    func updateUIViewController(_ controller: InkLandController, context: Context) {
        controller.onOpenWalk = onOpenWalk
        controller.onOpenSeals = onOpenSeals
        controller.hang(latestWalk)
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
