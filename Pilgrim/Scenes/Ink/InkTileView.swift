import ImageIO
import SwiftUI
import UIKit

/// One update of the scroll: the scene, the walker in it, and what lies on the trail. Whoever puts words on it does that themselves.
///
/// A Live Activity may move for two seconds after each update, and only from one value to the next, so everything here is a value that
/// changes once. All of it was tried on a locked screen; the ways that look simpler show nothing, jump, or fade.
struct InkTileView: View {
    private let tile: InkTile
    private let walk: Int
    private let shelf: InkHomeShelf
    private let note: InkHomeNote
    private let isNight: Bool
    private let pictures = Pictures()

    /// Whether what is seen of it is dark, for the words on it. That is a question of what has been painted.
    static func isDark(_ tile: InkTile, of walk: Int, isPhoneDark: Bool, shelf: InkHomeShelf = .standard) -> Bool {
        let note = shelf.note, paper = isPhoneDark ? note.darkPaper : note.paper
        return paper != "light" || (shelf.light(of: tile.scene.kind, paper, closestTo: tile.light, of: walk) ?? tile.light).sun < -6
    }

    /// No wider than it is seen. The system shows gray for a picture that is larger than the tile, as the scenes are on an iPhone SE and on
    /// the watch. It also never shows an update with more than two megabytes of pictures, and says so nowhere, so what is a JPEG stays one.
    static func image(at url: URL, upTo wide: Int) -> UIImage? {
        guard let file = CGImageSourceCreateWithURL(url as CFURL, nil), let size = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any] else { return nil }
        guard let width = size[kCGImagePropertyPixelWidth] as? Int, width > wide else { return UIImage(contentsOfFile: url.path) }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: wide] as CFDictionary
        guard let small = CGImageSourceCreateThumbnailAtIndex(file, 0, options).map({ UIImage(cgImage: $0) }) else { return nil }
        return CGImageSourceGetType(file) as String? == "public.jpeg" ? small.jpegData(compressionQuality: 0.8).flatMap { UIImage(data: $0) } : small
    }

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var sharpness
    @Environment(\.isLuminanceReduced) private var isDim
    @Environment(\.accessibilityReduceMotion) private var isCalm

    static let ratio = 1000.0 / 431
    private static let length = 2.0, poses = 8

    /// `walk` is whose pictures they are. In the Dynamic Island it is always night.
    init(_ tile: InkTile, of walk: Int, isNight: Bool = false, shelf: InkHomeShelf = .standard) {
        (self.tile, self.walk, self.isNight, self.shelf, note) = (tile, walk, isNight, shelf, shelf.note)
    }

    private var paper: String { isNight || scheme == .dark ? note.darkPaper : note.paper }
    private var light: InkHomeLight { isNight ? .night : tile.light }
    /// The walker stands in the light of the picture, which may be older than the hour.
    private var isNightPicture: Bool { pictures.isNight { (shelf.light(of: tile.scene.kind, paper, closestTo: light, of: walk) ?? light).sun < -6 } }
    private var isDarkPicture: Bool { paper != "light" || isNightPicture }
    private var isStill: Bool { isDim || isCalm }

    /// The same picture is needed in several places, and a widget has little memory. One tile asks for each only once.
    final class Pictures {
        private var all: [URL: (wide: Int, image: UIImage?)] = [:], night: Bool?

        /// The system measures first, with a tile that has no width yet or hardly any. What was read for that is too small afterwards.
        func callAsFunction(_ url: URL?, upTo wide: CGFloat) -> UIImage? {
            guard let url, wide >= 1 else { return nil }
            if let known = all[url], known.wide >= Int(wide) { return known.image }
            let image = InkTileView.image(at: url, upTo: Int(wide))
            all[url] = (Int(wide), image)
            return image
        }

        func isNight(_ look: () -> Bool) -> Bool {
            if let night { return night }
            let found = look()
            night = found
            return found
        }
    }

    var body: some View {
        GeometryReader { room in
            let scale = room.size.width / 1000
            ZStack(alignment: .topLeading) {
                scenes(scale)
                walker(scale)
            }
            .frame(width: room.size.width, height: 431 * scale, alignment: .topLeading)
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
        .clipped()
    }

    // MARK: - The scenes

    /// The scroll. A Live Activity knows no transition but fading, and it also fades a picture that changes. So nothing comes and nothing
    /// goes: the scenes lie side by side and move. Three take turns as the one that is seen, the one before it on the left, and one that
    /// lies ready on the right, whose picture is the same before and after. The house stays on the left of them all, because that is where
    /// everybody comes back to.
    ///
    /// While the screen is off the system leaves out updates. Then another scene than the one before was seen last, and nothing may roll: it
    /// would come alone, over the bare sheet below. Of two animations the inner one counts. The walker can have only one, or they fade.
    private func scenes(_ scale: CGFloat) -> some View {
        let isHome = tile.turn == 0 || tile.isBack
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(isDarkPicture ? Color(red: 0.36, green: 0.49, blue: 0.64) : Color(red: 0.94, green: 0.93, blue: 0.9))
            place(isHome ? tile.scene : tile.turn == 1 ? tile.left ?? .init() : .init(), at: isHome ? 0 : -1, isSeen: isHome || (tile.isRolling && tile.turn == 1), scale)
            ForEach(0..<3, id: \.self) { slot in
                let ago = (tile.turn - slot + 3) % 3, isLeaving = ago == 1 && tile.isRolling && (tile.turn > 1 || tile.isBack)
                place(
                    isLeaving ? tile.left ?? tile.coming : ago == 0 && !isHome ? tile.scene : tile.coming, at: ago == 0 ? 0 : ago == 1 && !tile.isBack ? -1 : 1,
                    isSeen: isLeaving || (ago == 0 && !isHome), scale)
            }
        }
    }

    /// Whatever is not seen may jump to where it is needed next.
    private func place(_ scene: InkTile.Scene, at place: CGFloat, isSeen: Bool, _ scale: CGFloat) -> some View {
        ZStack {
            ZStack(alignment: .topLeading) {
                picture(shelf.scene(scene.kind, isMisty: false, paper, closestTo: light, of: walk), scale)
                if scene.kind == .clearing { picture(shelf.scene(.clearing, isMisty: true, paper, closestTo: light, of: walk), scale).opacity(scene.mist) }
                if let visitor = scene.visitor { animal(visitor, scale) }
                ForEach(scene.lights, id: \.self) { x in
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 0.84, green: 0.2, blue: 0.12), .red.opacity(0.35), .red.opacity(0)], center: .center, startRadius: 0, endRadius: 17 * scale))
                        .frame(width: 34 * scale, height: 34 * scale)
                        .position(x: CGFloat(x) * scale, y: InkTile.trail(at: Double(x), scene.kind) * scale)
                        .transition(.opacity)
                }
            }
            .frame(width: 1000 * scale, height: 431 * scale, alignment: .topLeading)
            .offset(x: place * 1000 * scale)
            .animation(.linear(duration: 0.01), value: tile.follows)
            .animation(isStill || !isSeen ? .linear(duration: 0.01) : .linear(duration: Self.length), value: tile)
            if scene.kind == .water, place == 0, isSeen { rings(scale) }
        }
        .compositingGroup()
        .opacity(isSeen ? 1 : 0)
        .animation(isStill && tile.isRolling ? .linear(duration: 0.6) : .linear(duration: 0.01), value: tile.count)
    }

    @ViewBuilder
    private func picture(_ url: URL?, _ scale: CGFloat) -> some View {
        if let image = pictures(url, upTo: 1000 * scale * sharpness) {
            Image(uiImage: image).resizable().frame(width: 1000 * scale, height: 431 * scale)
        } else {
            Rectangle().fill(isDarkPicture ? Color(red: 0.17, green: 0.24, blue: 0.33) : Color(red: 0.95, green: 0.94, blue: 0.91)).frame(width: 1000 * scale, height: 431 * scale)
        }
    }

    /// Two take turns, as on the home screen.
    private func rings(_ scale: CGFloat) -> some View {
        ForEach(0..<2, id: \.self) { turn in
            let isLeaving = tile.figure == .sitting && tile.count.isMultiple(of: 2) == (turn == 0)
            Ellipse()
                .stroke(.white, lineWidth: 1)
                .frame(width: 330 * scale, height: 43 * scale)
                .scaleEffect(isLeaving ? 1 : 0.02)
                .opacity(isLeaving || tile.figure != .sitting ? 0 : 0.8)
                .animation(isLeaving && !isStill ? .easeOut(duration: Self.length - 0.1) : .linear(duration: 0.01), value: tile.count)
                .position(x: 600 * scale, y: 292 * scale)
        }
    }

    private func animal(_ visitor: InkTile.Visitor, _ scale: CGFloat) -> some View {
        // 420 by 320, for an animal of 200 whose feet are at (210, 290).
        let tall: CGFloat = switch visitor { case .hare: 66; case .fox: 86; case .deer: 132; case .crane: 120 }, k = tall / 200 * scale
        return Group {
            if let image = pictures(shelf.visitor(visitor, isNight: isDarkPicture), upTo: 1000 * scale * sharpness) { Image(uiImage: image).resizable() }
        }
        .frame(width: 420 * k, height: 320 * k)
        .position(x: 640 * scale, y: 322 * scale - 130 * k)
    }

    // MARK: - The walker

    /// The feet step. The system knows one moment for one picture, in which all of it changes, its place as well. So each picture of a
    /// step has a place of its own a little further on, and is seen there until the next one comes. On the way into another scene that
    /// would be long strides, so there one picture glides, and whoever sits down does so when they have arrived.
    private func walker(_ scale: CGFloat) -> some View {
        let isUp = tile.figure == .walking || tile.figure == .standing, arrival = tile.isRolling && !isStill ? Self.length : 0
        return ZStack {
            steps(isShown: isUp && !tile.isRolling && tile.count.isMultiple(of: 2), scale)
            steps(isShown: isUp && !tile.isRolling && !tile.count.isMultiple(of: 2), scale)
            seen(tile.isRolling, until: isUp ? nil : arrival) {
                ZStack { figure(.standing, at: Double(tile.x), scale).animation(isStill ? nil : .linear(duration: Self.length), value: tile.count) }.compositingGroup()
            }
            seen(tile.figure == .sitting, from: arrival) { figure(.sitting, at: Double(tile.x), scale) }
            seen(tile.figure == .greeting, from: arrival) { figure(.greeting, at: Double(tile.x), scale) }
        }
    }

    /// Two sets take turns, and while one of them steps the other is made ready again unseen.
    private func steps(isShown: Bool, _ scale: CGFloat) -> some View {
        let step = tile.figure == .walking && !isStill ? Self.length / Double(Self.poses) : 0
        return ForEach(0...Self.poses, id: \.self) { pose in
            let isLast = pose == Self.poses, part = Double(pose) / Double(Self.poses)
            seen(isShown, from: step * Double(pose), until: isLast ? nil : step * Double(pose + 1)) {
                figure(isLast ? .standing : .step(pose), at: Double(tile.from) + Double(tile.x - tile.from) * part, scale)
            }
        }
    }

    /// Comes at one moment after the update and goes at another. A layer for each, or the system would take them for one. What was seen until
    /// now leaves a little late, or for a moment there would be nobody.
    private func seen<Content: View>(_ isShown: Bool, from: Double = 0, until: Double? = nil, @ViewBuilder _ content: () -> Content) -> some View {
        ZStack { content().opacity(isShown ? 1 : 0).animation(.linear(duration: 0.01).delay(isShown ? from : 0.08), value: tile.count) }
            .compositingGroup()
            .opacity(isShown && until != nil ? 0 : 1)
            .animation(.linear(duration: 0.01).delay(isShown ? until ?? 0 : 0.3), value: tile.count)
    }

    /// 280 by 320, for a walker of 240 whose feet are at (134, 298).
    private func figure(_ pose: InkHomeShelf.Pose, at x: Double, _ scale: CGFloat) -> some View {
        let k = 122 / 240 * scale
        return Group {
            if let image = pictures(shelf.pose(pose, paper, isNight: isNightPicture), upTo: 1000 * scale * sharpness) { Image(uiImage: image).resizable() }
        }
        .frame(width: 280 * k, height: 320 * k)
        .position(x: x * scale + 6 * k, y: (InkTile.trail(at: x, tile.scene.kind) + 4) * scale - 138 * k)
    }
}
