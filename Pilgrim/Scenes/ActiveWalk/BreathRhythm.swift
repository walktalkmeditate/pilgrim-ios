import Foundation

enum BreathPhase {
    case inhale, holdIn, exhale, holdOut
}

struct BreathRhythm: Identifiable {
    let id: Int
    let name: String
    let label: String
    let description: String
    let inhale: Double
    let holdIn: Double
    let exhale: Double
    let holdOut: Double

    var isNone: Bool { inhale == 0 }

    static let all: [BreathRhythm] = [
        BreathRhythm(id: 0, name: "Calm", label: "5 / 7", description: "Long exhale for gentle relaxation", inhale: 5, holdIn: 0, exhale: 7, holdOut: 0),
        BreathRhythm(id: 1, name: "Equal", label: "4 / 4", description: "Balanced and simple", inhale: 4, holdIn: 0, exhale: 4, holdOut: 0),
        BreathRhythm(id: 2, name: "Relaxing", label: "4-7-8", description: "Deep relaxation with held breath", inhale: 4, holdIn: 7, exhale: 8, holdOut: 0),
        BreathRhythm(id: 3, name: "Box", label: "4-4-4-4", description: "Four equal phases for focus", inhale: 4, holdIn: 4, exhale: 4, holdOut: 4),
        BreathRhythm(id: 4, name: "Coherent", label: "5 / 5", description: "Heart rate variability training", inhale: 5, holdIn: 0, exhale: 5, holdOut: 0),
        BreathRhythm(id: 5, name: "Deep calm", label: "3 / 6", description: "Short inhale, slow release", inhale: 3, holdIn: 0, exhale: 6, holdOut: 0),
        BreathRhythm(id: 6, name: "None", label: "—", description: "Still focus point, open meditation", inhale: 0, holdIn: 0, exhale: 0, holdOut: 0)
    ]
}
