import UIKit
import XCTest
@testable import Pilgrim

final class SealCacheTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func image() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }
    }

    func testSealsSavedBeforeTheWritingWasFixed_areForgotten() throws {
        let old = directory.appendingPathComponent("SealCache")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try Data([1]).write(to: old.appendingPathComponent("seal"))

        _ = SealCache(directory: directory)

        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
    }

    func testASavedSeal_survivesTheNextLaunch() {
        let first = SealCache(directory: directory)
        first.store(seal: image(), for: "walk")
        XCTAssertNotNil(first.seal(for: "walk"))

        XCTAssertNotNil(SealCache(directory: directory).seal(for: "walk"))
    }
}
