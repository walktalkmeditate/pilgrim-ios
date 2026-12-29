import SwiftUI

extension EnvironmentValues {
    /// The paper of a page that is read and not painted, nil where Ink is off.
    @Entry var inkPaper: InkPaper?
}

/// Lays ink paper under everything inside while Ink is on.
struct InkPaperHere: ViewModifier {
    let isOn: Bool
    @EnvironmentObject private var appearance: AppearanceManager
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View { content.environment(\.inkPaper, isOn ? InkPaper(appearance, scheme) : nil) }
}

extension InkPaper {
    init(_ appearance: AppearanceManager, _ scheme: ColorScheme) {
        self = appearance.isConstellation ? .constellation : (scheme == .dark ? .dark : .light)
    }
}
