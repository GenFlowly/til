import XCTest

final class SettingsUITests: TILUITestCase {
    private func openSettings() {
        tab("Calendar").tap()
        app.buttons["calendar.settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    /// E12
    func testAppearanceIsRememberedAndTimeboxReachesTheFlow() {
        launch(seed: "partial")
        openSettings()
        screenshot("E12-settings")
        XCTAssertTrue(app.buttons["System"].isSelected, "System by default")
        app.buttons["Dark"].tap()
        waitFor(app.buttons["Dark"], "isSelected == true")
        screenshot("E12-settings-dark")

        XCTAssertEqual(app.buttons["settings.timebox"].value as? String, "3 min", "3 min by default")
        // Not the default, so the flow can only show it if the choice reached it.
        app.buttons["settings.timebox"].tap()
        app.buttons["10 min"].tap()
        waitFor(app.buttons["settings.timebox"], "value CONTAINS '10 min'")
        XCTAssertTrue(app.buttons["settings.export"].exists, "there is something to export")
        app.buttons["settings.done"].tap()

        tab("Today").tap()
        app.buttons["today.write"].tap()
        waitFor(element("flow.timer"), "value == '10:00'")
        dismissSheet()

        app.terminate()
        launch(reset: false)
        openSettings()
        XCTAssertTrue(app.buttons["Dark"].isSelected, "the appearance survives a relaunch")
        XCTAssertEqual(app.buttons["settings.timebox"].value as? String, "10 min", "the timebox survives a relaunch")
        app.buttons["System"].tap()
        waitFor(app.buttons["System"], "isSelected == true")
    }

    func testTimeboxOffHidesTheCountdown() {
        launch(seed: "partial")
        openSettings()
        app.buttons["settings.timebox"].tap()
        app.buttons["Off"].tap()
        app.buttons["settings.done"].tap()
        tab("Today").tap()
        app.buttons["today.write"].tap()
        waitForFocus(field("trigger"))
        XCTAssertFalse(element("flow.timer").exists)
    }

    /// E12b: the choice takes effect at once, on the open Settings sheet and on the screen behind it, and System goes
    /// back to the iPhone's own appearance, whichever it is. E12 only checked that the choice was remembered.
    func testChoosingAnAppearanceChangesTheScreenAtOnce() {
        launch(seed: "partial", autostart: false)
        openSettings()
        // Empty canvas below the last card of the sheet.
        let sheet = CGPoint(x: 24, y: app.windows.firstMatch.frame.maxY - 140)
        let iPhoneIsDark = brightness(at: sheet) < 0.3

        app.buttons["Light"].tap()
        expectBrightness(at: sheet, above: 0.6, "Light lightens the open sheet")
        app.buttons["Dark"].tap()
        expectBrightness(at: sheet, below: 0.3, "Dark darkens it")
        app.buttons["Light"].tap()
        expectBrightness(at: sheet, above: 0.6, "Light after Dark lightens it again")
        app.buttons["System"].tap()
        if iPhoneIsDark {
            expectBrightness(at: sheet, below: 0.3, "System goes back to the iPhone's dark appearance")
        } else {
            expectBrightness(at: sheet, above: 0.6, "System goes back to the iPhone's light appearance")
        }

        // The opposite of the iPhone, so the screen behind can only show it if the choice reached it.
        app.buttons[iPhoneIsDark ? "Light" : "Dark"].tap()
        app.buttons["settings.done"].tap()
        XCTAssertTrue(app.staticTexts["calendar.title"].waitForExistence(timeout: 5))
        let behind = CGPoint(x: 8, y: app.windows.firstMatch.frame.midY)
        if iPhoneIsDark {
            expectBrightness(at: behind, above: 0.6, "the screen behind is light too")
        } else {
            expectBrightness(at: behind, below: 0.3, "the screen behind is dark too")
        }
    }

    /// Perceived brightness (0 black … 1 white) of one point on screen.
    private func brightness(at point: CGPoint) -> CGFloat {
        let shot = XCUIScreen.main.screenshot().image
        guard let image = shot.cgImage else { return -1 }
        let x = Int(point.x * shot.scale), y = Int(point.y * shot.scale)
        var pixel = [UInt8](repeating: 0, count: 4)
        let drew: Bool = pixel.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            // Core Graphics counts rows from the bottom.
            context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
            return true
        }
        guard drew else { return -1 }
        return (0.299 * CGFloat(pixel[0]) + 0.587 * CGFloat(pixel[1]) + 0.114 * CGFloat(pixel[2])) / 255
    }

    private func expectBrightness(at point: CGPoint, above low: CGFloat = -1, below high: CGFloat = 2, _ message: String,
                                  file: StaticString = #filePath, line: UInt = #line) {
        var value: CGFloat = -1
        let deadline = Date().addingTimeInterval(3)
        repeat {
            value = brightness(at: point)
            if value > low && value < high { return }
            usleep(200_000)
        } while Date() < deadline
        XCTFail("\(message): brightness \(String(format: "%.2f", value))", file: file, line: line)
    }
}
