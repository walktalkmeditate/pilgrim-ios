import SwiftUI
import WidgetKit

/// The walker, for Control Center, the Lock Screen and the Action button.
struct PilgrimWalkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "PilgrimWalkControl") {
            ControlWidgetButton(action: WalkIntent()) { Label("Walk", image: "pilgrim.hat") }
        }
        .displayName("Walk")
        .description("Opens Pilgrim where a walk begins.")
    }
}
