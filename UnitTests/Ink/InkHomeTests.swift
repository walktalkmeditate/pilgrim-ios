import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import Pilgrim

final class InkHomeTests: XCTestCase {
    private let utc = TimeZone(identifier: "UTC")!

    private func date(_ month: Int, _ day: Int, _ hour: Double) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar.date(from: DateComponents(year: 2026, month: month, day: day))!.addingTimeInterval(hour * 3600)
    }

    private func moment(_ month: Int, _ day: Int, _ hour: Double, _ change: (inout InkHomeNote) -> Void = { _ in }) -> InkHomeMoment {
        var note = InkHomeNote(isOn: true, latitude: 48, longitude: 0)
        change(&note)
        return InkHomeMoment(at: date(month, day, hour), note, zone: utc)
    }

    // MARK: - The day

    func testTheWalkerComesCloserAllDay() {
        let parts = (8...18).compactMap { hour -> Double? in if case .walking(let part) = moment(6, 20, Double(hour)).walker { part } else { nil } }
        XCTAssertEqual(parts.count, 11)
        XCTAssertEqual(parts, parts.sorted())
        XCTAssertGreaterThan(parts[10] - parts[0], 0.4)
    }

    func testAfterDarkTheySitByTheWater() {
        XCTAssertEqual(moment(12, 20, 21).walker, .sitting)
        XCTAssertEqual(moment(12, 20, 3).walker, .sitting)
        XCTAssertNotEqual(moment(6, 20, 20).walker, .sitting, "in summer it is still light")
    }

    func testWhereThereIsNoNightOrNoDay() {
        for hour in 0..<24 {
            XCTAssertNotEqual(moment(6, 20, Double(hour)) { $0.latitude = 80 }.walker, .sitting)
            XCTAssertEqual(moment(12, 20, Double(hour)) { $0.latitude = 80 }.walker, .sitting)
        }
    }

    func testDuringAWalkTheyAreAwayAndNeverForLong() {
        let walking = { (hours: Double) in { (note: inout InkHomeNote) in note.walkingSince = self.date(6, 20, 12 - hours) } }
        XCTAssertEqual(moment(6, 20, 12, walking(2)).walker, .away)
        XCTAssertNotEqual(moment(6, 20, 12, walking(25)).walker, .away, "the app was never told that it ended")
    }

    func testTheHourIsThePhonesAfterAJourney() {
        XCTAssertGreaterThan(moment(6, 20, 12) { $0.longitude = 170 }.sun, 30)
        XCTAssertGreaterThan(moment(6, 20, 12) { ($0.latitude, $0.longitude) = (nil, nil) }.sun, 30)
    }

    func testTheMoonIsTonightsAndLitFromTheOtherSideInTheSouth() {
        let north = moment(6, 20, 22), south = moment(6, 20, 22) { $0.isSouthern = true }
        XCTAssertEqual(north.lit, LunarPhase.current(date: date(6, 20, 22)).illumination, accuracy: 0.001)
        XCTAssertNotEqual(north.isRightSide, south.isRightSide)
    }

    func testALanternIsThereOnlyOnItsDay() {
        let walk = UUID()
        XCTAssertEqual(moment(6, 20, 12) { $0.lanterns = ["06-20": walk] }.lantern, walk)
        XCTAssertNil(moment(6, 21, 12) { $0.lanterns = ["06-20": walk] }.lantern)
    }

    /// The moon was full on 31 May 2026.
    func testTheMoonIsOnTheWaterOnlyOnNightsWhenItIsFull() {
        XCTAssertTrue(moment(5, 31, 23).isMoonOnWater)
        XCTAssertFalse(moment(5, 31, 12).isMoonOnWater, "not by day")
        XCTAssertFalse(moment(6, 14, 23).isMoonOnWater, "nor without a moon")
    }

    /// The whole of it, or it would shine on the shore.
    func testTheMoonLiesInsideTheLakeInEverySize() throws {
        let walk = EmakiBook.painted(EmakiWalks.walk(date(6, 1, 12)) { $0.line = EmakiWalks.loop }, at: 0, sun: 12) { _ in nil }
        let land = InkHomeScene.Land(dayOfYear: 200, water: walk, mark: nil)
        for size in InkHomeSize.allCases {
            let place = try XCTUnwrap(land.mirror(in: size)), shore = CGMutablePath()
            shore.addLines(between: EmakiStage.shore(of: walk.route, x: size.lake.x, y: size.lake.y, width: size.lake.width, tilt: size.lake.tilt))
            // Its broken light reaches 2.5 times as far down as it is wide to one side.
            for (x, y) in [(-1.0, 0.0), (1, 0), (0, -0.62), (0, 2.5), (-0.7, 2.5), (0.7, 2.5)] {
                XCTAssertTrue(shore.contains(CGPoint(x: place[0] + x * place[2], y: place[1] + y * place[2])), "\(size)")
            }
            XCTAssertGreaterThan(place[2], size.lake.width * 0.04, "and large enough to be seen")
        }
    }

    // MARK: - The lights

    func testTheClosestLightThatIsPainted() {
        XCTAssertEqual(InkHomeLight.closest(to: 60), .noon)
        XCTAssertEqual(InkHomeLight.closest(to: -50), .night)
        XCTAssertEqual(InkHomeLight.closest(to: -2), .dusk)
        XCTAssertEqual(InkHomeLight.closest(to: -2, of: [.night, .day]), .day)
        XCTAssertNil(InkHomeLight.closest(to: 3, of: []))
    }

    // MARK: - The composition

    func testNothingLeavesThePicture() {
        for size in InkHomeSize.allCases {
            for part in stride(from: 0.1, through: 0.8, by: 0.05) {
                let walker = size.walker(at: part)
                XCTAssertTrue((80...920).contains(walker.x))
                XCTAssertLessThan(walker.y, size.tall, "\(size) \(part)")
                XCTAssertGreaterThan(walker.y - walker.height, 0)
            }
            XCTAssertLessThan(size.seat.y, size.tall)
            XCTAssertLessThan(size.lake.x + size.lake.width / 2, 1000)
            XCTAssertGreaterThan(size.moon.y - size.moon.radius, 0)
        }
    }

    // MARK: - The folder between the app and the widget

    private func shelf() -> InkHomeShelf {
        let folder = URL.temporaryDirectory.appending(path: "home-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return InkHomeShelf(folder: folder)
    }

    func testANoteComesBackAsItWasLeft() {
        let shelf = shelf()
        XCTAssertFalse(shelf.note.isOn, "off until the app says otherwise")
        shelf.note = InkHomeNote(isOn: true, latitude: 48, longitude: 2, land: "a", walkingSince: Date(timeIntervalSince1970: 5), lanterns: ["01-02": UUID()])
        XCTAssertEqual(InkHomeShelf(folder: shelf.folder).note, shelf.note)
        shelf.rings += 1
        shelf.rings += 1
        XCTAssertEqual(shelf.rings, 2)
    }

    /// After an update the widget is drawn before the app is opened, from what the version before has left.
    func testANoteFromAnotherVersionIsRead() throws {
        let shelf = shelf(), url = try XCTUnwrap(shelf.folder).appending(path: "note.json")
        try shelf.keep(Data(#"{"isOn":true,"land":"abc","isSouthern":true}"#.utf8), at: url)
        XCTAssertEqual(shelf.note, InkHomeNote(isOn: true, isSouthern: true, land: "abc"))
        try shelf.keep(Data(#"{"isOn":true,"land":"abc","mirrors":3,"later":[1]}"#.utf8), at: url)
        XCTAssertEqual(shelf.note, InkHomeNote(isOn: true, land: "abc"))
    }

    /// Until the phone has been unlocked once after a start, nothing in the folder can be read.
    func testANoteThatCannotBeReadYetIsAskedForAgain() throws {
        let shelf = shelf()
        XCTAssertFalse(shelf.isLocked, "there is none")
        shelf.note.isOn = true
        XCTAssertFalse(shelf.isLocked)
        let path = try XCTUnwrap(shelf.folder).appending(path: "note.json").path
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: path)
        XCTAssertTrue(shelf.isLocked)
    }

    // MARK: - The land that comes with the app

    /// The widget's own folder inside of the app.
    private func plain() throws -> InkHomeShelf {
        InkHomeShelf(folder: try XCTUnwrap(Bundle.main.builtInPlugInsURL).appending(path: "PilgrimWidgetExtension.appex"), isFlat: true)
    }

    func testThereIsAlwaysALandToShow() throws {
        let plain = try plain(), land = plain.note.land
        XCTAssertFalse(land.isEmpty)
        for size in InkHomeSize.allCases {
            XCTAssertNotNil(plain.note.mirrors[size.rawValue])
            for paper in ["light", "dark"] {
                XCTAssertTrue(plain.lights(size, paper, land: land).isSuperset(of: [.night, .day]), "\(size) \(paper)")
            }
        }
        for paper in ["light", "dark"] {
            for isNight in [false, true] {
                for figure in [InkHomeShelf.Figure.standing, .sitting] {
                    XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(plain.figure(figure, paper, isNight: isNight)).path))
                }
            }
        }
        for url in [plain.moon, plain.mirror] { XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(url).path)) }
    }

    func testThePlainLandIsShownUntilTheirOwnIsThere() throws {
        let shelf = shelf(), plain = try plain()
        shelf.note = InkHomeNote(latitude: 48, longitude: 2, isSouthern: true, lanterns: ["06-20": UUID()])
        let off = InkHomeShown(.medium, shelf.note, own: shelf, plain: plain)
        XCTAssertTrue(off.shelf === plain)
        XCTAssertEqual(off.note.land, plain.note.land)
        XCTAssertEqual([off.note.latitude, off.note.longitude], [48, 2], "but by their own sun")
        XCTAssertTrue(off.note.isSouthern)
        XCTAssertTrue(off.note.lanterns.isEmpty, "and none of their walks is on it")

        (shelf.note.isOn, shelf.note.land) = (true, "abc")
        XCTAssertTrue(InkHomeShown(.medium, shelf.note, own: shelf, plain: plain).shelf === plain, "not painted yet")
        try shelf.keep(Data([1]), at: shelf.picture(.medium, "light", .day, land: "abc"))
        XCTAssertTrue(InkHomeShown(.medium, shelf.note, own: shelf, plain: plain).shelf === plain, "nor for a phone in the dark")
        try shelf.keep(Data([1]), at: shelf.picture(.medium, "dark", .day, land: "abc"))
        XCTAssertTrue(InkHomeShown(.medium, shelf.note, own: shelf, plain: plain).shelf === shelf)
        XCTAssertTrue(InkHomeShown(.small, shelf.note, own: shelf, plain: plain).shelf === plain)
    }

    func testThePlainLandHasTheThemeOfTheAppWhileInkIsOn() throws {
        let shelf = shelf(), plain = try plain()
        var note = InkHomeNote(isOn: true, paper: "constellation", darkPaper: "constellation")
        XCTAssertEqual(InkHomeShown(.small, note, own: shelf, plain: plain).note.paper, "dark")
        note.isOn = false
        XCTAssertEqual(InkHomeShown(.small, note, own: shelf, plain: plain).note.paper, "light", "that of the phone")
    }

    /// Paints what is in `PilgrimWidget/Plain`, for when the brush changes:
    /// `TEST_RUNNER_INK_PLAIN=/some/folder xcodebuild test -only-testing:UnitTests/InkHomeTests/testPaintThePlainLand …`
    func testPaintThePlainLand() throws {
        guard let path = ProcessInfo.processInfo.environment["INK_PLAIN"] else { throw XCTSkip("only when the brush has changed") }
        let folder = URL(filePath: path), shelf = InkHomeShelf(folder: folder, isFlat: true)
        let shore = (0...200).map { step in
            let turn = Double(step) / 200 * 2 * .pi, far = 1 + 0.13 * sin(turn * 2 + 0.7) + 0.1 * sin(turn * 3 + 2) + 0.045 * sin(turn * 7 + 1)
            return [0.5 + 0.46 * cos(turn) * far, 0.5 + 0.42 * sin(turn) * far]
        }
        var walk = EmakiBook.painted(EmakiWalks.walk(date(6, 1, 12)) { $0.line = EmakiWalks.loop }, at: 0, sun: 12) { _ in nil }
        walk.route = shore
        let land = InkHomeScene.Land(dayOfYear: 285, water: walk, mark: .init(trace: InkTrace(kind: .redTree), seed: 1234))
        func keep(_ image: CGImage?, _ type: UTType, at url: URL?) throws {
            let data = NSMutableData(), to = try XCTUnwrap(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(to, try XCTUnwrap(image), [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
            XCTAssertTrue(CGImageDestinationFinalize(to))
            try shelf.keep(data as Data, at: url)
        }
        for paper in [InkPaper.light, .dark] {
            for size in InkHomeSize.allCases {
                // On dark paper one hour looks much like another.
                for light in paper == .light ? [InkHomeLight.night, .dusk, .day] : [.night, .day] {
                    try keep(InkPainter.paint(InkHomeScene(land: land, size: size, paper: paper, light: light)), .jpeg, at: shelf.picture(size, paper.rawValue, light, land: "plain"))
                }
            }
            for isNight in [false, true] {
                let walker = try XCTUnwrap(InkWalker.paint(on: paper, isNight: isNight))
                try keep(walker.first, .png, at: shelf.figure(.standing, paper.rawValue, isNight: isNight))
                try keep(walker.last, .png, at: shelf.figure(.sitting, paper.rawValue, isNight: isNight))
            }
        }
        try keep(InkPainter.wholeMoon(), .png, at: shelf.moon)
        try keep(InkPainter.reflection(), .png, at: shelf.mirror)
        var note = InkHomeNote(isOn: true, land: "plain", hasWater: true)
        note.mirrors = Dictionary(uniqueKeysWithValues: InkHomeSize.allCases.compactMap { size in land.mirror(in: size).map { (size.rawValue, $0) } })
        shelf.note = note
    }

    func testAWalkThatIsForgottenLeavesNoPictureAndNoPlace() throws {
        let shelf = shelf()
        shelf.note = InkHomeNote(isOn: true, latitude: 48, longitude: 2, land: "a", lanterns: ["01-02": UUID()])
        try shelf.keep(Data([1]), at: shelf.picture(.small, "light", .day, land: "a"))
        XCTAssertEqual(shelf.lights(.small, "light", land: "a"), [.day])
        shelf.forget()
        XCTAssertTrue(shelf.names.isEmpty)
        XCTAssertEqual(shelf.note, InkHomeNote(isOn: true))
    }

    func testAnotherLandTakesThePlaceOfTheOneBefore() throws {
        let shelf = shelf()
        for land in ["a", "b"] { try shelf.keep(Data([1]), at: shelf.picture(.large, "dark", .noon, land: land)) }
        shelf.tidy(keeping: "b")
        XCTAssertEqual(shelf.names, ["b_large_dark_noon.jpg"])
    }

    /// The pictures hold the shapes of routes, and stay on this phone.
    func testNothingOfItGoesIntoABackup() throws {
        let shelf = shelf()
        try shelf.keep(Data([1]), at: shelf.picture(.small, "light", .day, land: "a"))
        XCTAssertEqual(try shelf.folder?.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testWithoutAFolderNothingBreaks() throws {
        let shelf = InkHomeShelf(folder: nil)
        shelf.note = InkHomeNote(isOn: true)
        shelf.rings += 1
        shelf.forget()
        XCTAssertFalse(shelf.note.isOn)
    }

    func testTheWidgetsAddressIsNoStageLink() {
        XCTAssertTrue(InkHomeLink.isPath(InkHomeLink.path))
        XCTAssertFalse(InkHomeLink.isPath(URL(string: "https://honor.pilgrimapp.org/a/b")!))
        XCTAssertNil(HonorLink.parse(InkHomeLink.path))
    }

    func testALanternThatWasTouchedWaitsForTheApp() {
        let shelf = shelf(), walk = UUID()
        XCTAssertNil(shelf.wished)
        shelf.wished = walk
        XCTAssertEqual(InkHomeShelf(folder: shelf.folder).wished, walk)
        shelf.forget()
        XCTAssertNil(shelf.wished, "it may be the walk that is gone")
    }
}
