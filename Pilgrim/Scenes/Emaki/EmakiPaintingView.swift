import SwiftUI

/// One moon as large as the screen allows. Touching something in it finds the walk that painted it.
struct EmakiPaintingView: View {
    let unrolling: EmakiUnrolling
    let moon: Int
    let onOpenWalk: (UUID) -> Void

    @State private var found: Found?
    @State private var shared: URL?
    @State private var isSharing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Found {
        let owner: EmakiOwner
        let walk: EmakiWalk
        let part: CGImage?
    }

    private var painting: EmakiPainting? { unrolling.paintings[moon] }
    private var leaf: EmakiBook.Leaf? { unrolling.roll?.leaf(of: moon) }

    var body: some View {
        VStack(spacing: Constants.UI.Padding.normal) {
            page
            // The page gives way before its words do.
            caption.frame(minHeight: 88, alignment: .top).layoutPriority(1)
        }
        .padding(Constants.UI.Padding.normal)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .canvasBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                walkMenu
                Button("Share", systemImage: "square.and.arrow.up", action: share).disabled(painting == nil || isSharing)
            }
        }
        .tint(.stone)
        .sheet(item: $shared) { ShareSheet(items: [$0]) }
        .task(id: unrolling.renewals) { await unrolling.look(at: moon) }
        .onChange(of: unrolling.renewals) { found = nil }
    }

    private var page: some View {
        EmakiPageView(painting: painting, part: found?.part)
            .overlay {
                GeometryReader { page in
                    Color.clear.contentShape(Rectangle()).onTapGesture { touch in
                        find(painting?.owners.owner(near: touch.x / page.size.width, touch.y / page.size.height))
                    }
                }
            }
            .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel(leaf.map(unrolling.description) ?? "")
            .accessibilityValue(EmakiWords.month(of: moon))
            .accessibilityIdentifier("emaki_painting")
    }

    // MARK: - Finding a walk

    private func find(_ owner: EmakiOwner?) {
        let next = owner.flatMap { owner in
            walk(of: owner).map { Found(owner: owner, walk: $0, part: painting.flatMap { EmakiPart.mask(of: owner, in: $0.owners) }) }
        }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) { found = next?.owner == found?.owner ? nil : next }
    }

    private func walk(of owner: EmakiOwner) -> EmakiWalk? {
        guard let roll = unrolling.roll, let leaf else { return nil }
        let people = roll.book.people(of: leaf)
        switch owner {
        case .walk(let index): return people.kept.indices.contains(index) ? people.kept[index] : nil
        case .released(let index): return people.released.indices.contains(index) ? people.released[index] : nil
        }
    }

    @ViewBuilder private var caption: some View {
        VStack(spacing: Constants.UI.Padding.xs) {
            if let walk = found?.walk {
                title(walk.isReleased ? "A walk you released" : EmakiWords.day(walk.start))
                Text(walk.isReleased ? EmakiWords.day(walk.start) : distance(walk))
                    .font(Constants.Typography.caption).foregroundStyle(Color.fog)
                if !walk.isReleased {
                    Button("Open this walk") { onOpenWalk(walk.id) }
                        .font(Constants.Typography.button).foregroundStyle(Color.stone)
                }
            } else {
                title(EmakiWords.name(of: moon))
                Text("\(EmakiWords.month(of: moon)) · \(EmakiWords.count(leaf?.range.count ?? 0))")
                    .font(Constants.Typography.caption).foregroundStyle(Color.fog)
            }
        }
        .multilineTextAlignment(.center)
    }

    /// Large to begin with. Any larger and nothing is left of the painting on a small phone.
    private func title(_ text: String) -> some View {
        Text(text)
            .font(Constants.Typography.displayMedium)
            .foregroundStyle(Color.ink)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func distance(_ walk: EmakiWalk) -> String {
        EmakiWords.distance(walk.km, in: UserPreferences.distanceMeasurementType.safeValue)
    }

    /// The same walks as in the painting, for anyone who cannot see it or cannot tell them apart.
    @ViewBuilder private var walkMenu: some View {
        if let roll = unrolling.roll, let leaf, !leaf.range.isEmpty {
            let people = roll.book.people(of: leaf)
            Menu("Walks", systemImage: "list.bullet") {
                ForEach(Array(people.kept.enumerated()), id: \.element.id) { index, walk in
                    Button("\(EmakiWords.day(walk.start)), \(distance(walk))") { find(.walk(index)) }
                }
                ForEach(Array(people.released.enumerated()), id: \.element.id) { index, walk in
                    Button("\(EmakiWords.day(walk.start)), released") { find(.released(index)) }
                }
            }
        }
    }

    // MARK: - Sharing

    private func share() {
        isSharing = true
        Task {
            shared = await unrolling.picture(of: moon)
            isSharing = false
        }
    }
}
