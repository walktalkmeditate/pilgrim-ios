import XCTest
@testable import Pilgrim

/// Prints the time for every case that paints. The number that matters is
/// from an optimized build on a real phone. The tests do not compile in the
/// Release configuration, so run them in Debug with
/// `SWIFT_OPTIMIZATION_LEVEL=-O SWIFT_COMPILATION_MODE=wholemodule`, after
/// copying `fixtures.json` into the app's `tmp` folder with
/// `xcrun devicectl device copy to --domain-type appDataContainer`.
final class EmakiSpeedTests: XCTestCase {
    func testPaintingTimes() throws {
        var slowest = (name: "", seconds: 0.0), painted = 0
        for name in try EmakiFixtures.names() + ["sixty lakes"] {
            try autoreleasepool {
                let composition = name == "sixty lakes" ? try sixtyLakes() : try EmakiFixtures.composition(name)
                let start = ContinuousClock.now
                guard EmakiPainter.paint(composition) != nil else { return }
                let elapsed = (ContinuousClock.now - start) / .seconds(1)
                painted += 1
                if elapsed > slowest.seconds { slowest = (name, elapsed) }
                print("EMAKI \(name) \(String(format: "%.2f", elapsed))s")
            }
        }
        print("EMAKI painted \(painted), slowest \(slowest.name) \(String(format: "%.2f", slowest.seconds))s")
        XCTAssertGreaterThan(painted, 0)
        #if !targetEnvironment(simulator)
        XCTAssertLessThan(slowest.seconds, 2)
        #endif
    }

    /// Two walks a day, each its own lake: the slowest month anyone is likely to have.
    private func sixtyLakes() throws -> EmakiComposition {
        var composition = try EmakiFixtures.composition("lakes")
        let walks = composition.month.walks
        composition.month.walks = (0..<60).map { index in
            var walk = walks[index % walks.count]
            walk.index = index
            return walk
        }
        return composition
    }
}
