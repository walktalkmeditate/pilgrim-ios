import AppIntents
import SwiftUI
import UIKit
import WidgetKit

/// A touch on the water. The ring is drawn by the widget as it changes from one count to the next.
struct InkRingIntent: AppIntent {
    static let title: LocalizedStringResource = "Touch the water"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        InkHomeShelf.standard.rings += 1
        return .result()
    }
}

/// A touch on the walker. They bow.
struct InkGreetIntent: AppIntent {
    static let title: LocalizedStringResource = "Greet the walker"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        InkHomeShelf.standard.greetings += 1
        return .result()
    }
}

/// A touch on the water while a lantern floats there opens the app, which then finds here whose lantern it was. A link would be simpler, but the system gives
/// the app the address of the whole widget instead.
struct InkLanternIntent: AppIntent {
    static let title: LocalizedStringResource = "Open the walk of another year"
    static let isDiscoverable = false
    static let openAppWhenRun = true

    @Parameter(title: "Walk") var walk: String

    init() {}
    init(_ walk: UUID) { self.walk = walk.uuidString }

    func perform() async throws -> some IntentResult {
        InkHomeShelf.standard.wished = UUID(uuidString: walk)
        await MainActor.run { NotificationCenter.default.post(name: .pilgrimOpenHome, object: nil) }
        return .result()
    }
}

/// Path as the widget shows it: the land in its light, and on it the moon, the walker and whatever this day brings.
struct InkHomeView: View {
    let moment: InkHomeMoment
    let note: InkHomeNote
    let rings: Int
    var greetings = 0
    let size: InkHomeSize

    @Environment(\.colorScheme) private var scheme

    private var shelf: InkHomeShelf { .standard }
    private var paper: String { scheme == .dark ? note.darkPaper : note.paper }
    private var light: InkHomeLight? { InkHomeLight.closest(to: moment.sun, of: shelf.lights(size, paper, land: note.land)) }
    private var isNight: Bool { moment.sun < -6 }
    private var isDark: Bool { paper != "light" || isNight }

    static func isReady(_ note: InkHomeNote, _ size: InkHomeSize) -> Bool {
        note.isOn && !note.land.isEmpty && !InkHomeShelf.standard.lights(size, note.paper, land: note.land).isEmpty
    }

    var body: some View {
        GeometryReader { room in
            // The picture covers the widget, whose shape is not quite the same on every phone.
            let scale = max(room.size.width / 1000, room.size.height / size.tall)
            ZStack(alignment: .topLeading) {
                if let light {
                    picture(shelf.picture(size, paper, light, land: note.land))
                        .frame(width: 1000 * scale, height: size.tall * scale)
                        .id(light)
                        .transition(.opacity)
                }
                moon(scale)
                if moment.walker == .away { footprints(scale) }
                if moment.isMoonOnWater, let place = note.mirrors[size.rawValue], place.count == 3 { mirror(place, scale) }
                if moment.lantern != nil { lantern(scale) }
                if note.hasWater || moment.lantern != nil { water(scale) }
                walker(scale)
            }
            .frame(width: 1000 * scale, height: size.tall * scale, alignment: .topLeading)
            .position(x: room.size.width / 2, y: room.size.height / 2)
        }
        .animation(.easeInOut(duration: 2), value: moment)
        .widgetURL(InkHomeLink.path)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Path")
        .accessibilityValue(words)
    }

    private var words: String {
        let walker = switch moment.walker {
        case .away: "Out walking with you"
        case .sitting: "The walker sits by the water"
        case .walking: "The walker is on the trail"
        }
        return moment.lantern == nil ? walker : walker + ". A lantern floats for a walk on this day in another year"
    }

    /// On a tinted home screen it keeps its light and shade in one color.
    @ViewBuilder
    private func picture(_ url: URL?) -> some View {
        if let image = url.flatMap({ UIImage(contentsOfFile: $0.path) }) {
            Image(uiImage: image).resizable().widgetAccentedRenderingMode(.desaturated)
        }
    }

    // MARK: - The moon

