import SwiftUI

/// One painting on its paper, whole or with a single walk lit.
struct EmakiPageView: View {
    static let paper = Color(uiColor: EmakiPrint.paper)
    static let shape = EmakiCanvas.w / EmakiCanvas.h

    let painting: EmakiPainting?
    /// See `EmakiPart`. The rest of the page stands back.
    var part: CGImage?
    /// How much of everything but the part shows.
    var rest = 0.3
    /// From 0, not yet painted, to 1. How far the ink of the part has run, or of the whole page when it has no part.
    var bloom = 1.0
    /// The ink fades in where it is instead of running.
    var isStill = false

    var body: some View {
        Self.paper
            .overlay {
                if let painting {
                    picture(painting).opacity(part == nil ? bloom : rest)
                    if let part {
                        picture(painting)
                            .mask { Image(decorative: part, scale: 1).resizable().interpolation(.high) }
                            .mask { ink }
                    }
                }
            }
            .aspectRatio(Self.shape, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }

    private func picture(_ painting: EmakiPainting) -> some View {
        Image(decorative: painting.image, scale: 1).resizable().interpolation(.high)
    }

    @ViewBuilder private var ink: some View {
        if isStill {
            Color.white.opacity(bloom)
        } else {
            GeometryReader { page in
                let reach = page.size.height * 1.3
                RadialGradient(colors: [.white, .white, .clear], center: .center, startRadius: 0, endRadius: reach)
                    .frame(width: reach * 2, height: reach * 2)
                    .scaleEffect(bloom)
                    .position(x: page.size.width / 2, y: page.size.height * 0.75)
            }
        }
    }
}
