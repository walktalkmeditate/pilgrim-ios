import XCTest

class ScreenshotTestCase: XCTestCase {

    var app: XCUIApplication!
    var extraLaunchArguments: [String] = []

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += [
            "--demo-mode",
            // Force default Dynamic Type so screenshots render consistently
            // regardless of whatever accessibility text size the simulator
            // happens to be configured with.
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            // A new simulator takes its date and clock format from the Mac.
            "-AppleLocale", "en_US",
            "-AppleLanguages", "(en-US)",
            "-AppleICUForce24HourTime", "0"
        ] + extraLaunchArguments
        app.launch()
        waitForDemoData()
    }

    private func waitForDemoData() {
        handlePermissionAlerts()
        let tabBar = app.tabBars.firstMatch
        let exists = tabBar.waitForExistence(timeout: 15)
        XCTAssertTrue(exists, "App should launch to main tabs in demo mode")
    }

    func handlePermissionAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allowButton = springboard.buttons["Allow While Using App"]
        if allowButton.waitForExistence(timeout: 3) {
            allowButton.tap()
        }
    }

    /// No simulator has a step counter, and the app says so as each walk begins.
    private func dismissMissingStepCounterAlert() {
        let cancel = app.alerts.buttons["Cancel"]
        if cancel.waitForExistence(timeout: 5) {
            cancel.tap()
        }
    }

    /// Walks on in `WALK_SECONDS`, with the numbers open.
    @discardableResult
    func startWalk(prefix: String) -> Bool {
        tapTab("Path")
        Thread.sleep(forTimeInterval: 1)

        var walkButton = app.buttons["start_walk_button"]
        if !walkButton.waitForExistence(timeout: 3) {
            walkButton = app.buttons["Wander"]
        }
        if !walkButton.waitForExistence(timeout: 3) {
            walkButton = app.buttons["Begin your journey"]
        }
        guard walkButton.waitForExistence(timeout: 3), walkButton.isHittable else {
            capture("\(prefix)02_walk_start_fallback")
            return false
        }
        walkButton.tap()

        handlePermissionAlerts()
        Thread.sleep(forTimeInterval: 2)
        handlePermissionAlerts()

        let startButton = app.buttons["Start"]
        if startButton.waitForExistence(timeout: 5) {
            startButton.tap()
            dismissMissingStepCounterAlert()
            Thread.sleep(forTimeInterval: Double(ProcessInfo.processInfo.environment["WALK_SECONDS"] ?? "") ?? 8)
        }

        // The stats panel auto-minimizes when the walk enters .recording
        // state. For the showcase screenshot we want the expanded view
        // so first-time viewers see the full walk ceremony — stats,
        // intention mantra, timers, and action buttons — not the quieter
        // map-first minimized bar (which only makes sense once you know
        // what was hidden). Swipe up from near the bottom to re-expand.
        let bottomCoord = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.92))
        let topCoord = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        bottomCoord.press(forDuration: 0.1, thenDragTo: topCoord)
        Thread.sleep(forTimeInterval: 1)
        return true
    }

    func startWalkAndCapture(prefix: String) {
        guard startWalk(prefix: prefix) else { return }

        capture("\(prefix)02_active_walk")

        let meditateButton = app.buttons["Meditate"]
        if meditateButton.waitForExistence(timeout: 3) {
            meditateButton.tap()
            Thread.sleep(forTimeInterval: 3)
            capture("\(prefix)03_meditation")

            app.buttons["Done"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 3)
        }

        let endButton = app.buttons["End"].firstMatch
        if endButton.waitForExistence(timeout: 5) {
            endWalk(endButton)
            // The seal stays for two and a half seconds.
            Thread.sleep(forTimeInterval: 1)
            capture("\(prefix)08_goshuin_seal")
        }
    }

    func endWalk(_ endButton: XCUIElement) {
        // The buttons slide back in after a meditation, and a tap on a moving one is lost.
        Thread.sleep(forTimeInterval: 3)
        endButton.tap()
        let confirmEnd = app.alerts.buttons["End Walk"]
        XCTAssertTrue(confirmEnd.waitForExistence(timeout: 5), "ending a walk asks first")
        confirmEnd.tap()
    }

    func capture(_ name: String) {
        let screenshot = app.windows.firstMatch.screenshot()

        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)

        let dir = "/tmp/pilgrim-screenshots"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let path = "\(dir)/\(name).png"
        try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: path))
        print("[Screenshot] Saved: \(path)")
    }

    func tapTab(_ label: String) {
        let tab = app.tabBars.buttons[label]
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "Tab '\(label)' should exist")
        tab.tap()
        Thread.sleep(forTimeInterval: 0.5)
    }
}
