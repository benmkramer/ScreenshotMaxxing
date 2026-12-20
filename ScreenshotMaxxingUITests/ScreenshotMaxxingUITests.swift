//
//  ScreenshotMaxxingUITests.swift
//  ScreenshotMaxxingUITests
//
//  Created by Ben Kramer on 5/26/26.
//

import AppKit
import XCTest

final class ScreenshotMaxxingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCaptureOptionsPanelExposesScreenshotAndRecordControls() throws {
        let app = launchApp(extraArguments: [
            "--screenshotmaxxing-ui-test-open-capture-options", "-captureOptions.selectedPane", "screenshot",
        ])

        XCTAssertTrue(app.windows["capture-options-window"].waitForExistence(timeout: 5), app.debugDescription)

        XCTAssertTrue(app.buttons["capture-options-area"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["capture-options-window"].exists)
        XCTAssertTrue(app.buttons["capture-options-fullscreen"].exists)

        app.terminate()
        let recordApp = launchApp(extraArguments: [
            "--screenshotmaxxing-ui-test-open-capture-options",
            "--screenshotmaxxing-ui-test-record-pane",
        ])

        XCTAssertTrue(recordApp.windows["capture-options-window"].waitForExistence(timeout: 5))
        XCTAssertTrue(recordApp.buttons["capture-options-record-area"].waitForExistence(timeout: 5))
        XCTAssertTrue(recordApp.buttons["capture-options-record-window"].exists)
        XCTAssertTrue(recordApp.buttons["capture-options-record-fullscreen"].exists)
        XCTAssertTrue(recordApp.switches["capture-options-record-microphone"].exists)
        XCTAssertTrue(recordApp.switches["capture-options-record-system-audio"].exists)
    }

    func testHistoryOpensThroughAppAction() throws {
        let app = launchApp(extraArguments: ["--screenshotmaxxing-ui-test-open-history"])

        XCTAssertTrue(app.windows["History - ScreenshotMaxxing"].waitForExistence(timeout: 5))
    }

    func testSettingsShowsEveryControlWithoutScrolling() throws {
        let app = launchApp(extraArguments: ["--screenshotmaxxing-ui-test-open-preferences"])

        let window = app.windows["Settings"]
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        for label in [
            "Keyboard shortcuts", "Storage", "General", "Capture area", "Capture options", "Open history",
            "Original captures", "Edited captures",
        ] {
            XCTAssertTrue(window.staticTexts[label].exists, label)
        }
        for control in ["area-shortcut", "options-shortcut", "history-shortcut", "originals-folder", "edited-folder"] {
            let button = window.buttons["preferences-\(control)"]
            XCTAssertTrue(button.isHittable, window.debugDescription)
            XCTAssertTrue(window.frame.contains(button.frame), control)
        }
        for name in ["login", "mono-audio"] {
            let toggle = window.switches["preferences-\(name)-toggle"]
            XCTAssertTrue(toggle.isHittable, window.debugDescription)
            XCTAssertTrue(window.frame.contains(toggle.frame))
        }
        let shortcut = window.buttons["preferences-history-shortcut"]
        shortcut.click()
        XCTAssertTrue(window.staticTexts["Esc to cancel, Delete to reset"].waitForExistence(timeout: 2))
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(window.staticTexts["Click a shortcut to change it"].waitForExistence(timeout: 2))
    }