    private func moon(_ scale: CGFloat) -> some View {
        let place = size.moon, wide = place.radius * 2.1 * scale
        return ZStack {
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.4 * moment.lit), .white.opacity(0)], center: .center, startRadius: wide * 0.45, endRadius: wide))
                .frame(width: wide * 2, height: wide * 2)
            picture(shelf.moon)
                .frame(width: wide, height: wide)
                .mask(InkLitMoon(lit: moment.lit, isRightSide: moment.isRightSide).frame(width: wide, height: wide).blur(radius: 0.7))
                .opacity(paper == "light" ? 1 : 0.92)
        }
        .position(x: place.x * scale, y: place.y * scale)
    }

    /// The full moon as it lies on the lake.
    private func mirror(_ place: [Double], _ scale: CGFloat) -> some View {
        // The picture is 420 by 520, with a moon of 122 whose middle is 130 from the top.
        let k = place[2] / 122 * scale
        return picture(shelf.mirror)
            .frame(width: 420 * k, height: 520 * k)
            .opacity(0.88)
            .position(x: place[0] * scale, y: place[1] * scale + 130 * k)
            .transition(.opacity)
            .accessibilityHidden(true)
    }

    // MARK: - The walker

    @ViewBuilder
    private func walker(_ scale: CGFloat) -> some View {
        switch moment.walker {
        case .away: EmptyView()
        case .sitting: greeting(.sitting, size.seat, scale).transition(.opacity)
        case .walking(let part): greeting(.standing, size.walker(at: part), scale).transition(.opacity)
        }
    }

    /// Two of them take turns, as the rings do: whoever is there bows and is gone at the lowest point, and the other comes up from it.
    /// Down and up again is more than a widget can do with one.
    private func greeting(_ pose: InkHomeShelf.Figure, _ place: (x: Double, y: Double, height: Double), _ scale: CGFloat) -> some View {
        let wide = max(44, place.height * 0.8 * scale), right = min(place.x * scale + wide / 2, (size.lake.x - size.lake.width / 2) * scale)
        return ZStack(alignment: .topLeading) {
            bowing(isThere: greetings.isMultiple(of: 2), pose, place, scale)
            bowing(isThere: !greetings.isMultiple(of: 2), pose, place, scale)
            Button(intent: InkGreetIntent()) { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel("Greet the walker")
                .frame(width: wide, height: max(44, place.height * scale))
                // Beside the water, which has a touch of its own.
                .position(x: right - wide / 2, y: (place.y - place.height * 0.45) * scale)
        }
    }

    private func bowing(isThere: Bool, _ pose: InkHomeShelf.Figure, _ place: (x: Double, y: Double, height: Double), _ scale: CGFloat) -> some View {
        figure(pose, place, scale, bow: isThere ? 0 : 17, isThere: isThere)
    }

    /// The pictures are 280 by 320, for a walker of 240 whose feet are at (134, 298).
    private func figure(
        _ figure: InkHomeShelf.Figure, _ place: (x: Double, y: Double, height: Double), _ scale: CGFloat, bow: Double, isThere: Bool
    ) -> some View {
        let k = place.height / 240 * scale
        return picture(shelf.figure(figure, paper, isNight: isNight))
            .frame(width: 280 * k, height: 320 * k)
            .rotationEffect(.degrees(bow), anchor: UnitPoint(x: 134.0 / 280, y: 298.0 / 320))
            .animation(isThere ? .easeOut(duration: 0.8).delay(0.74) : .easeInOut(duration: 0.7), value: greetings)
            .opacity(isThere ? 1 : 0)
            .animation(.linear(duration: 0.02).delay(0.72), value: greetings)
            .position(x: place.x * scale + 6 * k, y: place.y * scale - 138 * k)
    }

    /// Away from here, along the trail, and smaller the farther they are.
    private func footprints(_ scale: CGFloat) -> some View {
        ForEach(0..<9, id: \.self) { step in
            let part = 0.12 + 0.075 * Double(step), here = size.trail(part), next = size.trail(part + 0.02)
            let near = pow(part, 0.8), side = step.isMultiple(of: 2) ? 1.0 : -1.0
            Ellipse()
                .fill(isDark ? Color.white : Color(red: 0.24, green: 0.27, blue: 0.33))
                .opacity(0.25 + 0.4 * near)
                .frame(width: size.trailWidth * 0.5 * (0.3 + near) * scale, height: size.trailWidth * 0.95 * (0.3 + near) * scale)
                .rotationEffect(.radians(atan2(next.y - here.y, next.x - here.x) + .pi / 2))
                .position(x: (here.x + side * size.trailWidth * 0.42 * (0.25 + near)) * scale, y: here.y * scale)
        }
        .transition(.opacity)
        .accessibilityHidden(true)
    }

    // MARK: - The water

    private func water(_ scale: CGFloat) -> some View {
        let lake = size.lake, tall = lake.width * lake.tilt
        return ZStack {
            ring(leaves: rings.isMultiple(of: 2), scale)
            ring(leaves: !rings.isMultiple(of: 2), scale)
            // A lantern is too small for a finger, so on its day the whole lake leads to its walk.
            Group {
                if let walk = moment.lantern {
                    Button(intent: InkLanternIntent(walk)) { Color.clear.contentShape(Rectangle()) }
                        .accessibilityLabel("A walk on this day in another year")
                } else {
                    Button(intent: InkRingIntent()) { Color.clear.contentShape(Rectangle()) }
                        .accessibilityLabel("Touch the water")
                }
            }
            .buttonStyle(.plain)
        }
        .frame(width: lake.width * scale, height: max(44, tall * scale))
        .position(x: lake.x * scale, y: lake.y * scale)
    }

    /// Two take turns: with each touch one grows until it has faded, and the other waits, too small to be seen. Kept this plain because
    /// a widget draws nothing at all of a ring that is clipped to the shore, and knows no transition of ours. The simulator shows
    /// none of it moving.
    private func ring(leaves: Bool, _ scale: CGFloat) -> some View {
        Ellipse()
            .stroke(.white, lineWidth: 1.2)
            .frame(width: size.lake.width * 0.86 * scale, height: size.lake.width * size.lake.tilt * 0.78 * scale)
            .scaleEffect(leaves ? 1 : 0.02)
            .opacity(leaves ? 0 : 0.9)
            .animation(leaves ? .easeOut(duration: 1.9) : .linear(duration: 0.01), value: rings)
    }

    private func lantern(_ scale: CGFloat) -> some View {
        // The picture is 150 by 190, with its waterline at (75, 128).
        let k = size.figure / 330 * 0.8 * scale
        return picture(shelf.figure(.lantern, paper, isNight: isNight))
            .frame(width: 150 * k, height: 190 * k)
            .position(x: size.lantern.x * scale, y: size.lantern.y * scale - 33 * k)
    }
}

