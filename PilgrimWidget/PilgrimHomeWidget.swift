//
//  PilgrimHomeWidget.swift
//
//  Home Screen widget for Pilgrim.
//
//  Exists to satisfy Apple App Store review (Guideline 2.1(a)):
//  the Widget Extension target must provide at least one entry in
//  the Home Screen widget gallery, otherwise "Add Widget" flow has
//  no Pilgrim option and the app is flagged as incomplete.
//
//  Beyond unblocking review, this is a quiet piece of daily presence:
//  Path itself, by the hour. With Ink on it is painted from the walks,
//  in pictures the app leaves in the App Group (see InkHome.swift).
//  Otherwise it is the land that comes with the app, in `Plain`.
//
//  Pilgrim
//  Copyright (C) 2025-2026 Walk Talk Meditate contributors
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//

import WidgetKit
import SwiftUI

struct PilgrimHomeWidget: Widget {

    let kind: String = "PilgrimHomeWidget"

    private static var families: [WidgetFamily] {
        if #available(iOS 27.0, *) { [.systemSmall, .systemMedium, .systemLarge, .systemExtraLargePortrait] } else { [.systemSmall, .systemMedium, .systemLarge] }
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PilgrimHomeProvider()) { entry in
            PilgrimHomeWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    Self.parchment
                }
        }
        .contentMarginsDisabled()
        .configurationDisplayName("Pilgrim")
        .description("The walker on the trail, under tonight's moon. With Ink on, the land is your own.")
        .supportedFamilies(Self.families)
    }

    /// Seen for a moment at most, behind the picture. The same as the app's parchment.
    private static let parchment = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.110, green: 0.098, blue: 0.078, alpha: 1.0)
            : UIColor(red: 0.961, green: 0.941, blue: 0.910, alpha: 1.0)
    })
}

// MARK: - Entry

struct PilgrimHomeEntry: TimelineEntry {
    let date: Date
    var note = InkHomeNote()
    var rings = 0
    var greetings = 0
}

// MARK: - Timeline Provider

struct PilgrimHomeProvider: TimelineProvider {
    private let shelf = InkHomeShelf.standard

    func placeholder(in context: Context) -> PilgrimHomeEntry { PilgrimHomeEntry(date: Date()) }

    func getSnapshot(in context: Context, completion: @escaping (PilgrimHomeEntry) -> Void) { completion(entries(from: Date(), hours: 0)[0]) }

    /// Now, and then every full hour for half a day. The system asks again when they run out.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PilgrimHomeEntry>) -> Void) {
        // Asked before the note is read, or an unlock in between would leave the other land there for half a day.
        let now = Date(), isLocked = shelf.isLocked
        completion(Timeline(entries: entries(from: now, hours: 12), policy: isLocked ? .after(now.addingTimeInterval(InkHomeShelf.patience)) : .atEnd))
    }

    private func entries(from now: Date, hours: Int) -> [PilgrimHomeEntry] {
        let note = shelf.note, rings = shelf.rings, greetings = shelf.greetings
        let hour = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        return ([now] + (0..<hours).map { hour.addingTimeInterval(Double($0 + 1) * 3600) }).map {
            PilgrimHomeEntry(date: $0, note: note, rings: rings, greetings: greetings)
        }
    }
}

// MARK: - View

struct PilgrimHomeWidgetView: View {

    let entry: PilgrimHomeEntry
    @Environment(\.widgetFamily) private var family

    private var size: InkHomeSize {
        switch family {
        case .systemSmall: .small
        case .systemMedium: .medium
        case .systemLarge: .large
        default: .page
        }
    }

    var body: some View {
        let shown = InkHomeShown(size, entry.note)
        InkHomeView(moment: InkHomeMoment(at: entry.date, shown.note), note: shown.note, rings: entry.rings, greetings: entry.greetings, size: size, shelf: shown.shelf)
            // While the system waits for the first hour it would paint gray over the land.
            .unredacted()
    }
}
