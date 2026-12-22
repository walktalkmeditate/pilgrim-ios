import CoreStore
import SwiftUI

/// The moon a walk belongs to, near the end of its summary.
struct EmakiCard: View {
    let walk: UUID
    /// Just walked: it inks itself in, once.
    let isNew: Bool
    /// What the walker may change on the same screen, such as the mark. The painting follows.
    let changes: [String]

    @State private var unrolling = EmakiUnrolling()
    @State private var painting: EmakiPainting?
    @State private var part: CGImage?
    @State private var bloom = 0.0
    @State private var rest = 0.0
    @State private var isInView = false
    @State private var isHidden = false
    @State private var showsScroll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var place: (leaf: EmakiBook.Leaf, owner: EmakiOwner)? { unrolling.roll?.place(of: walk) }

    var body: some View {
        if !isHidden {
            // VoiceOver opens it without touching, so it has to be ready.
            Button { if painting != nil { showsScroll = true } } label: { card }
                .buttonStyle(.plain)
                .allowsHitTesting(painting != nil)
                .onScrollVisibilityChange(threshold: 0.5) { isInView = $0 }
                .task(id: changes + ["\(unrolling.renewals)"]) { await paint() }
                .onChange(of: unrolling.renewals) { (painting, part) = (nil, nil) }
                .onChange(of: isInView && painting != nil) { _, isReady in if isReady { ink() } }
                .sheet(isPresented: $showsScroll) {
                    if let moon = place?.leaf.moon { EmakiSheet(moon: moon, from: walk) }
                }
        }
    }

    private var card: some View {
        VStack(spacing: Constants.UI.Padding.small) {
            EmakiPageView(painting: painting, part: part, rest: rest, bloom: bloom, isStill: reduceMotion)
                .padding(.horizontal, Constants.UI.Padding.big)
            Text(place.map { EmakiWords.name(of: $0.leaf.moon) } ?? " ")
                .font(Constants.Typography.displayMedium).foregroundStyle(Color.ink)
            Text(caption)
                .font(Constants.Typography.caption).foregroundStyle(Color.fog)
        }
        .padding(.vertical, Constants.UI.Padding.normal)
        .frame(maxWidth: .infinity)
        .background(Color.parchmentSecondary)
        .cornerRadius(Constants.UI.CornerRadius.normal)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((place?.leaf).map(unrolling.description) ?? "This moon’s painting")
        .accessibilityValue(caption)
        .accessibilityHint("Opens the scroll")
        .accessibilityIdentifier("emaki_card")
    }

    private var caption: String {
        painting == nil ? "The ink is still wet" : isNew ? "Today’s walk is in it now" : "This walk’s part of the moon"
    }

    private func paint() async {
        await unrolling.open()
        if Task.isCancelled { return }
        guard let place else { return isHidden = true }
        await unrolling.paint(place.leaf.moon)
        if Task.isCancelled { return }
        guard let new = unrolling.paintings[place.leaf.moon] else {
            // When it is stale this begins again.
            if !unrolling.isStale { isHidden = true }
            return
        }
        // Together, or the whole painting would show for a moment before the walk does.
        (painting, part) = (new, EmakiPart.mask(of: place.owner, in: new.owners))
    }

    /// The walk first, alone on the paper, and then the moon around it.
    private func ink() {
        guard bloom == 0 else { return }
        withAnimation(.easeOut(duration: reduceMotion ? 0.8 : 2.6)) { bloom = 1 }
        withAnimation(.easeInOut(duration: reduceMotion ? 0.8 : 2.2).delay(reduceMotion || !isNew ? 0 : 1.6)) { rest = isNew ? 1 : 0.3 }
    }
}

/// The scroll, opened from a walk.
struct EmakiSheet: View {
    let moon: Int
    /// Opening this one again only closes the scroll.
    let from: UUID

    @State private var opened: Walk?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            EmakiScrollView(moon: moon) { id in
                if id == from { return dismiss() }
                opened = try? DataManager.dataStack.fetchOne(From<Walk>().where(\._uuid == id))
            }
            .padding(.vertical, Constants.UI.Padding.normal)
            .canvasBackground()
            .navigationTitle("Emaki")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(Constants.Typography.button).foregroundStyle(Color.stone)
                }
            }
        }
        // Without its own card, or summaries and scrolls could open each other without end.
        .sheet(item: $opened) { WalkSummaryView(walk: $0, showsEmaki: false) }
    }
}
