import CoreStore
import SwiftUI

/// Path with Ink on: the top of the land, with tonight's sky over it.
struct InkPathView: View {
    let world: InkWorld
    /// The walk itself, with its recordings.
    let walk: (UUID) -> Walk?
    let onWalkAgain: (WalkInterface) -> Void
    let onSummaryDismiss: () -> Void
    /// Goes up when a walk may have been added, changed or deleted.
    let renewals: Int

    @State private var opened: UUID?
    @State private var summary: Walk?
    @ObservedObject private var others = CollectiveCounterService.shared
    @Environment(\.accessibilityReduceMotion) private var isStill

    /// The opened walk, as long as it is on the land.
    private var page: (scene: InkScene, walk: Walk)? {
        guard let opened, let scene = world.journal.scene(of: opened), let walk = walk(opened) else { return nil }
        return (scene, walk)
    }

    private func lastOwn() -> Date? {
        (try? DataManager.dataStack.fetchOne(From<Pilgrim.Walk>().orderBy(.descending(\._startDate))))?.endDate
    }

    var body: some View {
        InkWorldView(world: world)
            .ignoresSafeArea()
            .accessibilityHidden(page != nil)
            .overlay {
                if let page {
                    InkWalkView(scene: page.scene, walk: page.walk, journal: world.journal, renewals: renewals, way: "Path") {
                        withAnimation(.easeOut(duration: 0.35)) { opened = nil }
                    } onOpenSummary: { summary = page.walk }
                    .transition(isStill ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .sheet(item: $summary, onDismiss: {
                onSummaryDismiss()
                world.open(sheet: false)
            }) { WalkSummaryView(walk: $0, onWalkAgain: onWalkAgain) }
            .onChange(of: summary != nil) { if $1 { world.open(sheet: true) } }
            // A link leads to a screen of its own.
            .onReceive(NotificationCenter.default.publisher(for: .pilgrimOpenWay)) { _ in (summary, opened) = (nil, nil) }
            .onChange(of: page != nil || summary != nil) { world.controller.calm.cover(.pathWalk, $1) }
            .onAppear {
                world.onRemember = { walk in
                    summary = nil
                    withAnimation(.easeOut(duration: 0.45)) { opened = walk }
                }
            }
            .onReceive(others.$stats) { world.path.look(for: $0?.lastWalkDate, own: lastOwn()) }
            .modifier(InkWorldReader(world: world))
            .task {
                // The sun moves on while somebody looks.
                while !Task.isCancelled {
                    world.path.refresh()
                    try? await Task.sleep(for: .seconds(300))
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in world.path.refresh() }
    }
}

/// What can be read and chosen on Path, over the painting.
struct InkPathChoices: View {
    let path: InkPath
    /// How far down the screen the choices begin.
    let onTop: (CGFloat) -> Void
    let onBegin: (WalkMode) -> Void
    let onRemember: (UUID) -> Void

    @Environment(\.accessibilityReduceMotion) private var isStill

    private func ink(_ isDark: Bool) -> Color { Color(uiColor: InkColors.ink(isDark ? .dark : .light)) }
    private var paper: InkPaper { path.today?.paper ?? .light }
    /// Until there is a sky the words stand on paper.
    private var above: Color { ink(path.shown?.isDarkAbove ?? (paper != .light)) }
    private var isDarkBelow: Bool { path.shown?.isDarkBelow ?? (paper != .light) }
    private var quiet: Color { Color(uiColor: InkColors.quiet(isDarkBelow ? .dark : .light)) }

    var body: some View {
        GeometryReader { screen in
            // The land moves this page up and down, and the clock and the bar do not move with it.
            let clear = path.clear
            ZStack(alignment: .topLeading) {
                Text(path.quote)
                    .font(.custom("CormorantGaramond-Regular", size: 27, relativeTo: .title))
                    .foregroundStyle(above)
                    .lineLimit(6)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.opacity)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .frame(width: screen.size.width * 0.52, height: screen.size.height * 0.24, alignment: .topLeading)
                    .padding(.top, clear.top + max(10, screen.size.height * 0.07))
                    .padding(.leading, 28)
                if let today = path.shown { lights(of: today, scale: screen.size.width / EmakiCanvas.w) }
                choices
                    .padding(.horizontal, Constants.UI.Padding.big)
                    .padding(.bottom, clear.bottom + Constants.UI.Padding.normal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .coordinateSpace(.named("path"))
        .animation(isStill ? nil : .easeInOut(duration: 0.4), value: path.quote)
        .animation(isStill ? nil : .easeInOut(duration: 0.4), value: isDarkBelow)
        .animation(isStill ? nil : .easeInOut(duration: 0.4), value: above)
    }

    /// The lights themselves are on the land. Here is what can be read and touched.
    @ViewBuilder
    private func lights(of today: InkToday, scale: CGFloat) -> some View {
        if path.isSomeoneOut {
            Color.clear
                .frame(width: 44, height: 44)
                .accessibilityElement()
                .accessibilityLabel("Somebody else walked in the last hour")
                .accessibilityIdentifier("ink_someone_out")
                .position(x: today.farthest.x * scale, y: today.farthest.y * scale)
                .allowsHitTesting(false)
        }
        if let remembered = path.remembered, path.lantern != nil {
            Button { onRemember(remembered.walk) } label: {
                Text(remembered.words)
                    .font(.custom("Lato-Regular", size: 11, relativeTo: .caption2))
                    .foregroundStyle(quiet)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .fixedSize()
                    .padding(.top, 84 * scale)
                    .padding(.leading, 14)
                    .padding(.trailing, 14 + 50 * scale)
                    .padding(.bottom, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(remembered.intention ?? "")
            .accessibilityHint("Opens the walk")
            .accessibilityIdentifier("ink_remembered")
            .position(x: InkToday.floatingWords * scale + 25 * scale, y: today.floating.y * scale + 16 * scale)
        }
    }

    private var choices: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                HStack(spacing: 26) { ForEach(WalkMode.allCases, id: \.self, content: choice) }
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                Text(path.mode.subtitle)
                    .font(.custom("Lato-Regular", size: 13, relativeTo: .caption))
                    .foregroundStyle(quiet)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .contentTransition(.opacity)
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("path")).minY } action: { onTop($0) }
            Button { onBegin(path.mode) } label: {
                Text("Begin")
                    .font(Constants.Typography.button)
                    .foregroundStyle(Color.parchment)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color.stone, in: RoundedRectangle(cornerRadius: Constants.UI.CornerRadius.normal))
            }
            .accessibilityLabel("Begin your journey")
            .accessibilityIdentifier("start_walk_button")
        }
    }

    private func choice(_ mode: WalkMode) -> some View {
        let isChosen = mode == path.mode
        return Button {
            guard !isChosen else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            path.mode = mode
        } label: {
            Text(mode.buttonLabel)
                .font(.custom(isChosen ? "CormorantGaramond-SemiBold" : "CormorantGaramond-Regular", size: 23, relativeTo: .title3))
                .foregroundStyle(isChosen ? ink(isDarkBelow) : quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.bottom, 5)
                .background(alignment: .bottom) { InkUnderline().fill(ink(isDarkBelow)).frame(height: 4).opacity(isChosen ? 0.85 : 0) }
                .frame(minWidth: 60, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(mode.rawValue)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// One stroke of a brush that was set down firmly and lifted slowly.
private struct InkUnderline: Shape {
    func path(in box: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: box.minX, y: box.minY + box.height * 0.55))
            path.addQuadCurve(to: CGPoint(x: box.maxX, y: box.minY + box.height * 0.1), control: CGPoint(x: box.midX * 0.8, y: box.minY + box.height * 0.1))
            path.addQuadCurve(to: CGPoint(x: box.minX, y: box.minY + box.height * 0.55), control: CGPoint(x: box.midX * 0.7, y: box.maxY * 1.05))
        }
    }
}
