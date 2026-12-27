import SwiftUI

enum PilgrimageCatalogModel {

    /// "ES · 764 km · 33 stages", or, once the package is here, the route's
    /// own progress instead of the bare stage count. Whether it is installed
    /// is carried by `installBadge` and not by this line: only one route can
    /// be on the phone at a time, so a glyph says it faster than a clause
    /// buried between a distance and a stage count.
    static func card(entry: PilgrimageCatalogEntry, ledger: PilgrimageLedger?, isInstalled: Bool) -> String {
        var parts: [String] = []
        if let country = entry.country, !country.isEmpty { parts.append(country) }
        parts.append(StatsHelper.string(for: entry.distanceKm * 1000, unit: UnitLength.meters, type: .distance))
        if isInstalled {
            parts.append(PilgrimageLedger.progressLine(ledger: ledger, stageCount: entry.stageCount))
        } else {
            parts.append(entry.stageCount == 1 ? "1 stage" : "\(entry.stageCount) stages")
        }
        return parts.joined(separator: " · ")
    }

    /// The glyph marking the one route that is on the phone. `label` is what
    /// VoiceOver reads, so dropping the words from the card costs a screen
    /// reader nothing.
    struct InstallBadge: Equatable {
        let symbol: String
        let label: String
        let tint: Color
    }

    /// `hasUpdate` means the installed `release.txt` trails the catalog's
    /// current release — an update is *waiting*, which is why this says
    /// "update ready" where the card used to say "updated", a word that
    /// claimed the opposite of what it meant.
    static func installBadge(isInstalled: Bool, hasUpdate: Bool) -> InstallBadge? {
        guard isInstalled else { return nil }
        return hasUpdate
            ? InstallBadge(symbol: "arrow.down.circle.fill", label: "update ready", tint: .stone)
            : InstallBadge(symbol: "checkmark.circle.fill", label: "on your phone", tint: .moss)
    }

    /// The catalog's groups, led by the route on this phone when the catalog
    /// doesn't list it or can't be read: its page is the only way to walk the
    /// next stage, and to remove it.
    static func groups(catalog: PilgrimageCatalog?, installed: PilgrimagePackageManager.Installed?) -> [PilgrimageGroup] {
        let listed = (catalog?.groups ?? []).filter { !$0.entries.isEmpty }
        guard let installed, !lists(installed.routeId, in: catalog) else { return listed }
        let route = installed.route
        let entry = PilgrimageCatalogEntry(
            id: installed.routeId, name: route.name, names: route.names, country: route.country, region: route.region,
            distanceKm: route.distanceKm, tradition: route.tradition, stageCount: route.stageCount, bytes: 0)
        return [PilgrimageGroup(id: "on-this-phone", name: "on your phone", entries: [entry])] + listed
    }

    /// A route the catalog doesn't list has no newer release to be measured
    /// against, only its own.
    static func release(for entry: PilgrimageCatalogEntry, catalog: PilgrimageCatalog?,
                        installed: PilgrimagePackageManager.Installed?) -> String {
        if let installed, installed.routeId == entry.id, !lists(entry.id, in: catalog) { return installed.release }
        return catalog?.release ?? ""
    }

    /// A page may open from the phone's own copy before the catalog lands.
    /// An Update checks the files against the entry, so once there is a newer
    /// release the entry has to be that release's too.
    static func current(_ entry: PilgrimageCatalogEntry, in catalog: PilgrimageCatalog?) -> PilgrimageCatalogEntry {
        catalog?.routes.first { $0.id == entry.id } ?? entry
    }

    private static func lists(_ routeId: String, in catalog: PilgrimageCatalog?) -> Bool {
        catalog?.groups.contains { $0.entries.contains { $0.id == routeId } } ?? false
    }

    /// The build marks a route sparse when fewer than half its stages carry
    /// a curated place beyond the start and end towns. The route is still
    /// walkable and still listed — this is the honest caption that keeps it
    /// from promising more than it holds.
    static func sparseNote(for entry: PilgrimageCatalogEntry) -> String? {
        entry.sparse ? "few places marked yet" : nil
    }
}

/// The third door: the routes the dataset says are walkable. A route with a
/// package on this phone is marked; everything else is an invitation.
struct PilgrimageCatalogView: View {

    let onChoose: (Way) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var catalogService = PilgrimageCatalogService.shared
    @ObservedObject private var packages = PilgrimagePackageManager.shared
    @State private var isLoading = true
    @State private var failure: PilgrimageError?
    @State private var ledgers: [String: PilgrimageLedger] = [:]
    @State private var installed: PilgrimagePackageManager.Installed?
    @State private var opened: PilgrimageCatalogEntry?
    /// The NavigationStack's `.task` already runs `load()` once on first
    /// mount; without this flag the List's own `.onAppear` (meant for the
    /// pop-back refresh) fires again right behind it and repeats the same
    /// disk reads for no reason.
    @State private var hasAppearedOnce = false

