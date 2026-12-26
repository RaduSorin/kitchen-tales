import XCTest

/// The recipes side, driven like a tester with the demo kitchen (8 recipes, a week plan and a
/// shopping list of 7 open lines and 2 in the basket).
@MainActor
final class RecipesQATests: QABase {

    /// Opens a recipe from the Rețete tab (grid) by its title.
    private func openRecipe(_ title: String) {
        launch(area: "recipes", tab: "recipes")
        tap(title, .any, exact: false, note: "recipe tile")
        settle(1)
    }

    // MARK: Acasă

    func testR01c_UnplannedDay() {
        launch(area: "recipes", tab: "home", screen: "home-unplanned", extra: ["-kt-cook-last", "none"])
        expect("Alte idei", .button)
        expect("în meniul de azi", .button, exact: false)
        expect("Cumpărături", .button, exact: false)
        shot("home-unplanned")
        audit("home-unplanned")
        tap("Săptămâna mea", .button, exact: false)
        expect("Săptămâna mea", .staticText)
    }

    /// Only looks: with something always moving, every tap would wait for the page to come to rest.
    func testR01d_PicturesChange() {
        for area in ["recipes", "stories"] {
            launch(area: area, tab: "home", still: false)
            for step in 1...5 {
                shot("\(area)-\(step)")
                Thread.sleep(forTimeInterval: 2.5)
            }
        }
        // Reached with a tap on the tab, not at launch.
        launch(area: "recipes", tab: "recipes", still: false)
        for name in ["Povești", "Azi"] {
            tab(name)
            settle(2)
            shot("tapped-\(name)-before")
            let before = topPicture()
            Thread.sleep(forTimeInterval: 8)
            shot("tapped-\(name)-after")
            check(before != nil && before != topPicture(), "\(name): the top picture changes after a tap on the tab")
        }
    }

    /// The middle of the top picture, without the clock and the dots.
    private func topPicture() -> Data? {
        guard let image = app.screenshot().image.cgImage else { return nil }
        let height = CGFloat(image.height)
        let part = CGRect(x: 0, y: height * 0.15, width: CGFloat(image.width), height: height * 0.25)
        return image.cropping(to: part).flatMap { UIImage(cgImage: $0).pngData() }
    }

    func testR01b_SearchAcrossCollections() {
        launch(area: "recipes", tab: "home", screen: "search")
        enter("Aladdin")
        expect("Nimic nu se potrivește", .any, exact: false)
        tap("Toate", .button)
        tap("Aladdin", .button, exact: false)
        expect("Ascultă", .button, exact: false)
        goBack()
        expect("Aladdin", .button, exact: false)
        check(el("Toate", .button).isSelected, "returning keeps the selected search scope")
    }

