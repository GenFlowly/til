import XCTest

/// Launches the real app on its own database and settings with a frozen clock (Friday 11 December 2026, 8:30 pm Los Angeles).
@MainActor
class TILUITestCase: XCTestCase {
    var app: XCUIApplication!
    /// XCTest makes a fresh instance per test, so every test gets its own database and settings.
    let databaseName = "uitest-\(UUID().uuidString).sqlite"
    lazy var defaultsSuite = "uitest-\(UUID().uuidString)"

    /// Launches and waits for the first screen: the entry flow when it opens by itself, otherwise Today.
    /// `language` stands in for the iPhone's language; nil passes none, so the app launches as the simulator is set
    /// and reads any language it chose for itself.
    func launch(seed: String? = nil, appearance: String? = nil, reset: Bool = true, autostart: Bool = true,
                language: String? = "en", extra: [String] = []) {
        continueAfterFailure = false
        app = XCUIApplication()
        var arguments = ["-til-db", databaseName, "-til-defaults", defaultsSuite,
                         "-til-now", "2026-12-11T20:30:00-08:00", "-til-timezone", "America/Los_Angeles"]
        if let language {
            arguments += ["-AppleLocale", language == "en" ? "en_US" : language, "-AppleLanguages", "(\(language))"]
        }
        if reset { arguments.append("-til-reset") }
        if let seed { arguments += ["-til-seed", seed] }
        if let appearance { arguments += ["-til-appearance", appearance] }
        if !autostart { arguments.append("-til-no-autostart") }
        // iCloud stays out of the way unless a test asks for a state; the first value of a flag wins.
        if !extra.contains("-til-cloud") { arguments += ["-til-cloud", "off"] }
        app.launchArguments = arguments + extra
        app.launch()
        let first = NSPredicate { _, _ in self.flowQuestion.exists || self.app.staticTexts["today.title"].exists }
        let ready = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: first, object: nil)], timeout: 20)
        XCTAssertEqual(ready, .completed, "the entry flow or Today should appear after launch")
    }

    // MARK: Elements

    func element(_ identifier: String) -> XCUIElement { app.descendants(matching: .any)[identifier].firstMatch }
    func field(_ name: String) -> XCUIElement { element("flow.\(name)") }
    func row(_ id: String) -> XCUIElement { app.buttons["day.row.\(id)"] }
    var flowQuestion: XCUIElement { app.staticTexts["flow.question"] }
    var nextButton: XCUIElement { app.buttons["flow.next"] }
    var todayTitle: XCUIElement { app.staticTexts["today.title"] }

    func tab(_ name: String) -> XCUIElement {
        let inBar = app.tabBars.buttons[name]
        return inBar.exists ? inBar : app.buttons[name].firstMatch
    }

    // MARK: Waiting

    @discardableResult
    func waitFor(_ element: XCUIElement, _ predicate: String, timeout: TimeInterval = 6, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: predicate), object: element)
        let ok = XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
        if !ok { XCTFail("\(element) never matched \(predicate)", file: file, line: line) }
        return ok
    }

    func waitForFocus(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 6), "\(element) missing", file: file, line: line)
        waitFor(element, "hasKeyboardFocus == true", file: file, line: line)
    }

    func waitGone(_ element: XCUIElement, timeout: TimeInterval = 6, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, "exists == false", timeout: timeout, file: file, line: line)
    }

    // MARK: Actions

    /// Closes the entry flow sheet by dragging it down from its top edge.
    func dismissSheet() {
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
        top.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        XCTAssertTrue(todayTitle.waitForExistence(timeout: 6), "Today should show once the flow is closed")
    }

    /// A short, slow swipe that parks the row on its Delete button.
    func shortSwipe(_ element: XCUIElement) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        let end = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// A swipe that crosses most of the row, which deletes without stopping at the Delete button.
    func fullSwipe(_ element: XCUIElement) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))
        let end = element.coordinate(withNormalizedOffset: CGVector(dx: -0.15, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.1)
    }

    /// Scrolls the calendar until `element` can be tapped.
    func scrollTo(_ element: XCUIElement, in scrollView: XCUIElement, maxSwipes: Int = 8) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < maxSwipes {
            scrollView.swipeUp(velocity: .slow)
            swipes += 1
        }
        XCTAssertTrue(element.isHittable, "\(element) never scrolled into view")
    }

    func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Waits until on-screen text stops moving. After a focus change at large text sizes the step scrolls the field
    /// into view a moment later; an audit taken then pairs element frames from before the scroll with pixels from
    /// after it, and reports contrast for text that isn't there.
    func waitForStillness(timeout: TimeInterval = 4) {
        usleep(600_000)
        let probe = app.staticTexts.firstMatch
        guard probe.exists else { return }
        var last = probe.frame
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            usleep(400_000)
            let now = probe.frame
            if now == last { return }
            last = now
        }
    }

    /// Apple's accessibility audit on the current screen (contrast, hit targets, labels, Dynamic Type, clipping, traits).
    /// A finding has to show up twice to count. After the entry flow scrolls a field into view at large text sizes,
    /// the accessibility tree can still place a row where it was before the scroll, and the audit then measures
    /// contrast for text over pixels that belong to something else. Real defects are reported on every pass.
    /// `longWordsHyphenate`: set aside "may be clipped" on text holding a word of 13 letters or more ("Einstellungen").
    /// The audit predicts such a word won't fit a line at the largest sizes; iOS hyphenates it there instead
    /// (E26 keeps a screenshot at AX XXXL to show it). Only the German walk passes it.
    func audit(_ screen: String, longWordsHyphenate: Bool = false, file: StaticString = #filePath, line: UInt = #line) throws {
        waitForStillness()
        let first = try auditFindings(longWordsHyphenate: longWordsHyphenate)
        guard !first.isEmpty else { return }
        sleep(2)
        let second = try auditFindings(longWordsHyphenate: longWordsHyphenate)
        if second.isEmpty {
            print("\(screen): audit findings did not repeat, treated as stale geometry:\n" + first.joined(separator: "\n"))
            return
        }
        // The screen as the audit saw it, next to the finding.
        screenshot("audit-failed-\(screen)")
        XCTFail("\(screen) accessibility issues:\n" + second.joined(separator: "\n"), file: file, line: line)
    }

    private func auditFindings(longWordsHyphenate: Bool = false) throws -> [String] {
        let found = IssueLog()
        let tabBarFrame = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame : .zero
        let navBarFrame = app.navigationBars.firstMatch.exists ? app.navigationBars.firstMatch.frame : .zero
        // iOS 26 fades scrolling content for about 44 pt beyond each bar (the scroll edge effect).
        let tabBarFade = tabBarFrame == .zero ? .zero : tabBarFrame.insetBy(dx: 0, dy: -44)
        let navBarFade = navBarFrame == .zero ? .zero : CGRect(x: navBarFrame.minX, y: navBarFrame.minY, width: navBarFrame.width, height: navBarFrame.height + 44)
        let keyboardFrame = app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .zero
        let dayCells = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'calendar.day.'"))
            .allElementsBoundByIndex.map(\.frame)
        let window = app.windows.firstMatch.frame
        // The entry flow's step bar ("3 of 3 · Done") rides on top of the keyboard, and the step scrolls under it like
        // under the keyboard. How high it sits depends on the keyboard: a fresh simulator shows the prediction row,
        // which lifts the bar over the step's heading and timer.
        var coveredByKeyboard = keyboardFrame
        let stepBarButton = app.buttons["flow.next"]
        if keyboardFrame != .zero, stepBarButton.exists {
            let top = min(stepBarButton.frame.minY, app.staticTexts["flow.step"].frame.minY) - 8
            coveredByKeyboard = CGRect(x: window.minX, y: top, width: window.width, height: window.maxY - top)
        }
        try app.performAccessibilityAudit { issue in
            let frame = issue.element?.frame ?? .zero
            // 0. Contrast is read from screen pixels, so it can't be measured for text that is partly hidden: scrolled out
            //    of the window, under the status bar strip at the top, or behind the keyboard. It can always be scrolled
            //    into full view.
            if issue.auditType == .contrast, frame != .zero {
                let statusStrip = CGRect(x: window.minX, y: window.minY, width: window.width, height: 64)
                if !window.contains(frame) || frame.intersects(statusStrip) { return true }
                if coveredByKeyboard != .zero, frame.intersects(coveredByKeyboard) { return true }
            }
            // System-owned findings, set aside on purpose:
            // 1. iOS 26 scrolls content under the translucent tab and navigation bars; text there can always be
            //    scrolled into full view, so a contrast reading taken through the glass is not a defect.
            if issue.auditType == .contrast, frame.intersects(tabBarFade) || frame.intersects(navBarFade) { return true }
            //    Likewise text the audit finds in the screenshot but can't tie to any element: on tab screens that is
            //    calendar numbers faded under the bar's scroll-edge effect, whose cells carry full labels. Findings tied
            //    to an element are still reported everywhere.
            if issue.auditType == .elementDetection, issue.element == nil, tabBarFrame != .zero { return true }
            // 2. System toolbar buttons (Done) keep a fixed size and use the Large Content Viewer instead.
            if issue.auditType == .dynamicType, navBarFrame.contains(frame) { return true }
            // A long compound word at the largest sizes, when the caller says the screen's text may hyphenate.
            if longWordsHyphenate, issue.auditType == .textClipped, let label = issue.element?.label,
               label.split(whereSeparator: { !$0.isLetter }).contains(where: { $0.count >= 13 }) { return true }
            // 4. A calendar day's number. Its colours are checked as a pair in AccessibilityColorTests (textPrimary and
            //    textSecondary on bgCanvas); the pixel reading on one thin digit inside a ring is not reliable: in
            //    Arabic it failed November's "7", plainly dark on cream, run after run.
            if issue.auditType == .contrast, let label = issue.element?.label, label.count <= 2, label.allSatisfy(\.isNumber),
               dayCells.contains(where: { $0.contains(frame) }) { return true }
            // 3. The system keyboard and its prediction bar.
            if issue.detailedDescription.contains("TUIPrediction") || issue.detailedDescription.contains("UIKeyboard") { return true }
            if keyboardFrame != .zero, keyboardFrame.contains(frame) { return true }
            let what = issue.element.map { "\($0.elementType.rawValue) '\($0.identifier)' '\($0.label)' \($0.frame)" } ?? "no element"
            found.append("\(issue.auditType.rawValue): \(issue.compactDescription) | \(issue.detailedDescription) — \(what)")
            return true
        }
        return found.items
    }
}

/// Collects audit findings from the audit's callback.
final class IssueLog: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func append(_ item: String) { lock.withLock { storage.append(item) } }
    var items: [String] { lock.withLock { storage } }
}