/// The part of the moon that the sun reaches.
struct InkLitMoon: Shape {
    let lit: Double
    let isRightSide: Bool

    func path(in box: CGRect) -> Path {
        let radius = box.width / 2.1, side = isRightSide ? 1.0 : -1.0
        func point(_ turn: Double, _ width: Double) -> CGPoint {
            CGPoint(x: box.midX + side * cos(turn) * radius * width, y: box.midY + sin(turn) * radius)
        }
        let turns = (0...40).map { -Double.pi / 2 + Double($0) / 40 * .pi }
        return Path { path in
            path.addLines(turns.map { point($0, 1) } + turns.reversed().map { point($0, 1 - 2 * lit) })
            path.closeSubpath()
        }
    }
}

/// The walker's hat, with the same curves as the painted one.
struct InkHat: Shape {
    func path(in box: CGRect) -> Path {
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: box.minX + x * box.width, y: box.minY + y * box.height) }
        return Path { path in
            path.move(to: at(0, 0.86))
            path.addQuadCurve(to: at(0.5, 0), control: at(0.38, 0.42))
            path.addQuadCurve(to: at(1, 0.86), control: at(0.62, 0.42))
            path.addQuadCurve(to: at(0, 0.86), control: at(0.5, 1.14))
        }
    }
}