    func testR01_Home() {
        launch(area: "recipes", tab: "home", extra: ["-kt-recipes-view", "grid"])
        shot("home-azi")
        audit("home-azi")
        dumpTree("home-azi")
        unlabeledButtons("home-azi")
        expect("Caută", .button)
        check(!el("Noapte bună", .button, exact: false).exists, "no bedtime shortcut on the cooking home")
        log("texts: " + screenTexts())

        // Hero: swipe between today's dishes.
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.3))
        top.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.3)))
        settle(1)
        shot("home-hero-swiped")

        tap("Săptămâna mea", .button, exact: false)
        shot("home-saptamana")
        expect("Săptămâna mea", .staticText)
        tab("Rețete")
        shot("home-caiet")
        expect("Din colecția mea", .staticText)
        tab("Azi")
        expect("Săptămâna mea", .staticText, "returning to Acasă keeps the week open")
        goBack()
        tap("Cumpărături", .button, exact: false)
        expect("Cumpărături", .staticText)
        goBack()
        expect("Caută", .button)
        if tap("Ciorbe și supe", .any, exact: false, optional: true) {
            shot("category-page")
            expect("Supă cremă de cartofi", .any, exact: false, "category page lists its recipes")
            goBack()
        }
        app.swipeDown(); app.swipeDown(); app.swipeDown(); app.swipeDown()
        tab("Caută")
        shot("search-empty")
        dumpTree("search")
        enter("cartofi")
        settle(1)
        shot("search-cartofi")
        expect("Cartofi țărănești", .any, exact: false, "search 'cartofi' finds Cartofi țărănești")
        expect("Supă cremă de cartofi", .any, exact: false, "search 'cartofi' finds the soup by title")
        // Without diacritics, as people type on a phone.
        app.searchFields.firstMatch.clearAndType("ciorba")
        settle(1)
        shot("search-ciorba-no-diacritics")
        expect("Ciorbă de perișoare", .any, exact: false, "search without diacritics ('ciorba') still finds 'Ciorbă'")
        app.searchFields.firstMatch.clearAndType("orez")
        settle(1)
        shot("search-ingredient")
        expect("Roșii umplute", .any, exact: false, "search by ingredient ('orez') finds Roșii umplute")
        app.searchFields.firstMatch.clearAndType("xyzqw")
        settle(1)
        shot("search-nothing")
        expect("Nimic nu se potrivește", .staticText, exact: false, "empty search result message")
        app.searchFields.firstMatch.clearAndType("chifle")
        settle(1)
        if tap("Chifle de casă", .any, exact: false) {
            shot("search-opened-recipe")
            expect("Începe să gătești", .any, exact: false, "recipe opens from search")
            goBack()
        }
        shot("search-after-back")
    }

    // MARK: A recipe page

    func testR02_RecipePage() {
        openRecipe("Ciorbă de perișoare")
        shot("recipe")
        audit("recipe")
        dumpTree("recipe")
        unlabeledButtons("recipe")
        expect("Ciorbă de perișoare", .staticText)
        expect("4 porții", .staticText, exact: false)
        log("texts: " + screenTexts())

        expect("Bifează ce ai deja acasă", .staticText, exact: false)
        expect("Pune în listă (8)", .button)
        // Servings scale the amounts.
        tap("Mai multe porții", .button)
        tap("Mai multe porții", .button)
        expect("6 porții", .staticText, exact: false, "servings go to 6")
        expect("750 g carne tocată", .any, exact: false, "500 g carne × 1.5 = 750 g")
        shot("recipe-6-portions")
        tap("Mai puține porții", .button)
        tap("Mai puține porții", .button)
        expect("4 porții", .staticText, exact: false, "servings back to 4")
        // Lower bound.
        for _ in 0..<5 { tap("Mai puține porții", .button, optional: true, scroll: false) }
        expect("1 porție", .staticText, exact: false, "servings stop at 1 porție")
        shot("recipe-1-portion")
        for _ in 0..<3 { tap("Mai multe porții", .button, scroll: false) }
        expect("4 porții", .staticText, exact: false)

        // Tick one ingredient that is not on the list yet: it must not go to the list.
        tap("3 linguri orez", .any, exact: false)
        expect("Pune în listă (7)", .button)
        shot("recipe-ticked")
        tap("Pune în listă (7)", .button, pick: .lowest)
        let added3 = toast(containing: "Am pus 3")
        let added4 = el("Am pus 4", .staticText, exact: false).exists
        shot("recipe-put-on-list")
        log("toast after Pune în listă: " + screenTexts(limit: 8))
        check(added3, "ticked ingredient is left out: expected 'Am pus 3 ingrediente' (3 new of 4, one ticked), got \(added4 ? "'Am pus 4'" : "other")")
        // The real proof: is the ticked "3 linguri orez" on the shopping list?
        goBack()
        tab("Azi")
        tap("Cumpărături", .button, exact: false)
        expect("Cumpărături", .staticText)
        settle(1)
        shot("list-after-ticked-put")
        check(!el("orez", .any, exact: false).exists, "the ticked '3 linguri orez' is not on the shopping list")
        log("list after Pune în listă: " + screenTexts(limit: 30))
        openRecipe("Ciorbă de perișoare")

        // Pași
        app.swipeDown()
        tap("Pași", .button)
        shot("recipe-steps")
        tap("Toacă ceapa", .any, exact: false)
        shot("recipe-step-done")

        // Note
        tap("Note", .button)
        shot("recipe-notes")
        expect("Notele noastre", .staticText)
        expect("Data viitoare mai mult leuștean", .staticText, exact: false, "family note from Loredana shows")
        tap("Adaugă o notă", .button)
        enter("Nota QA de test")
        shot("recipe-note-typing")
        check(!app.buttons["recipe.cook"].exists, "the cook action stays clear of the note editor")
        let save = el("Salvează", .button)
        check(save.exists && save.isHittable, "the note's Salvează can be tapped with the keyboard up (frame \(save.frame))")
        check(el("Gata", .button).exists, "a 'Gata' button above the keyboard for the multi-line note")
        tap("Salvează", .button)
        settle(1)
        if el("Închide modul de gătit", .button).exists {
            fail("tapping the note's 'Salvează' opened cook mode (the bottom bar covers it)")
            shot("recipe-note-save-opened-cook")
            tap("Închide modul de gătit", .button)
        }
        expect("Nota QA de test", .staticText, exact: false, "new note shows")
        shot("recipe-note-added")
        tap("Șterge nota", .button, optional: true, pick: .highest)
        expectGone("Nota QA de test", .staticText, exact: false, timeout: 3, "note deleted")

        // Favorite (r1 is a favourite). Start again so a stuck step above does not hide these.
        openRecipe("Ciorbă de perișoare")
        tap("Scoate din favorite", .button)
        check(toast(containing: "Scoasă din favorite"), "toast 'Scoasă din favorite'")
        expect("Pune la favorite", .button, "heart switches to 'Pune la favorite'")
        tap("Pune la favorite", .button)

        // În săptămână
        tap("Mai multe", .button)
        tap("Pune în săptămână", .button, pick: .lowest)
        shot("recipe-day-picker")
        expect("Când o gătești?", .any)
        tap("Mâine", .any)
        check(toast(containing: "Adăugată mâine"), "toast 'Adăugată mâine.'")
        shot("recipe-planned-tomorrow")

        // ⋯
        tap("Mai multe", .button, pick: .highest)
        shot("recipe-more-menu")
        expect("Trimite", .button)
        expect("Editează rețeta", .button, exact: false)
        expect("Șterge rețeta", .button, exact: false)
        expect("Oprește partajarea", .button, exact: false, "shared recipe offers 'Oprește partajarea'")
        tap("Editează rețeta", .button, exact: false)
        settle(1)
        shot("recipe-editor-open")
        dumpTree("editor-edit")
        audit("editor-edit")
        expect("Salvează rețeta", .button, exact: false)
        goBack()
        settle(1)
        shot("recipe-after-editor")
        expect("Începe să gătești", .any, exact: false, "back on the recipe after closing the editor untouched")
    }

    /// A recipe from another account: no edit or delete.
    /// The recipe page hides the tab bar; every way back must bring it back.
    func testR02d_TabBarReturns() {
        openRecipe("Ciorbă de perișoare")
        tabBar(shown: false, "on the recipe page")
        goBack()
        tabBar(shown: true, "after the back button")
        shot("tab-bar-after-back")

        tap("Ciorbă de perișoare", .any, exact: false)
        settle(1)
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        left.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        settle(1.5)
        tabBar(shown: true, "after the edge swipe")

        tap("Ciorbă de perișoare", .any, exact: false)
        settle(1)
        let photo = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        photo.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        settle(1.5)
        tabBar(shown: true, "after dragging the page down")
        shot("tab-bar-after-drag")

        // From a list that was scrolled.
        app.swipeUp()
        settle(1)
        tabBar(shown: true, "after scrolling down")
        if tap("Plăcinta Anei", .any, exact: false) {
            settle(1.5)
            goBack()
            settle(1)
            tabBar(shown: true, "back in a scrolled list")
            shot("tab-bar-scrolled-list")
        }

        // With a story in the mini player above the tab bar.
        launch(area: "recipes", tab: "recipes", screen: "mini-player")
        for round in 1...2 {
            tap("Ciorbă de perișoare", .any, exact: false)
            settle(1.5)
            goBack()
            settle(1)
            tabBar(shown: true, "with the mini player, round \(round)")
        }
        shot("tab-bar-mini-player")

        // From the results of Caută.
        tab("Caută")
        settle(1)
        shot("search-tab")
        enter("chifle")
        settle(1)
        shot("search-tab-results")
        tap("Chifle de casă", .any, exact: false)
        settle(1.5)
        shot("recipe-from-search")
        goBack()
        settle(1)
        shot("search-tab-after-back")

        // Azi, where the photo fills the top of the page.
        launch(area: "recipes", tab: "home")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        settle(1.5)
        shot("recipe-from-azi")
        tabBar(shown: false, "on the recipe opened from Azi")
        goBack()
        settle(1)
        tabBar(shown: true, "back on Azi")
        shot("tab-bar-azi")

        // A story's page keeps the bar, and it is there after going back.
        launch(area: "stories", tab: "home")
        shot("stories-top")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        settle(1.5)
        shot("story-from-top")
        goBack()
        settle(1)
        tabBar(shown: true, "back on Povești")
    }

    /// The whole bar: when iOS shrinks it, only the current tab is left.
    private func tabBar(shown: Bool, _ when: String) {
        let bar = app.tabBars.firstMatch
        let names = ["Azi", "Rețete", "Povești"]
        let there = names.filter { bar.buttons[$0].exists && bar.buttons[$0].isHittable }
        let visible = shown ? there.count == names.count : !there.isEmpty
        check(visible == shown, shown ? "the tab bar is there \(when)" : "the tab bar is hidden \(when)")
    }

    func testR02b_OtherAccountRecipe() {
        openRecipe("Plăcinta Anei")
        shot("other-recipe")
        expect("de la Ana", .staticText, exact: false, "kicker says it comes from Ana")
        tap("Mai multe", .button, pick: .highest)
        shot("other-recipe-menu")
        check(!el("Editează rețeta", .button, exact: false).exists, "no 'Editează rețeta' for another account's recipe")
        check(!el("Șterge rețeta", .button, exact: false).exists, "no 'Șterge rețeta' for another account's recipe")
        dismissMenu()
    }

    func testR02c_RecipeFactsAndSelection() {
        openRecipe("Ciorbă de perișoare")
        tap("Mai multe porții", .button)
        tap("3 ¾ linguri orez", .button)
        expect("Pune în listă (7)", .button)
        tap("Valori nutriționale pe porție", .button, exact: false)
        expect("Valori nutriționale", .any)
        tap("O porție", .button, exact: false)
        tap("5 porții", .button)
        expect("2050", .staticText, exact: false)
        shot("recipe-facts-five")
        tap("Gata", .button)
        expect("Pune în listă (7)", .button)
    }

    // MARK: Cooking mode

    func testR03_CookMode() {
        openRecipe("Ciorbă de perișoare")
        tap("Începe să gătești", .any, exact: false, pick: .lowest)
        settle(1)
        shot("cook-step1")
        audit("cook")
        dumpTree("cook")
        unlabeledButtons("cook")
        expect("1 din 6", .staticText, exact: false)
        tap("Pasul următor", .any)
        tap("Pasul următor", .any)
        shot("cook-step3-timer")
        expect("3 din 6", .staticText, exact: false)
        // Step 3 says "15 minute": a timer shows.
        let timer = el("Pornește timerul de 15 minute", .button, exact: false)
        if check(timer.waitForExistence(timeout: 3), "step with '15 minute' shows a timer") {
            timer.tap()
            allowSystemAlert()
            settle(2)
            shot("cook-timer-running")
            expect("Mai sunt", .any, exact: false, "timer runs")
            tap("Pauză timer", .button)
            tap("Continuă timerul", .button)
        }
        tap("Toate ingredientele", .button)
        settle(1)
        shot("cook-ingredients")
        expect("Toată rețeta", .any, exact: false)
        tap("Înapoi la gătit", .button)
        tap("Pasul anterior", .any)
        expect("2 din 6", .staticText, exact: false, "previous step works")
        // Close in the middle, then the recipe offers to continue.
        tap("Închide modul de gătit", .button)
        // A running timer asks first, since leaving stops it.
        tap("Ieși și oprește timerul", .button, optional: true)
        settle(1)
        shot("cook-closed-midway")
        expect("Continuă să gătești", .any, exact: false, "recipe offers 'Continuă să gătești' after leaving cook mode midway")
        tap("Continuă să gătești", .any, exact: false, pick: .lowest)
        settle(1)
        expect("2 din 6", .staticText, exact: false, "cook mode resumes on step 2")
        for _ in 0..<4 { tap("Pasul următor", .any) }
        shot("cook-last-step")
        tap("Am terminat", .button)
        settle(1)
        shot("cook-finished")
        expect("Poftă bună!", .staticText, "finish page")
        enter("Nota din modul de gătit")
        tap("Salvează nota și închide", .button)
        settle(1)
        shot("cook-after-finish")
        tap("Note", .button)
        expect("de 2 ori", .staticText, exact: false, "recipe says it was cooked twice (once before in demo)")
        expect("Nota din modul de gătit", .staticText, exact: false, "note from cook mode is on the recipe")
        shot("cook-note-on-recipe")
    }

    // MARK: Săptămâna

    func testR04_Week() {
        launch(area: "recipes", tab: "week")
        shot("week")
        audit("week")
        dumpTree("week")
        unlabeledButtons("week")
        log("texts: " + screenTexts())
        expect("Săptămâna mea", .staticText)

        // The demo already has three meals today. Add two more without losing the date.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6)))
        settle(1)
        tap("Înapoi la azi", .button)
        tap("Opțiuni pentru Suc de portocale", .button)
        if tap("Adaugă o rețetă", .button) {
            shot("week-add-sheet")
            dumpTree("week-add")
            enter("bacon", into: "Rețetă sau ingredient")
            tap("Pune Cartofi țărănești în ziua asta", .button)
            expect("Pusă în ziua asta, Cartofi țărănești", .button)
            tap("Șterge căutarea", .button)
            tap("Pune Plăcinta Anei în ziua asta", .button)
            shot("week-add-picked")
            tap("Gata · 2 rețete", .button)
            expect("Opțiuni pentru Plăcinta Anei", .button)
        }
        shot("week-after-add")

        // ⋯ of a planned recipe.
        if tap("Opțiuni pentru Suc de portocale", .button, exact: false, optional: true) {
            shot("week-entry-menu")
            tap("Porții", .button, exact: false)
            shot("week-servings-menu")
            tap("4 porții", .button, exact: false, optional: true)
            tap("Opțiuni pentru Suc de portocale", .button, exact: false)
            tap("Mută în altă zi", .button, exact: false)
            shot("week-move-menu")
            dismissMenu()
            launch(area: "recipes", tab: "week")
            tap("Opțiuni pentru Suc de portocale", .button, exact: false)
            shot("week-entry-menu-2")
            dumpTree("week-entry-menu")
            tap("Scoate din ziua asta", .button, exact: false)
            settle(1)
            shot("week-removed")
            check(!el("Opțiuni pentru Suc de portocale", .button).exists, "Suc de portocale removed from the day")
        }

        launch(area: "recipes", tab: "week")
        tap("Cumpărături", .button)
        tap("Vezi lista de cumpărături", .button)
        expect("Cumpărături", .staticText)
        goBack()
        tap("Cumpărături", .button)
        tap("Pune în listă ·", .button, exact: false)
        check(toast(containing: "în listă"), "toast after putting the week on the list")
        shot("week-put-week-on-list")

        tap("Propune cinele săptămânii", .button, pick: .lowest)
        settle(1)
        shot("plan-week-1")
        dumpTree("plan-week")
        audit("plan-week")
        log("texts: " + screenTexts())
        tap("Mai departe", .button, exact: false)
        shot("plan-week-2")
        tap("Sari peste", .button)
        settle(3)
        expect("Pune în săptămână", .button)
        shot("plan-week-result")
        log("texts: " + screenTexts())
    }

    // MARK: Listă

    func testR05_ShoppingList() {
        launch(area: "recipes", tab: "list")
        shot("list")
        audit("list")
        dumpTree("list")
        unlabeledButtons("list")
        log("texts: " + screenTexts())
        expect("Cumpărături", .staticText)
        expect("de luat", .staticText, exact: false)
        expect("7 de luat", .any, exact: false)

        enter("1 l lapte", into: "Adaugă un produs")
        settle(0.6)
        shot("list-typing")
        check(el("Adaugă", .button).isHittable, "the add button is reachable above the keyboard")
        tap("Adaugă", .button, pick: .lowest)
        settle(1)
        shot("list-added-milk")
        log("after adding milk: " + screenTexts())
        // An empty line must not be added.
        app.textFields.firstMatch.tap()
        app.textFields.firstMatch.typeText("   \n")
        settle()
        shot("list-empty-line")

        hideKeyboard()
        shot("list-keyboard-hidden")
        expect("7 de luat", .any, exact: false)
        tap("Detergent de vase", .button)
        settle(1)
        shot("list-ticked")
        expect("În coș · 3", .button, "basket shows 3 after ticking one")

        tap("Pe rețete", .button)
        shot("list-by-recipe")
        expect("Ciorbă de perișoare", .any, exact: false, "grouped by recipe")
        tap("Pe raioane", .button)
        shot("list-by-aisle")

        // A manual litre merges with the demo's 300 ml. Opening the editor must not collapse the sources.
        if tap("Editează 1,3 l lapte", .button) {
            expect("Acest produs combină 2 poziții", .staticText, exact: false)
            shot("list-editing")
            tap("Renunță", .button)
            tap("Editează 1,3 l lapte", .button)
            expect("Acest produs combină 2 poziții", .staticText, exact: false)
            let field = app.descendants(matching: .any)["shopping.edit.product"]
            if check(field.waitForExistence(timeout: 3), "the product field keeps the entire quantity") {
                field.tap()
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 16) + "2 l lapte")
                tap("Salvează", .button)
                shot("list-edited")
                expect("Editează 2 l lapte", .button)
            }
        }

        // Swipe to delete.
        let row = el("8 roșii", .any, exact: false)
        if check(row.waitForExistence(timeout: 3), "row '8 roșii' to swipe") {
            row.swipeLeft()
            settle()
            shot("list-swipe")
            tap("Șterge", .button, exact: false)
            expectGone("8 roșii", .any, exact: false, "row deleted by swipe")
        }

        // Basket
        tap("În coș ·", .button, exact: false)
        shot("list-basket-open")
        tap("Golește coșul", .button, pick: .lowest)
        shot("list-empty-basket-confirm")
        tap("Da, golește", .button)
        expectGone("În coș ·", .button, exact: false, "basket emptied")

        // Send
        if tap("Trimite lista", .button, exact: false) {
            settle(2)
            shot("list-share-sheet")
            dumpTree("share-sheet")
            let ours = el("Bucătăria", .any, exact: false).exists
            log("share sheet shows our extension 'Bucătăria': \(ours)")
            swipeDownToClose()
            let close = el("Close", .button)
            if close.exists { close.tap() }
        }

        // Empty everything, then refill from the week.
        tap("Opțiuni listă", .button)
        tap("Golește toată lista", .button, exact: false)
        shot("list-clear-confirm")
        tap("Da, golește tot", .button)
        settle(1)
        expect("Lista e goală.", .staticText, "empty list message")
        shot("list-empty")
        tap("Pune în listă ·", .button, exact: false)
        settle(1)
        check(toast(containing: "în listă"), "toast after refilling from the week")
        shot("list-refilled")
        log("after refill: " + screenTexts())
    }

    // MARK: Rețete

    func testR06_RecipesList() {
        launch(area: "recipes", tab: "recipes")
        shot("recipes-grid")
        audit("recipes-grid")
        dumpTree("recipes-grid")
        unlabeledButtons("recipes-grid")
        expect("Rețete", .staticText)

        check(!app.searchFields.firstMatch.exists, "no search field on Rețete, the Caută tab has it")

        tap("Rapide", .button)
        expect("Suc de portocale", .any, exact: false)
        tap("Adaugă la favorite, Suc de portocale", .button)
        expect("Scoate din favorite, Suc de portocale", .button)
        tap("Favorite", .button)
        expect("Suc de portocale", .any, exact: false)
        tap("Scoate din favorite, Suc de portocale", .button)
        expectGone("Suc de portocale", .any, exact: false)
        tap("Rapide", .button)
        check(!el("Ciorbă de perișoare", .any, exact: false).exists, "quick filter excludes the 90 minute soup")
        tap("Toate", .button)
        let desserts = el("Deserturi", .button, exact: false)
        if !desserts.isHittable { el("Rapide", .button).swipeLeft() }
        tap("Deserturi", .button, exact: false)
        shot("recipes-category")
        expect("Plăcinta Anei", .any, exact: false)
        if !el("Favorite", .button).isHittable { desserts.swipeRight() }
        tap("Favorite", .button)
        shot("recipes-favorites")
        tap("Toate", .button, exact: false, optional: true)

        if tap("Vizualizare", .button, exact: false) {
            shot("recipes-view-switch")
            dumpTree("recipes-view-switch")
            for mode in ["Listă", "Revistă", "Categorii", "Grilă"] {
                // Scrolling would close the menu: look without scrolling.
                if tap("Vizualizare: \(mode)", .button, optional: true, scroll: false) || tap(mode, .button, scroll: false, pick: .highest) {
                    settle(1)
                    shot("recipes-view-\(mode)")
                    tap("Vizualizare", .button, exact: false, optional: true, scroll: false)
                }
            }
        }
        if tap("Ordine", .button, optional: true) {
            shot("recipes-sort-menu")
            tap("Cele mai rapide", .button, exact: false)
            settle(1)
            shot("recipes-sorted-fast")
        }

        // Long press: the context menu.
        let tile = el("Suc de portocale", .any, exact: false)
        if tile.waitForExistence(timeout: 3) {
            tile.press(forDuration: 1.2)
            settle(1)
            shot("recipes-context-menu")
            dumpTree("recipe-context-menu")
            dismissMenu()
        }
    }

    func testR06b_MagazineLargeText() {
        launch(area: "recipes", tab: "recipes", extra: [
            "-kt-recipes-view", "magazine", "-kt-recipes-sort", "az",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"
        ])
        let card = app.buttons["magazine.recipe.r2"]
        guard check(card.waitForExistence(timeout: 5), "the first magazine recipe is available") else { return }
        check(card.label.contains("Cartofi cu ardei la tigaie"), "the photo button includes the recipe name")
        shot("magazine-ax3")
        let plan = app.buttons["Pune Cartofi cu ardei la tigaie în săptămână"]
        let cart = app.buttons["Pune ingredientele pentru Cartofi cu ardei la tigaie în listă"]
        for _ in 0..<3 where !plan.isHittable { app.swipeUp(); settle() }
        guard check(plan.isHittable && cart.isHittable, "both recipe actions are reachable") else { return }
        check(!plan.frame.intersects(cart.frame), "planning and shopping are separate")
        shot("magazine-actions-ax3")
        check(audit("magazine-actions-ax3"), "magazine audit ran")
    }

    // MARK: Editor

    func testR07b_ImportRecovery() {
        launch(area: "recipes", tab: "recipes", screen: "editor-import-failed")
        expect("Import întrerupt", .staticText)
        let source = app.textViews["Sursa rețetei"]
        guard check(source.waitForExistence(timeout: 3), "editable source after failed import") else { return }
        let link = "https://example.org/paste-cu-rosii"
        check(source.value as? String == link, "failed import keeps original URL")
        shot("editor-import-failed")
        audit("editor-import-failed")
        tap("Reîncearcă", .button)
        // The demo has no server. A second failure must still preserve the source.
        expect("Import întrerupt", .staticText)
        check(source.value as? String == link, "retry keeps original URL")
        tap("Alte variante", .button)
        expect("Din link sau text", .any, exact: false)
    }

    func testR07_EditorNewRecipe() {
        launch(area: "recipes", tab: "recipes")
        tap("Rețetă nouă", .button)
        settle(1)
        shot("new-ways")
        audit("new-ways")
        dumpTree("new-ways")
        expect("De unde vine rețeta?", .staticText)

        tap("Scriu eu", .any, exact: false)
        settle(1)
        shot("editor-blank")
        dumpTree("editor-blank")
        audit("editor-blank")
        unlabeledButtons("editor-blank")
        tap("Salvează rețeta", .button)
        expect("Scrie un titlu", .staticText, exact: false, "saving without a title asks for one")
        shot("editor-no-title")

        enter("Omletă QA", into: "Numele rețetei")
        if tap("Ingrediente", .button, pick: .highest) {
            shot("editor-ingredients-tab")
            dumpTree("editor-ingredients")
            let field = app.textViews["Ingrediente"]
            field.tap()
            field.typeText("3 ouă\n1 lingură unt\nsare")
            shot("editor-ingredients-typed")
        }
        if tap("Pași", .button, pick: .highest) {
            shot("editor-steps-tab")
            dumpTree("editor-steps")
            tap("Adaugă un pas", .any, exact: false)
            settle()
            dumpTree("editor-steps-one")
            let first = app.textViews["Pasul 1"]
            if check(first.waitForExistence(timeout: 2), "a step field after 'Adaugă un pas'") {
                first.tap(); first.typeText("Bate ouăle 2 minute.")
            }
            hideKeyboard()
            tap("Adaugă un pas", .any, exact: false)
            settle()
            let last = app.textViews["Pasul 2"]
            if last.exists { last.tap(); last.typeText("Coace 5 minute la foc mic.") }
            shot("editor-steps-typed")
        }
        app.swipeDown()
        tap("Salvează rețeta", .button)
        settle(2)
        shot("editor-saved")
        log("after save: " + screenTexts())
        expect("Omletă QA", .staticText, exact: false, "saved recipe opens")
        expect("3 ouă", .any, exact: false, "ingredients saved")
        tap("Pași", .button, optional: true)
        expect("Coace 5 minute", .any, exact: false, "second step saved")
        shot("editor-saved-steps")

        // Delete it again.
        tap("Mai multe", .button, pick: .highest)
        tap("Șterge rețeta", .button, exact: false)
        shot("delete-confirm")
        tap("Da, șterge", .button)
        settle(1.5)
        shot("after-delete")
        expectGone("Omletă QA", .any, exact: false, timeout: 3, "deleted recipe is gone")

        // Leaving with changes asks first.
        tap("Rețetă nouă", .button)
        tap("Scriu eu", .any, exact: false)
        enter("De aruncat", into: "Numele rețetei")
        goBack()
        settle()
        shot("editor-discard-alert")
        expect("Renunți la modificări?", .any, "leaving a changed draft asks first")
        tap("Renunță la modificări", .button)
        settle(1)
        expect("Rețete", .staticText, "back on the list after discarding")

        // Din link sau text (no server in demo: see what it says).
        tap("Rețetă nouă", .button)
        tap("Din link sau text", .any, exact: false)
        shot("new-paste")
        dumpTree("new-paste")
        enter("https://www.example.com/reteta-de-clatite")
        tap("Importă", .button, optional: true)
        settle(3)
        shot("new-paste-import")
        log("after import: " + screenTexts())
        tap("Alte variante", .any, exact: false, optional: true)
        tap("Cu AI", .any, exact: false)
        shot("new-ai")
        dumpTree("new-ai")
        audit("new-ai")
    }
}

extension XCUIElement {
    /// Clears a text field and types new text.
    func clearAndType(_ text: String) {
        guard exists else { return }
        tap()
        if let value = value as? String, !value.isEmpty, value != placeholderValue {
            typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count + 2))
        }
        if !text.isEmpty { typeText(text) }
    }
}
