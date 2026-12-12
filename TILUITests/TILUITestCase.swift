import XCTest

/// Launches the real app on its own database with a frozen clock (Friday 11 December 2026, 8:30 pm Los Angeles).
@MainActor
class TILUITestCase: XCTestCase {
    var app: XCUIApplication!
    /// XCTest makes a fresh instance per test, so every test gets its own database.
    let databaseName = "uitest-\(UUID().uuidString).sqlite"

    func launch(seed: String? = nil, appearance: String? = nil, reset: Bool = true, extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        var arguments = ["-til-db", databaseName, "-til-now", "2026-12-11T20:30:00-08:00", "-til-timezone", "America/Los_Angeles",
                         "-AppleLocale", "en_US", "-AppleLanguages", "(en)"]
        if reset { arguments.append("-til-reset") }
        if let seed { arguments += ["-til-seed", seed] }
        if let appearance { arguments += ["-til-appearance", appearance] }
        app.launchArguments = arguments + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["today.title"].waitForExistence(timeout: 15), "Today should appear after launch")
    }

    // MARK: Elements

    func element(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }
    func row(_ prompt: String) -> XCUIElement { app.buttons["today.prompt.\(prompt)"] }
    func bullet(_ prompt: String, _ index: Int) -> XCUIElement { app.textViews["editor.\(prompt).\(index)"] }
    var saveButton: XCUIElement { app.buttons["editor.save"] }
    var nextButton: XCUIElement { app.buttons["editor.next"] }

    func tab(_ name: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[name]
        return inBar.exists ? inBar : app.buttons[name].firstMatch
    }

    // MARK: Waiting

    @discardableResult
    func waitFor(_ element: XCUIElement, _ predicate: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: element)
        let ok = XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
        if !ok { XCTFail("\(element) never matched \(predicate)", file: file, line: line) }
        return ok
    }

    func waitForFocus(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) missing", file: file, line: line)
        waitFor(element, "hasKeyboardFocus == true", file: file, line: line)
    }

    func progress(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element("today.progress"), "value == '\(text) complete'", file: file, line: line)
    }

    // MARK: Actions

    /// Opens the editor from a Today row and types `lines` as bullets (Return between them).
    func write(_ prompt: String, _ lines: [String]) {
        row(prompt).tap()
        waitForFocus(bullet(prompt, 0))
        app.typeText(lines.joined(separator: "\n"))
    }

    func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Apple's accessibility audit on the current screen (contrast, hit targets, labels, Dynamic Type, clipping, traits).
    func audit(_ screen: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let found = IssueLog()
        let tabBarFrame = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame : .zero
        let navBarFrame = app.navigationBars.firstMatch.exists ? app.navigationBars.firstMatch.frame : .zero
        // iOS 26 fades scrolling content for about 44 pt beyond each bar (the scroll edge effect).
        let tabBarFade = tabBarFrame == .zero ? .zero : tabBarFrame.insetBy(dx: 0, dy: -44)
        let navBarFade = navBarFrame == .zero ? .zero : CGRect(x: navBarFrame.minX, y: navBarFrame.minY, width: navBarFrame.width, height: navBarFrame.height + 44)
        try app.performAccessibilityAudit { issue in
            let frame = issue.element?.frame ?? .zero
            // System-owned findings, set aside on purpose:
            // 1. iOS 26 scrolls content under the translucent tab and navigation bars; text there can always be
            //    scrolled into full view, so a contrast reading taken through the glass is not a defect.
            if issue.auditType == .contrast, frame.intersects(tabBarFade) || frame.intersects(navBarFade) { return true }
            // 2. System toolbar buttons (Cancel, Save) keep a fixed size and use the Large Content Viewer instead.
            if issue.auditType == .dynamicType, navBarFrame.contains(frame) { return true }
            // 3. The system keyboard's own prediction bar.
            if issue.detailedDescription.contains("TUIPrediction") || issue.detailedDescription.contains("UIKeyboard") { return true }
            let what = issue.element.map { "\($0.elementType.rawValue) '\($0.identifier)' '\($0.label)' \($0.frame)" } ?? "no element"
            found.append("\(issue.auditType.rawValue): \(issue.compactDescription) | \(issue.detailedDescription) — \(what)")
            return true
        }
        let issues = found.items
        if !issues.isEmpty { XCTFail("\(screen) accessibility issues:\n" + issues.joined(separator: "\n"), file: file, line: line) }
    }
}

/// Collects audit findings from the audit's callback.
final class IssueLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func append(_ item: String) { lock.withLock { storage.append(item) } }
    var items: [String] { lock.withLock { storage } }
}
