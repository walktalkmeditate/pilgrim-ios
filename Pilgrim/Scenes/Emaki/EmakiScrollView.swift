import SwiftUI

/// However fast the flick. Only the next moon is ready, and going further flew past it to an empty page.
/// The system's own `alwaysByOne` counts from where the finger lets go, often a page too late.
private struct OneMoonAtATime: ScrollTargetBehavior {
    let count: Int
    let spacing: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        ViewAlignedScrollTargetBehavior().updateTarget(&target, context: context)
        let step = (context.contentSize.width + spacing) / CGFloat(max(count, 1))
        let turned = ((target.rect.minX - context.originalTarget.rect.minX) / step).rounded()
        target.rect.origin.x -= (turned - min(max(turned, -1), 1)) * step
    }
}

/// Every moon side by side, newest first, scrolling back in time.
struct EmakiScrollView: View {
    /// Nil opens at the present.
    var moon: Int?
    let onOpenWalk: (UUID) -> Void

    @State private var unrolling = EmakiUnrolling()
    @State private var place: Int?
    @State private var opened: Int?
    @State private var hasScrolledBack = UserPreferences.emakiHasScrolledBack.value
    /// Whether it was still to be learned when the scroll opened. Its room stays until then, so nothing jumps.
    @State private var isNewHere = !UserPreferences.emakiHasScrolledBack.value
    @Namespace private var pages

    var body: some View {
        VStack(spacing: Constants.UI.Padding.normal) {
            switch unrolling.state {
            case .opening: line("Unrolling…")
            case .empty: line("Your first walk begins the painting")
            case .failed: line("The scroll would not open")
            case .open:
                moons
                invitation
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            guard unrolling.state != .open else { return }
            await unrolling.open()
            place = unrolling.present(moon)
        }
        .task(id: [place, unrolling.renewals]) {
            guard let place else { return }
            await unrolling.show(place)
            if !Task.isCancelled, unrolling.present(place) != place { self.place = unrolling.present(place) }
        }
        .onChange(of: place) { before, now in
            guard let before, let now, now < before, !hasScrolledBack else { return }
            hasScrolledBack = true
            UserPreferences.emakiHasScrolledBack.value = true
        }
        .navigationDestination(item: $opened) { moon in
            EmakiPaintingView(unrolling: unrolling, moon: moon, onOpenWalk: onOpenWalk)
                .navigationTransition(.zoom(sourceID: moon, in: pages))
        }
    }

    private var moons: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: Constants.UI.Padding.normal) {
                ForEach(unrolling.leaves, id: \.moon) { leaf in
                    Button { opened = leaf.moon } label: { moonView(leaf) }
                        .buttonStyle(.plain)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 40, for: .scrollContent)
        .scrollTargetBehavior(OneMoonAtATime(count: unrolling.leaves.count, spacing: Constants.UI.Padding.normal))
        .scrollPosition(id: $place)
    }

    private func moonView(_ leaf: EmakiBook.Leaf) -> some View {
        VStack(spacing: Constants.UI.Padding.small) {
            EmakiPageView(painting: unrolling.paintings[leaf.moon])
                .matchedTransitionSource(id: leaf.moon, in: pages)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                .animation(.easeIn(duration: 0.6), value: unrolling.paintings[leaf.moon] != nil)
            // The page gives way before its words do.
            Group {
                Text(EmakiWords.name(of: leaf.moon))
                    .font(Constants.Typography.displayMedium)
                    .foregroundStyle(Color.ink)
                    // Large to begin with. Any larger and nothing is left of the painting on a small phone.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                Text("\(EmakiWords.month(of: leaf.moon)) · \(EmakiWords.count(leaf.range.count))")
                    .font(Constants.Typography.caption)
                    .foregroundStyle(Color.fog)
            }
            .multilineTextAlignment(.center)
            .layoutPriority(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(unrolling.description(of: leaf))
        .accessibilityValue(EmakiWords.month(of: leaf.moon))
        .accessibilityIdentifier("emaki_moon")
    }

    /// Until the walker has done it once.
    @ViewBuilder private var invitation: some View {
        if isNewHere, unrolling.leaves.count > 1 {
            line("Your older moons are painted too. Scroll back")
                .opacity(hasScrolledBack ? 0 : 1)
                .animation(.easeOut(duration: 0.8), value: hasScrolledBack)
                .accessibilityHidden(hasScrolledBack)
        }
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(Constants.Typography.body)
            .foregroundStyle(Color.fog)
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}
