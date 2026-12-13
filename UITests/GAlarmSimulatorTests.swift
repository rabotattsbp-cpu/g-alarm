import XCTest

/// Native UI, actual app container and archive; no mocked AlarmKit or test-only
/// production branches. Only disabled records are saved; never confirm a signal.
final class GAlarmSimulatorTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // The editor is a sheet above a scrolling home screen. Never drive the
    // background scroll view while the editor is presented.
    private func scrollArea(in app: XCUIApplication) -> XCUIElement {
        if app.buttons["g.editor.close"].exists {
            return app.scrollViews["g.editor.scroll"]
        }
        let scroll = app.scrollViews.firstMatch
        return scroll.exists ? scroll : app
    }

    private func drag(_ area: XCUIElement, in app: XCUIApplication, upward: Bool) {
        // Snapshot the actual visible viewport. Anchor the real touch gesture to
        // the application instead of repeatedly resolving the moving scroll element.
        // CI 49013221496 timed out synthesizing the old element-relative event.
        let screen = app.frame
        let viewport = area.frame.intersection(screen).insetBy(dx: 5, dy: 8)
        guard !viewport.isNull, viewport.width > 20, viewport.height > 40 else {
            capture("scroll-viewport-unavailable")
            XCTFail("No valid visible scroll viewport")
            return
        }
        let x = viewport.minX + viewport.width * 0.94
        let y0 = viewport.minY + viewport.height * (upward ? 0.78 : 0.32)
        let y1 = viewport.minY + viewport.height * (upward ? 0.32 : 0.78)
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let start = origin.withOffset(CGVector(dx: x - screen.minX, dy: y0 - screen.minY))
        let end = origin.withOffset(CGVector(dx: x - screen.minX, dy: y1 - screen.minY))
        print("G SIMULATOR scroll gesture: viewport=\(viewport) direction=\(upward ? "up" : "down")")
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    @discardableResult
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, upward: Bool = true,
                        file: StaticString = #filePath, line: UInt = #line) -> Bool {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return true }
            let area = scrollArea(in: app)
            guard area.exists else { break }
            drag(area, in: app, upward: upward)
        }
        let visible = element.exists && element.isHittable
        XCTAssertTrue(visible, "Control not reachable: \(element.debugDescription)", file: file, line: line)
        return visible
    }

    private func row(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "g.home.alarm.")).firstMatch
    }

    private func waitGone(_ element: XCUIElement) {
        let predicate = NSPredicate(format: "exists == false")
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 12), .completed)
    }

    private func openEditor(_ app: XCUIApplication, existing: Bool) {
        let button = existing ? row(app) : app.buttons["g.home.add"]
        guard reveal(button, in: app) else { return }
        button.tap()
        XCTAssertTrue(app.buttons["g.editor.close"].waitForExistence(timeout: 10))
    }

    private func setName(_ text: String, app: XCUIApplication) {
        let field = app.textFields["g.editor.name"]
        guard reveal(field, in: app, upward: false) else { return }
        XCTAssertTrue(field.isEnabled)
        // A partially clipped field can be hittable before its center is visible.
        // Confirm the actual tap is in the editor viewport and the keyboard opens.
        let area = scrollArea(in: app)
        for _ in 0..<8 {
            let frame = field.frame
            if area.frame.intersection(app.frame).insetBy(dx: 5, dy: 8).contains(CGPoint(x: frame.midX, y: frame.midY)) { break }
            drag(area, in: app, upward: frame.midY >= area.frame.midY)
        }
        let frame = field.frame
        XCTAssertTrue(area.frame.intersection(app.frame).insetBy(dx: 5, dy: 8).contains(CGPoint(x: frame.midX, y: frame.midY)))
        let current = field.value as? String
        XCTAssertNotNil(current)
        // Tap the actual text input, not a trailing padded coordinate.
        field.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "Name field did not acquire software keyboard")
        let clear = app.buttons["g.editor.name.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 10), "Name field did not retain editing focus")
        XCTAssertTrue(clear.isHittable && clear.isEnabled)
        clear.tap()
        // The real user-facing clear action must invalidate an empty draft.
        // Never set the field directly through accessibility or a test-only API.
        let saveButton = app.buttons["g.editor.save"]
        let invalid = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == false"), object: saveButton)
        XCTAssertEqual(XCTWaiter.wait(for: [invalid], timeout: 10), .completed, "An empty name must not be savable")
        XCTAssertFalse(saveButton.isEnabled)
        // The native clear control stays present but disabled while its field
        // remains the first responder. No second tap on the emptied input.
        let emptyFocused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == false"), object: clear)
        XCTAssertEqual(XCTWaiter.wait(for: [emptyFocused], timeout: 10), .completed, "Clearing must preserve native editing focus")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 10), "Keyboard lost focus after clearing")
        // Real keyboard input in bounded chunks. Observe the first character
        // before sending the remainder, so initial clear-button/layout changes
        // cannot race an entire burst of synthetic key events. No retries or
        // replacement of missing characters: an incorrect prefix fails.
        let target = text + "X"
        let first = String(target.prefix(1))
        app.typeText(first)
        let firstInserted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", first), object: field)
        if XCTWaiter.wait(for: [firstInserted], timeout: 10) != .completed {
            print("G SIMULATOR initial key: expected=\(first) actual=\(String(describing: field.value)) keyboard=\(keyboard.exists)")
            capture("name-first-key-failed")
            XCTFail("First real keyboard character missing")
            return
        }
        XCTAssertTrue(clear.isEnabled, "First character must enable the clear action")
        app.typeText(String(target.dropFirst()))
        let inserted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text + "X"), object: field)
        if XCTWaiter.wait(for: [inserted], timeout: 10) != .completed {
            print("G SIMULATOR name insertion: expected=\(text)X actual=\(String(describing: field.value)) keyboard=\(keyboard.exists) clear=\(clear.exists)")
            capture("name-insertion-failed")
            XCTFail("Real keyboard insertion did not reach the focused field")
            return
        }
        XCTAssertTrue(clear.isEnabled, "Typed name must enable the clear action")
        app.typeText(XCUIKeyboardKey.delete.rawValue)
        let edited = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", text), object: field)
        if XCTWaiter.wait(for: [edited], timeout: 10) != .completed {
            capture("name-deletion-failed")
            XCTFail("Real keyboard deletion did not produce the expected name")
            return
        }
        XCTAssertEqual(field.value as? String, text, "Real keyboard edit must produce the exact requested name")
        XCTAssertTrue(saveButton.isEnabled, "Valid name must permit saving the disabled draft")
    }

    // SwiftUI can expose the whole labeled row as a Switch. Tap the actual
    // trailing control rather than the row center, and observe the resulting
    // accessibility value. No repeated taps or bypass of the assertion.
    private func setSwitch(_ element: XCUIElement, to expected: String,
                           in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(["0", "1"].contains(expected), file: file, line: line)
        var target: CGVector?
        // isHittable alone allows partially exposed rows; require the actual
        // trailing switch coordinate to be inside the active viewport.
        for attempt in 0...8 {
            let area = scrollArea(in: app)
            guard area.exists else { break }
            let viewport = area.frame.intersection(app.frame).insetBy(dx: 5, dy: 8)
            guard !viewport.isNull, viewport.width > 0, viewport.height > 0 else { break }
            var upward = true
            if element.exists {
                let frame = element.frame
                if frame.width > 0 && frame.height > 0 {
                    let dx = frame.width > 70 ? 1 - 25 / frame.width : 0.5
                    let hit = CGPoint(x: frame.minX + frame.width * dx, y: frame.midY)
                    print("G SIMULATOR switch geometry: attempt=\(attempt) id=\(element.identifier) frame=\(frame) viewport=\(viewport) hit=\(hit)")
                    if element.isHittable && viewport.contains(hit) {
                        target = CGVector(dx: dx, dy: 0.5)
                        break
                    }
                    upward = hit.y >= viewport.midY
                }
            }
            if attempt < 8 { drag(area, in: app, upward: upward) }
        }
        guard let target else {
            capture("switch-not-visible")
            XCTFail("Switch target not reachable in active scroll viewport: \(element.debugDescription)", file: file, line: line)
            return
        }
        XCTAssertTrue(element.isEnabled, file: file, line: line)
        XCTAssertEqual(element.value as? String, expected == "1" ? "0" : "1",
                       "Unexpected starting switch state", file: file, line: line)
        let frame = element.frame
        XCTAssertTrue(frame.width > 0 && frame.height > 0, file: file, line: line)
        let hit = CGPoint(x: frame.minX + frame.width * target.dx, y: frame.midY)
        let area = scrollArea(in: app)
        XCTAssertTrue(area.exists, file: file, line: line)
        XCTAssertTrue(app.frame.contains(hit), "Switch target outside screen", file: file, line: line)
        XCTAssertTrue(area.frame.intersection(app.frame).insetBy(dx: 5, dy: 8).contains(hit),
                      "Switch target moved outside active viewport", file: file, line: line)
        if element.identifier == "g.editor.lock" && expected == "1" { capture("11-protection-before") }
        element.coordinate(withNormalizedOffset: target).tap()
        let observation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", expected), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [observation], timeout: 10), .completed,
                       "Switch did not change after a single tap", file: file, line: line)
        XCTAssertEqual(element.value as? String, expected, file: file, line: line)
        if element.identifier == "g.editor.lock" && expected == "1" { capture("12-protection-after") }
    }

    private func save(_ app: XCUIApplication) {
        // Recheck immediately before every save; never schedule an enabled alarm.
        XCTAssertEqual(app.switches["g.editor.enabled"].value as? String, "0")
        let button = app.buttons["g.editor.save"]
        XCTAssertTrue(button.exists && button.isEnabled)
        // Keep the actual save tap, including the case with keyboard visible.
        button.tap()
        let close = app.buttons["g.editor.close"]
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: close)
        let result = XCTWaiter.wait(for: [dismissed], timeout: 12)
        if result != .completed {
            let alert = app.alerts.firstMatch
            print("G SIMULATOR save dismissal: editor=\(close.exists) saveEnabled=\(button.isEnabled) saveState=\(String(describing: button.value)) keyboard=\(app.keyboards.firstMatch.exists) alert=\(alert.exists)")
            if alert.exists { print("G SIMULATOR save alert: \(alert.debugDescription)") }
            capture("save-dismissal-failed")
        }
        XCTAssertEqual(result, .completed, "Save must close the actual editor")
    }

    func testDisabledAlarmCreateEditRestartAndDelete() throws {
        // This is a multi-journey persistence test, not a latency benchmark.
        // CI 48733630775 hit the 300s XCTest watchdog while the UI was still
        // making progress (delete verified at 330s). Keep a bounded per-case
        // allowance below the existing 600s maximum; all action deadlines,
        // real process restarts, disabled-state assertions and evidence remain.
        executionTimeAllowance = 480
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["G Alarm"].waitForExistence(timeout: 15))
        XCTAssertFalse(row(app).exists, "Fresh simulator must have no alarms")
        capture("01-home-before")

        openEditor(app, existing: false)
        capture("02-editor-before")
        let repeatButton = app.buttons["Будни"]
        guard reveal(repeatButton, in: app) else { return }
        repeatButton.tap()
        XCTAssertTrue(repeatButton.isSelected)
        let enabled = app.switches["g.editor.enabled"]
        guard reveal(enabled, in: app) else { return }
        XCTAssertEqual(enabled.value as? String, "1")
        setSwitch(enabled, to: "0", in: app)
        XCTAssertEqual(enabled.value as? String, "0", "Never schedule a real alarm from this test")
        setName("G Simulator A", app: app)
        save(app)
        guard reveal(row(app), in: app) else { return }
        capture("03-home-created")

        openEditor(app, existing: true)
        let field = app.textFields["g.editor.name"]
        guard reveal(field, in: app) else { return }
        XCTAssertEqual(field.value as? String, "G Simulator A")
        let weekdays = app.buttons["Будни"]
        guard reveal(weekdays, in: app) else { return }
        XCTAssertTrue(weekdays.isSelected)
        let lock = app.switches["g.editor.lock"]
        guard reveal(lock, in: app) else { return }
        XCTAssertEqual(app.switches["g.editor.enabled"].value as? String, "0")
        XCTAssertEqual(lock.value as? String, "0")
        setSwitch(lock, to: "1", in: app)
        XCTAssertEqual(lock.value as? String, "1")
        XCTAssertFalse(app.buttons["g.editor.delete"].isEnabled)
        setName("G Simulator B", app: app)
        save(app)

        app.terminate()
        XCTAssertEqual(app.state, .notRunning, "The original app process must be terminated before relaunch")
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "The application must actually return to the foreground")
        XCTAssertTrue(app.navigationBars["G Alarm"].waitForExistence(timeout: 15))
        openEditor(app, existing: true)
        guard reveal(field, in: app) else { return }
        XCTAssertEqual(field.value as? String, "G Simulator B")
        guard reveal(weekdays, in: app) else { return }
        XCTAssertTrue(weekdays.isSelected)
        guard reveal(lock, in: app) else { return }
        XCTAssertEqual(lock.value as? String, "1")
        XCTAssertEqual(app.switches["g.editor.enabled"].value as? String, "0")
        XCTAssertFalse(app.buttons["g.editor.delete"].isEnabled)
        capture("04-editor-after-restart-locked")
        setSwitch(lock, to: "0", in: app)
        XCTAssertEqual(lock.value as? String, "0")
        // The original record is protected until a separate save succeeds.
        XCTAssertFalse(app.buttons["g.editor.delete"].isEnabled)
        save(app)
        openEditor(app, existing: true)
        let delete = app.buttons["g.editor.delete"]
        XCTAssertTrue(delete.exists && delete.isEnabled)
        delete.tap()
        waitGone(app.buttons["g.editor.close"])
        guard reveal(app.staticTexts["Нет будильников"], in: app) else { return }
        XCTAssertFalse(row(app).exists)
        capture("05-home-after-delete")
        app.terminate()
        XCTAssertEqual(app.state, .notRunning, "The original app process must be terminated before relaunch")
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "The application must actually return to the foreground")
        guard reveal(app.staticTexts["Нет будильников"], in: app) else { return }
        XCTAssertFalse(row(app).exists)
    }

    func testReadOnlyNavigationAndSettingsPersistence() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.navigationBars["G Alarm"].waitForExistence(timeout: 15))
        for (buttonName, title, screenshot) in [
            ("Диагностика", "Диагностика", "06-diagnostics"),
            ("G Sleep", "G Sleep", "07-sleep"),
            ("Команда G", "Команда G", "08-command")
        ] {
            let button = app.buttons[buttonName]
            guard reveal(button, in: app) else { return }
            XCTAssertTrue(button.isEnabled)
            button.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10))
            capture(screenshot)
            if title == "Диагностика" {
                XCTAssertTrue(app.staticTexts["Результат устарел. Проверьте заново."].waitForExistence(timeout: 12))
                capture("09-diagnostics-expired")
            }
            // No calendar, microphone, AI or system alarm permission requests.
            app.buttons["Закрыть"].tap()
            XCTAssertTrue(app.navigationBars["G Alarm"].waitForExistence(timeout: 10))
        }

        let settings = app.buttons["Настройки"]
        guard reveal(settings, in: app) else { return }
        settings.tap()
        XCTAssertTrue(app.navigationBars["Настройки G"].waitForExistence(timeout: 10))
        let toggle = app.switches["g.settings.haptics"]
        guard reveal(toggle, in: app) else { return }
        let initial = try XCTUnwrap(toggle.value as? String)
        XCTAssertTrue(["0", "1"].contains(initial))
        let changed = initial == "1" ? "0" : "1"
        setSwitch(toggle, to: changed, in: app)
        XCTAssertEqual(toggle.value as? String, changed)
        capture("10-settings")
        app.buttons["Закрыть"].tap()
        app.terminate()
        XCTAssertEqual(app.state, .notRunning, "The original app process must be terminated before relaunch")
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15), "The application must actually return to the foreground")
        guard reveal(settings, in: app) else { return }
        settings.tap()
        XCTAssertTrue(app.navigationBars["Настройки G"].waitForExistence(timeout: 10))
        guard reveal(toggle, in: app) else { return }
        XCTAssertEqual(toggle.value as? String, changed)
        setSwitch(toggle, to: initial, in: app)
        XCTAssertEqual(toggle.value as? String, initial)
        app.buttons["Закрыть"].tap()
    }
}
