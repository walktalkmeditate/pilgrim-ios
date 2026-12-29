import SwiftUI

/// Path with Ink on: the top of the land, with tonight's sky over it.
struct InkPathView: View {
    let world: InkWorld

    var body: some View {
        InkWorldView(world: world)
            .ignoresSafeArea()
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

    @State private var quote = Self.quote(for: .wander)
    @Environment(\.accessibilityReduceMotion) private var isStill

    /// The quotes are broken for the middle of a page. Beside the moon they find their own lines.
    private static func quote(for mode: WalkMode) -> String { (mode.quotes.randomElement() ?? "").replacingOccurrences(of: "\n", with: " ") }

    /// Until there is a sky the words stand on paper.
    private var isPainted: Bool { path.images[path.mode] != nil }
    private func ink(_ isDark: Bool) -> Color { Color(uiColor: InkColors.ink(isDark ? .dark : .light)) }
    private var paper: InkPaper { path.today?.paper ?? .light }
    private var above: Color { ink(isPainted ? path.today?.isDarkAbove ?? false : paper != .light) }
    private var isDarkBelow: Bool { isPainted ? path.today?.isDarkBelow ?? false : paper != .light }
    private var quiet: Color { Color(uiColor: InkColors.quiet(isDarkBelow ? .dark : .light)) }

    var body: some View {
        GeometryReader { screen in
            let insets = Self.insets
            ZStack(alignment: .topLeading) {
                Text(quote)
                    .font(.custom("CormorantGaramond-Regular", size: 27, relativeTo: .title))
                    .foregroundStyle(above)
                    .lineLimit(6)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.opacity)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .frame(width: screen.size.width * 0.52, height: screen.size.height * 0.24, alignment: .topLeading)
                    .padding(.top, insets.top + max(10, screen.size.height * 0.07))
                    .padding(.leading, 28)
                choices
                    .padding(.horizontal, Constants.UI.Padding.big)
                    .padding(.bottom, insets.bottom + Constants.UI.Padding.normal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .animation(isStill ? nil : .easeInOut(duration: 0.4), value: quote)
        .animation(isStill ? nil : .easeInOut(duration: 0.4), value: isDarkBelow)
        .animation(isStill ? nil : .easeInOut(duration: 0.4), value: above)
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
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { onTop($0) }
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
            quote = Self.quote(for: mode)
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

    /// The land moves this page up and down, and the clock and the bar do not move with it.
    private static var insets: UIEdgeInsets {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return .zero }
        return UIEdgeInsets(top: window.safeAreaInsets.top, left: 0, bottom: window.safeAreaInsets.bottom + 49, right: 0)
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
