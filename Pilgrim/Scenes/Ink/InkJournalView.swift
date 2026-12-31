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
    let world: InkWorld

    @State private var opened: UUID?
    @State private var year: Year?

    private struct Year: Identifiable { let id: Int }

    @Environment(\.accessibilityReduceMotion) private var isStill

    private var journal: InkJournal { world.journal }
    private var paper: InkPaper { journal.paper }

    var body: some View {
        ZStack {
            Color(uiColor: InkColors.paper(paper)).ignoresSafeArea()
            switch journal.state {
            case .opening: EmptyView()
            case .open:
                InkWorldView(world: world)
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
        .modifier(InkWorldReader(world: world))
        .onChange(of: page != nil) { world.controller.calm.cover(.openedWalk, $1) }
        .onChange(of: year != nil) {
            world.controller.calm.cover(.years, $1)
            if $1 { world.open(sheet: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pilgrimOpenWay)) { _ in year = nil }
        .onReceive(NotificationCenter.default.publisher(for: .pilgrimOpenHome)) { _ in year = nil }
        .fullScreenCover(item: $year, onDismiss: { world.open(sheet: false) }) { InkYearsView(journal: journal, year: $0.id) { year = nil } }
        .onAppear {
            world.controller.onOpenYears = { year = Year(id: InkYear.calendar.component(.year, from: $0)) }
            world.controller.onOpenWalk = open
            world.controller.onOpenSeals = onOpenSeals
            world.controller.stroller.recordings = { walk($0).map(InkWalkView.recordings) ?? [] }
        }
        .onChange(of: latestWalk?.uuid, initial: true) { world.controller.hang(latestWalk) }
    }

    /// The opened walk, as long as it is on the land.
    private var page: (id: UUID, scene: InkScene, walk: Walk)? {
        guard let opened, let scene = journal.scene(of: opened), let walk = walk(opened) else { return nil }
        return (opened, scene, walk)
    }

    private func open(_ walk: UUID) { withAnimation(.easeOut(duration: 0.45)) { opened = walk } }

    private func close() { withAnimation(.easeOut(duration: 0.35)) { opened = nil } }

    private func words(_ text: String) -> some View {
        Text(text)
            .font(Constants.Typography.body)
            .foregroundStyle(Color(uiColor: InkColors.ink(paper)))
            .multilineTextAlignment(.center)
            .padding(Constants.UI.Padding.big)
    }
}