    @MainActor
    private func launchEditor() throws -> (XCUIApplication, XCUIElement) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).png")
        let bitmap = try XCTUnwrap(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 1200, pixelsHigh: 680, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.bitmapData?.initialize(repeating: 255, count: bitmap.bytesPerRow * bitmap.pixelsHigh)
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }

        let app = launchApp(image: url)
        let window = app.windows.containing(.button, identifier: "editor-copy-and-trash").firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 5), app.debugDescription)
        return (app, window)
    }

    @MainActor
    func testCompactEditorKeepsActionsVisible() throws {
        let (app, window) = try launchEditor()
        let finish = window.buttons["editor-copy-and-trash"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5), window.debugDescription)
        XCTAssertEqual(window.frame.width, 640, accuracy: 1)
        let frame = finish.frame
        XCTAssertTrue(window.frame.contains(frame))
        XCTAssertTrue(finish.isHittable)
        for tool in ["select", "blur", "arrow", "pen", "highlighter", "rectangle", "text"] {
            XCTAssertTrue(window.buttons["editor-tool-\(tool)"].isHittable, tool)
        }

        app.typeKey("b", modifierFlags: [])
        let blur = window.sliders["editor-blur-slider"]
        XCTAssertTrue(blur.waitForExistence(timeout: 2))
        let canvas = window.images["Screenshot"]
        let start = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.40))
        let end = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.55))
        start.click(forDuration: 0.3, thenDragTo: end)
        let remove = window.buttons["editor-remove-annotation"]
        XCTAssertTrue(remove.waitForExistence(timeout: 2), window.debugDescription)
        app.typeKey("a", modifierFlags: [])
        XCTAssertTrue(window.sliders["editor-arrow-slider"].waitForExistence(timeout: 2))
        XCTAssertFalse(blur.exists)
        XCTAssertFalse(remove.exists)
        XCTAssertTrue(finish.isHittable)
        XCTAssertEqual(finish.frame, frame)

        let tail = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.77, dy: 0.40))
        let tip = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.63, dy: 0.62))
        tail.click(forDuration: 0.5, thenDragTo: tip)
        XCTAssertTrue(remove.waitForExistence(timeout: 3), window.debugDescription)
        XCTAssertEqual(finish.frame, frame)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertFalse(remove.exists)
        XCTAssertTrue(window.buttons["editor-undo"].isEnabled, "The blur should still be present")

    }

    @MainActor
    func testTextGrowsWhileTypingAndLeavesShortcutsAlone() throws {
        let (app, window) = try launchEditor()
        let finish = window.buttons["editor-copy-and-trash"]
        let frame = finish.frame
        let remove = window.buttons["editor-remove-annotation"]
        window.buttons["editor-tool-text"].click()
        window.images["Screenshot"].coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.35)).click()
        let text = window.textViews.firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 3))
        XCTAssertEqual(text.value as? String, "")
        let initialFrame = text.frame
        text.typeText("baphrtv")
        XCTAssertEqual(text.value as? String, "baphrtv")
        XCTAssertTrue(window.sliders["editor-text-slider"].exists)
        let autoWidth = window.buttons["editor-text-auto-width"]
        XCTAssertTrue(autoWidth.isHittable)
        text.typeText(" is a longer caption")
        XCTAssertGreaterThan(text.frame.width, initialFrame.width)
        text.typeText("\nNew line")
        XCTAssertGreaterThan(text.frame.height, initialFrame.height)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(text.waitForNonExistence(timeout: 2))
        XCTAssertTrue(remove.exists)
        app.typeKey("z", modifierFlags: .command)
        XCTAssertFalse(remove.exists)
        XCTAssertFalse(window.buttons["editor-undo"].isEnabled)
        XCTAssertEqual(finish.frame, frame)
    }

    @MainActor
    func testEmptyLabelCanBeResizedBeforeTyping() throws {
        let (app, window) = try launchEditor()
        window.buttons["editor-tool-text"].click()
        let canvas = window.images["Screenshot"]
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).click()
        let field = window.textViews["editor-inline-text"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        let initial = field.frame
        let handle = window.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: initial.maxX - window.frame.minX + 8, dy: initial.maxY - window.frame.minY + 5))
        handle.click(forDuration: 0.3, thenDragTo: handle.withOffset(CGVector(dx: 75, dy: 15)))
        XCTAssertTrue(field.exists)
        XCTAssertGreaterThan(field.frame.height, initial.height)
        XCTAssertFalse(window.buttons["editor-undo"].isEnabled)
        app.typeText("Launch")
        XCTAssertEqual(field.value as? String, "Launch")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(field.waitForNonExistence(timeout: 2))
        XCTAssertTrue(window.buttons["editor-undo"].isEnabled)
    }

    @MainActor
    func testTextHandlesScaleAndWrapIndependently() throws {
        let (_, window) = try launchEditor()
        window.buttons["editor-tool-text"].click()
        let canvas = window.images["Screenshot"]
        let position = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.28))
        position.click()
        let field = window.textViews["editor-inline-text"]
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.typeText("Launch metrics")
        let size = window.staticTexts["editor-text-size"]
        func fontSize() throws -> Int {
            try XCTUnwrap(Int(size.value as? String ?? size.label), size.debugDescription)
        }
        let original = try fontSize()
        let origin = window.coordinate(withNormalizedOffset: .zero)
        func handle(_ point: CGPoint) -> XCUICoordinate {
            origin.withOffset(CGVector(dx: point.x - window.frame.minX, dy: point.y - window.frame.minY))
        }
        let corner = handle(CGPoint(x: field.frame.maxX + 8, y: field.frame.maxY + 5))
        corner.click(forDuration: 0.3, thenDragTo: corner.withOffset(CGVector(dx: 86, dy: 15)))
        let scaled = try fontSize()
        XCTAssertGreaterThan(scaled, original)
        XCTAssertTrue(field.waitForNonExistence(timeout: 2))
        position.withOffset(CGVector(dx: 25, dy: 10)).click()
        XCTAssertTrue(field.waitForExistence(timeout: 2))
        let side = handle(CGPoint(x: field.frame.maxX + 8, y: field.frame.midY))
        side.click(forDuration: 0.3, thenDragTo: side.withOffset(CGVector(dx: -95, dy: 0)))
        XCTAssertEqual(try fontSize(), scaled)
        let autoWidth = window.buttons["editor-text-auto-width"]
        XCTAssertEqual(autoWidth.value as? String, "Off")
        autoWidth.click()
        XCTAssertEqual(autoWidth.value as? String, "On")
        XCTAssertEqual(try fontSize(), scaled)
    }

    private func launchApp(extraArguments: [String] = [], image: URL? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.terminate()
        app.launchArguments = ["--screenshotmaxxing-ui-testing"] + extraArguments
        app.launchEnvironment["SCREENSHOTMAXXING_UI_TEST_IMAGE"] = image?.path
        app.launch()
        return app
    }
}
