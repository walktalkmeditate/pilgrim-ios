import SwiftUI
import Observation

/// What a walk that just ended needs to paint itself in.
@MainActor @Observable
final class InkFinishing {
    /// `hills` is how the ink runs over the land, and `water` how it follows the way that was walked.
    struct Painting { let land, whole: CGImage, scene: InkScene, hills, water: InkSpread }
    enum State { case waiting, painted(Painting), none }

    private(set) var state = State.waiting
    @ObservationIgnored private let studio: EmakiStudio

    init(studio: EmakiStudio = .shared) { self.studio = studio }

    /// None when the walk cannot be found or painted. The screen is as usual then.
    func paint(_ walk: UUID, on paper: InkPaper, now: Date = Date()) async {
        guard let roll = try? await studio.open(now: now) else { return state = .none }
        let land = InkLand(roll.book, shared: roll.shared, colors: roll.colors)
        guard let scene = InkScene(of: walk, in: roll, on: land, paper: paper),
              let bare = await studio.image(of: scene, isBare: true), let whole = await studio.image(of: scene)
        else { return state = .none }
        let (hills, water) = await Task.detached(priority: .userInitiated) {
            (InkSpread(from: 174, 278, height: 300, seed: scene.seed), InkSpread(along: scene.way(in: 200), height: 300, seed: scene.seed))
        }.value
        state = .painted(Painting(land: bare, whole: whole, scene: scene, hills: hills, water: water))
    }
}

extension InkFinishing {
    /// As small as a stamp, for the invitation. Nil when it cannot be painted.
    static func stamp(of walk: UUID, on paper: InkPaper, studio: EmakiStudio = .shared, now: Date = Date()) async -> CGImage? {
        guard let roll = try? await studio.open(now: now), let scene = InkScene(of: walk, in: roll, on: InkLand(roll.book, shared: roll.shared), paper: paper),
              let whole = await studio.image(of: scene), let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
                  data: nil, width: 186, height: 279, bitsPerComponent: 8, bytesPerRow: 186 * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(whole, in: CGRect(x: 0, y: 0, width: 186, height: 279))
        return context.makeImage()
    }
}

/// The walk that just ended, at the top of the screen after it. The hills come first, then the water runs along the way that was
/// walked, and then the words. Once, and afterward it is a picture.
struct InkFinishedWalk: View {
    let walk: WalkInterface

    @State private var finishing = InkFinishing()
    @State private var hasWords = false
    @State private var isDone = false
    @EnvironmentObject private var appearance: AppearanceManager
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isStill

    /// Down to the walker's feet, where the painting begins to fade for the words of an opened walk.
    private static let shape = 1000.0 / 1412

    private var intention: String? { walk.comment.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 } }

    var body: some View {
        if case .none = finishing.state { EmptyView() } else {
            Color(uiColor: InkColors.paper(InkPaper(appearance, scheme)))
                .aspectRatio(Self.shape, contentMode: .fit)
                .overlay(alignment: .top) { painting }
                .clipShape(RoundedRectangle(cornerRadius: Constants.UI.CornerRadius.normal))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Your walk, painted")
                .accessibilityValue(intention ?? "")
                .accessibilityIdentifier("ink_finished_walk")
                .task { if let id = walk.uuid { await finishing.paint(id, on: InkPaper(appearance, scheme)) } }
        }
    }

    @ViewBuilder
    private var painting: some View {
        if case let .painted(painted) = finishing.state {
            GeometryReader { page in
                let size = CGSize(width: page.size.width, height: page.size.width * EmakiCanvas.h / EmakiCanvas.w)
                ZStack(alignment: .topLeading) {
                    if isStill || isDone {
                        Image(decorative: painted.whole, scale: 1).resizable()
                    } else {
                        InkUncovering(image: painted.land, spread: painted.hills, delay: 0, seconds: 1.3)
                        InkUncovering(image: painted.whole, spread: painted.water, delay: 0.9, seconds: 2.8) {
                            isDone = true
                        }
                    }
                    words(above: painted.scene.isDarkAbove).opacity(hasWords ? 1 : 0)
                }
                .frame(width: size.width, height: size.height)
            }
            .onAppear {
                withAnimation(isStill ? nil : .easeIn(duration: 0.9).delay(2.7)) { hasWords = true }
            }
        }
    }

    private func words(above isDark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(walk.startDate.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(Constants.Typography.caption)
            if let intention {
                Text(intention)
                    .font(.custom("CormorantGaramond-SemiBold", size: intention.count > 70 ? 21 : 28, relativeTo: .title))
                    .minimumScaleFactor(0.6)
                    .lineLimit(6)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .foregroundStyle(Color(uiColor: InkColors.ink(isDark ? .dark : .light)))
        .padding(22)
        .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in width * 0.62 }
        .frame(maxHeight: 200, alignment: .topLeading)
    }
}

/// A picture that ink uncovers.
private struct InkUncovering: UIViewRepresentable {
    let image: CGImage
    let spread: InkSpread
    let delay, seconds: Double
    var then: () -> Void = {}

    func makeUIView(context: Context) -> InkSpreadView {
        let view = InkSpreadView(UIImageView(image: UIImage(cgImage: image)), spread, showing: .inside, frame: .zero)
        Task { [weak view] in
            try? await Task.sleep(for: .seconds(delay))
            view?.run(for: seconds, then: then)
        }
        return view
    }

    func updateUIView(_ view: InkSpreadView, context: Context) {}
}
