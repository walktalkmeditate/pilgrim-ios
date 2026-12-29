import SwiftUI

struct CanvasBackground: ViewModifier {
    @EnvironmentObject private var appearanceManager: AppearanceManager
    @Environment(\.inkPaper) private var inkPaper

    func body(content: Content) -> some View { content.background(color) }

    private var color: Color {
        if let inkPaper { return Color(uiColor: InkColors.paper(inkPaper)) }
        return appearanceManager.isConstellation ? Color(red: 0.039, green: 0.039, blue: 0.071) : Color.parchment
    }
}

extension View {
    /// Top-level screen background. Paints parchment normally, deep indigo
    /// in Constellation mode. Reactive via injected AppearanceManager.
    func canvasBackground() -> some View {
        modifier(CanvasBackground())
    }
}
