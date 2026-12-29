import SwiftUI
import Observation

/// Small views of Path for the Settings page: today's mountains at its top, and one on each paper to choose a theme by.
@MainActor @Observable
final class InkViews {
    private(set) var images: [InkPaper: CGImage] = [:]
    private(set) var today: InkToday?
    @ObservationIgnored private let studio: EmakiStudio

    /// The land lies high here, because words come soon after it.
    static let room = InkToday.Room(stand: 1000, foot: 1500, clock: 90)

    init(studio: EmakiStudio = .shared) { self.studio = studio }

    /// The one that fills the page first.
    func paint(_ paper: InkPaper, of journal: InkJournal, now: Date = Date()) async {
        guard journal.state != .opening else { return }
        let today = InkToday(of: journal.roll, on: journal.land, paper: paper, mode: .wander, room: Self.room, now: now)
        self.today = today
        for paper in [paper] + InkPaper.allCases.filter({ $0 != paper }) {
            var view = today
            view.paper = paper
            guard !Task.isCancelled, let image = await studio.image(of: view, window: 0) else { return }
            images[paper] = image
        }
    }
}

/// Today's mountains and sky, fading into the paper.
struct InkSettingsTop: View {
    let views: InkViews
    let paper: InkPaper
    /// What lies over it, the clock and the empty bar.
    let covered: CGFloat
    @Environment(\.accessibilityReduceMotion) private var isStill

    /// How much of its width it is high, and where the words may begin.
    static let height = 0.84, words = 0.66

    var body: some View {
        GeometryReader { page in
            let width = page.size.width
            ZStack(alignment: .top) {
                if let image = views.images[paper] {
                    Image(decorative: image, scale: 1).resizable().frame(width: width, height: width * EmakiCanvas.h / EmakiCanvas.w)
                        .transition(.opacity)
                }
                if paper == .light, views.today?.isDarkAbove == true {
                    // The clock stays dark in the light theme.
                    LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 70)
                }
            }
            .frame(width: width, height: width * Self.height, alignment: .top)
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 0.94)], startPoint: .top, endPoint: .bottom))
            .offset(y: -covered)
            .animation(isStill ? nil : .easeIn(duration: 0.5), value: views.images[paper] == nil)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The themes, chosen by how they look.
struct InkThemes: View {
    let views: InkViews
    @Binding var mode: String

    private static let all = [("system", "Auto"), ("light", "Light"), ("dark", "Dark"), ("constellation", "Constellation")]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(Self.all, id: \.0) { value, label in
                Button { mode = value } label: {
                    VStack(spacing: 6) {
                        picture(of: value)
                            .aspectRatio(0.66, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.stone, lineWidth: mode == value ? 2.5 : 0) }
                        Text(label)
                            .font(Constants.Typography.caption)
                            .foregroundColor(mode == value ? .ink : .fog)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
                .accessibilityAddTraits(mode == value ? .isSelected : [])
                .accessibilityIdentifier("ink_theme_\(value)")
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    @ViewBuilder
    private func picture(of value: String) -> some View {
        switch value {
        case "light": view(.light)
        case "dark": view(.dark)
        case "constellation": view(.constellation)
        default:
            // Half of each, because the phone decides.
            GeometryReader { tile in
                view(.light)
                view(.dark).mask(alignment: .trailing) { Rectangle().frame(width: tile.size.width / 2) }
            }
        }
    }

    private func view(_ paper: InkPaper) -> some View {
        Color(uiColor: InkColors.paper(paper)).overlay {
            if let image = views.images[paper] {
                // Mountains, trail and moon, and not the empty land below.
                GeometryReader { tile in
                    let width = tile.size.height / 1.05
                    Image(decorative: image, scale: 1).resizable().interpolation(.high).frame(width: width, height: width * EmakiCanvas.h / EmakiCanvas.w)
                        .offset(x: (tile.size.width - width) * 0.62, y: -width * 0.06)
                }
                .transition(.opacity)
            }
        }
        .clipped()
        .animation(.easeIn(duration: 0.4), value: views.images[paper] == nil)
    }
}

/// Before iOS 26 a bar without a name in it stays clear, and the words would run on under the clock.
struct InkPaperBehindTheClock: ViewModifier {
    let isNeeded: Bool
    @Environment(\.inkPaper) private var paper

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
        } else {
            // One branch for both, or the page would be built anew under the finger that turned Ink on.
            content
                .toolbarBackground(paper.map { AnyShapeStyle(Color(uiColor: InkColors.paper($0))) } ?? AnyShapeStyle(.bar), for: .navigationBar)
                .toolbarBackground(paper == nil ? .automatic : (isNeeded ? .visible : .hidden), for: .navigationBar)
        }
    }
}
