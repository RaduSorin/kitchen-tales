import XCTest

/// Check the actual keyboard and mini-player frames, including when a
/// hardware keyboard setting or ignored launch argument invalidates a run.
@MainActor
final class KeyboardQATests: QABase {
    private let sizes = [
        ("standard", "UICTContentSizeCategoryL"),
        ("ax3", "UICTContentSizeCategoryAccessibilityXL"),
        ("ax5", "UICTContentSizeCategoryAccessibilityXXXL")
    ]

    func testX09_ShoppingWhileListening() {
        for theme in ["light", "dark"] {
            for (size, category) in sizes {
                let name = "\(theme)-\(size)"
                launch(area: "recipes", tab: "list", screen: "mini-player", extra: [
                    "-kt-qa-appearance", theme, "-UIPreferredContentSizeCategoryName", category
                ])
                let open = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mini.open'")).firstMatch
                guard check(open.waitForExistence(timeout: 4), "\(name) mini-player appeared") else { continue }
                check(open.identifier == "mini.open.\(theme).\(size)", "\(name) effective traits \(open.identifier)")
                shopping(name, open: open, stacked: size != "standard")
            }
        }
    }

    private func shopping(_ name: String, open: XCUIElement, stacked: Bool) {
        let field = app.textFields["shopping.newProduct"]
        let draft = "2 kiwi"
        guard enter(draft, into: "shopping.newProduct") else { return }
        settle()
        shot("\(name)-typing")
        guard keyboardReady(name) else { return }
        let add = app.buttons["shopping.add"]
        let dismiss = app.buttons["shopping.dismissKeyboard"]
        let play = app.buttons["mini.play"]
        checkControls([field, add, dismiss, open, play], name: name)
        let close = app.buttons["mini.close"]
        check(!close.exists || !close.isHittable, "\(name) compact controls while typing")
        check(audit("\(name)-typing"), "\(name) accessibility audit ran")

        guard dismiss.exists && dismiss.isHittable else { return }
        dismiss.tap()
        guard check(app.keyboards.firstMatch.waitForNonExistence(timeout: 4), "\(name) keyboard dismissed") else { return }
        settle()
        check(field.value as? String == draft, "\(name) dismissing preserves the draft")
        check(open.exists && open.isHittable, "\(name) player remains accessible")
        if stacked {
            check(close.exists && close.isHittable, "\(name) full controls return")
        }
        shot("\(name)-draft")
        guard add.exists && add.isHittable else { fail("\(name) add unavailable after dismissal"); return }
        add.tap()
        check(add.waitForNonExistence(timeout: 4), "\(name) successful add clears the draft")
    }

    func testX10_SearchWhileListening() {
        launch(area: "recipes", tab: "search", screen: "mini-player", extra: [
            "-kt-qa-appearance", "dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"
        ])
        let field = app.searchFields.firstMatch
        guard check(field.waitForExistence(timeout: 4), "recipe search appeared") else { return }
        field.tap()
        field.typeText("Cartofi")
        settle()
        shot("search-typing")
        guard keyboardReady("search") else { return }
        let open = app.buttons["mini.open.dark.ax3"]
        check(!open.exists || !open.isHittable, "the mini player makes room for the search field while typing")
        check(audit("search-typing"), "search accessibility audit ran")
        field.typeText("\n")
        check(app.keyboards.firstMatch.waitForNonExistence(timeout: 4), "Search closes the keyboard")
        check(open.waitForExistence(timeout: 4) && open.isHittable, "the mini player is back")
        shot("search-results")
        guard open.exists && open.isHittable else { return }
        open.tap()
        expect("Minimizează playerul", .button)
        tap("Minimizează playerul", .button)
        guard check(field.waitForExistence(timeout: 4), "search returns after closing player") else { return }
        check(field.value as? String == "Cartofi", "query survives the player sheet")
        shot("search-return")
    }

    private func keyboardReady(_ name: String) -> Bool {
        check(app.keyboards.firstMatch.waitForExistence(timeout: 3),
              "\(name) software keyboard present (disconnect the simulator hardware keyboard)")
    }

    private func checkControls(_ controls: [XCUIElement], name: String) {
        let keyboard = app.keyboards.firstMatch.frame
        var frames: [CGRect] = []
        for (index, element) in controls.enumerated() {
            guard check(element.exists, "\(name) control \(index + 1) present"),
                  check(element.isHittable, "\(name) reachable \(element.identifier)") else { continue }
            let frame = element.frame
            check(frame.width >= 44 && frame.height >= 44, "\(name) 44 pt target \(element.identifier) \(frame)")
            // Allow rounding at a shared edge.
            let inside = frame.insetBy(dx: 0.5, dy: 0.5)
            check(!keyboard.intersects(inside), "\(name) keyboard clears \(element.identifier)")
            check(!frames.contains(where: { $0.intersects(inside) }), "\(name) no overlap at \(element.identifier)")
            frames.append(frame)
        }
    }
}