    private let ledgerStore = PilgrimageLedgerStore()

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Pilgrimages")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text("Pilgrimages")
                            .font(Constants.Typography.heading)
                            .foregroundColor(.ink)
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                            .font(Constants.Typography.button)
                            .foregroundColor(.stone)
                    }
                }
                .navigationDestination(item: $opened) { entry in
                    PilgrimageRouteView(entry: PilgrimageCatalogModel.current(entry, in: catalogService.catalog),
                                        release: release(for: entry),
                                        onChoose: onChoose)
                }
        }
        .task { await load() }
    }

    private var groups: [PilgrimageGroup] {
        PilgrimageCatalogModel.groups(catalog: catalogService.catalog, installed: installed)
    }

    private func release(for entry: PilgrimageCatalogEntry) -> String {
        PilgrimageCatalogModel.release(for: entry, catalog: catalogService.catalog, installed: installed)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading, groups.isEmpty {
            // SwiftUI's, not the project's own ProgressView.
            SwiftUI.ProgressView()
                .tint(.stone)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                // A retry can fail while the in-memory catalog still holds an
                // earlier success — the list branch above wins, so this is
                // the only place that failure would ever reach the pilgrim.
                if let failure {
                    Text(PilgrimageCopy.line(for: failure))
                        .font(Constants.Typography.caption)
                        .foregroundColor(.rust)
                        .padding(.horizontal, Constants.UI.Padding.normal)
                        .padding(.top, Constants.UI.Padding.small)
                }
                List {
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.entries) { entry in
                                Button { opened = entry } label: { row(entry) }
                            }
                        } header: {
                            if let name = group.name {
                                Text(name).font(Constants.Typography.caption)
                            }
                        }
                    }
                }
                // The NavigationStack itself never disappears while the route
                // screen is pushed on top of it, so its own `.task` never
                // reruns on a pop. The List does reappear, and that is the
                // moment a just-downloaded or just-removed route needs to
                // read correctly again — but not on its very first appearance,
                // which the NavigationStack's `.task` already covers.
                .onAppear {
                    if hasAppearedOnce {
                        Task { await load() }
                    } else {
                        hasAppearedOnce = true
                    }
                }
            }
        } else {
            unreachable
        }
    }

    private var unreachable: some View {
        VStack(spacing: Constants.UI.Padding.normal) {
            Text(PilgrimageCopy.line(for: failure ?? .catalogUnreachable))
                .font(Constants.Typography.body)
                .foregroundColor(.fog)
                .multilineTextAlignment(.center)
            Button("try again") { Task { await load(force: true) } }
                .font(Constants.Typography.button)
                .foregroundColor(.stone)
                .frame(minHeight: 44)
        }
        .padding(Constants.UI.Padding.big)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func row(_ entry: PilgrimageCatalogEntry) -> some View {
        let isInstalled = installed?.routeId == entry.id
        let badge = PilgrimageCatalogModel.installBadge(isInstalled: isInstalled,
                                                        hasUpdate: hasUpdate(for: entry))
        HStack(alignment: .top, spacing: Constants.UI.Padding.normal) {
            coverPlate(entry)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Constants.UI.Padding.xs) {
                    Text(entry.name)
                        .font(Constants.Typography.body)
                        .foregroundColor(.ink)
                    if let badge {
                        Image(systemName: badge.symbol)
                            .font(.system(size: 13))
                            .foregroundColor(badge.tint)
                            .accessibilityLabel(badge.label)
                    }
                }
                Text(PilgrimageCatalogModel.card(entry: entry, ledger: ledgers[entry.id],
                                                 isInstalled: isInstalled))
                    .font(Constants.Typography.caption)
                    .foregroundColor(.fog)
                if let sparseNote = PilgrimageCatalogModel.sparseNote(for: entry) {
                    Text(sparseNote)
                        .font(Constants.Typography.caption)
                        .foregroundColor(.fog.opacity(0.7))
                }
            }
        }
    }

    /// From the cached `installed` state `load()` already reads — never
    /// `packages.hasUpdate`, which reparses `route.json` off disk and would
    /// do so once per row on every body pass.
    private func hasUpdate(for entry: PilgrimageCatalogEntry) -> Bool {
        installed.map { $0.routeId == entry.id && $0.release != release(for: entry) } ?? false
    }

    /// The dataset ships no cover images yet (spec open question 1), so the
    /// plate stands where one will go rather than leaving the row lopsided.
    private func coverPlate(_ entry: PilgrimageCatalogEntry) -> some View {
        RoundedRectangle(cornerRadius: Constants.UI.CornerRadius.small)
            .fill(Color.parchmentSecondary)
            .frame(width: 44, height: 44)
            .overlay(
                Text(entry.name.prefix(1))
                    .font(Constants.Typography.heading)
                    .foregroundColor(.stone)
            )
            .accessibilityHidden(true)
    }

    private func load(force: Bool = false) async {
        isLoading = true
        failure = nil
        // Before the network is asked: a route on the phone waits for no signal.
        installed = packages.installed()
        loadLedgers()
        do {
            try await catalogService.load(force: force)
        } catch {
            failure = (error as? PilgrimageError) ?? .catalogUnreachable
        }
        installed = packages.installed()
        loadLedgers()
        isLoading = false
    }

    private func loadLedgers() {
        // `uniquingKeysWith`, not `uniqueKeysWithValues:` — `parse` already
        // drops a repeated id, but this map must never be the thing that
        // traps if that guarantee is ever loosened.
        ledgers = Dictionary(groups.flatMap(\.entries).compactMap { entry in
            ledgerStore.load(routeId: entry.id).map { (entry.id, $0) }
        }, uniquingKeysWith: { first, _ in first })
    }
}
