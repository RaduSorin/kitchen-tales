import XCTest

/// The stories side with the demo library (10 stories in Povești Disney, Povești de seară,
/// Povești Hachette, Basme and two folders). In demo mode the player opens a story a third of
/// the way in, paused, with no audio.
@MainActor
final class StoriesQATests: QABase {

    @discardableResult
    func openFolderCard(_ name: String) -> Bool {
        tap("Dosare", .button)
        guard tap("library.folder." + name, .button) else { return false }
        return check(el(name, .staticText, exact: false).waitForExistence(timeout: 4), "the folder opened")
    }

    /// The adult route opens the story page first. A child goes straight to the player.
    func openStory(_ title: String) {
        launch(area: "stories", tab: "library")
        tap("Vizualizare", .button, exact: false)
        tap("Listă", .any, pick: .highest)
        let field = app.searchFields.firstMatch
        guard check(field.waitForExistence(timeout: 3), "library search is available") else { return }
        field.tap()
        field.typeText(String(title.prefix(6)))
        settle()
        tap(title, .button, exact: false)
        expect(title, .staticText)
        shot("story-detail")
        if !tap("Ascultă", .button, exact: false, optional: true, scroll: false) {
            tap("Continuă", .button, exact: false)
        }
        expect("Minimizează playerul", .button)
    }

    func testS01_StoriesHome() {
        launch(area: "stories", tab: "home")
        shot("stories-home")
        audit("stories-home")
        dumpTree("stories-home")
        unlabeledButtons("stories-home")
        log("texts: " + screenTexts())
        expect("Bibliotecă", .button)
        expect("Favorite", .button)
        expect("Noapte bună", .button, exact: false)
        check(!el("Cumpărături", .button, exact: false).exists, "stories home has no shopping shortcut")
        check(exists("Pentru diseară", .staticText, timeout: 1) || exists("Pentru azi", .staticText), "daily selection")
        shot("stories-tonight")
        tap("Bibliotecă", .button)
        expect("Bibliotecă", .staticText)
        tab("Azi")
        expect("Cumpărături", .button, exact: false)
        tab("Rețete")
        shot("switched-to-recipes")
        expect("Rețetă nouă", .button)
        tab("Povești")
        expect("Bibliotecă", .staticText, "the story stack survives tab switches")
        goBack()
        expect("Noapte bună", .button, exact: false)
        tap("Caută o poveste", .button)
        check(app.searchFields.firstMatch.waitForExistence(timeout: 4), "native story search opens")
        settle(1)
        shot("stories-search-button")
        log("'Caută povești' opened: " + screenTexts(limit: 15))
    }

    func testS02_Player() {
        launch(area: "stories", tab: "library")
        shot("library")
        audit("library")
        dumpTree("library")
        unlabeledButtons("library")
        log("texts: " + screenTexts())
        openFolderCard("Povești Disney")
        shot("folder-disney")
        dumpTree("folder-disney")
        audit("folder")
        openStory("Regele Leu")
        shot("player")
        audit("player")
        dumpTree("player")
        unlabeledButtons("player")
        expect("Regele Leu", .staticText)
        expect("Povești Disney", .staticText, exact: false)

        // Play / pause
        if tap("Pornește", .button, optional: true) {
            settle(1)
            expect("Pauză", .button, "play turns into pause")
            shot("player-playing")
            tap("Pauză", .button)
        }
        guard check(el("Viteză", .button, exact: false).waitForExistence(timeout: 3), "the player is open (Viteză button)") else { return }
        tap("Viteză", .button, exact: false)
        tap("1,5×", .any)
        shot("player-speed")
        tap("Oprire automată", .button, exact: false)
        expect("Niciodată", .any, exact: false, "the sleep timer can be off")
        shot("player-sleep-menu")
        tap("După 30 min", .any)
        // Shuffle now sits in Coadă ("Urmează").
        tap("Coadă", .button)
        expect("Urmează", .staticText)
        expect("Acum", .any, exact: false)
        tap("Amestecat", .button)
        check(el("Amestecat", .button).isSelected, "shuffle is selected")
        shot("queue-shuffle")
        tap("La rând", .button)
        check(el("La rând", .button).isSelected, "returns to the folder order")
        tap("Gata", .button)
        shot("player-options")
        if !tap("Arată timpul rămas", .button, optional: true, scroll: false) {
            tap("Arată durata totală", .button)
        }
        shot("player-remaining")
        // Next story
        tap("Povestea următoare", .button, exact: false)
        settle(1)
        shot("player-next")
        log("after next: " + screenTexts(limit: 12))
        // Heart
        let heart = el("favorite", .button, exact: false)
        let h = heart.label
        heart.tap(); settle()
        log("heart: \(h) → \(el("favorite", .button, exact: false).label)")

        // ⋯ of the story
        if tap("Mai multe", .button, pick: .highest) {
            shot("player-more")
            dumpTree("player-more")
            expect("Mută în dosar", .button, exact: false)
            expect("Coperta", .button, exact: false)
            expect("Șterge povestea", .button, exact: false)
            tap("Mută în dosar", .button, exact: false)
            settle(1)
            shot("move-to-folder")
            audit("move-to-folder")
            _ = tap("Renunță", .button, optional: true) || tap("Gata", .button, optional: true)
            settle()
            tap("Mai multe", .button, pick: .highest)
            tap("Coperta", .button, exact: false)
            settle(1)
            shot("cover-sheet")
            audit("cover-sheet")
            swipeDownToClose()
            tap("Mai multe", .button, pick: .highest)
            // Without that action no sheet opens, and the swipe would close the player itself.
            if tap("Recitește cu altă voce", .button, exact: false, optional: true) {
                settle(1)
                shot("renarrate")
                swipeDownToClose()
            } else {
                dismissMenu()
            }
            tap("Mai multe", .button, pick: .highest)
            tap("Șterge povestea", .button, exact: false)
            shot("delete-story-confirm")
            // From iOS 26 the question is a popover without "Nu": a tap outside closes it.
            if !(tap("Nu", .button, optional: true, scroll: false) || tap("Renunță", .button, optional: true, scroll: false)) { dismissMenu() }
        }

        // Close to the mini-player.
        tap("Minimizează playerul", .button)
        settle(1)
        shot("mini-player")
        expect("Deschide playerul", .button, exact: false, "mini-player shows")
        tap("Deschide playerul", .button, exact: false)
        expect("Minimizează playerul", .button)
        shot("player-reopened")
        swipeDownToClose()
        shot("player-swiped-down")
        expectGone("Minimizează playerul", .button)
        // The mini-player stays on the recipes side too.
        tab("Azi")
        tab("Rețete")
        settle(1)
        shot("mini-player-on-recipes")
        expect("Deschide playerul", .button, exact: false, "mini-player stays when switching to recipes")
    }

    func testS02b_StoryText() {
        openStory("Ursulețul și luna")
        shot("player-ursuletul")
        dumpTree("player-ursuletul")
        tap("Textul poveștii", .button)
        settle(1)
        shot("story-text")
        expect("A fost odată un ursuleț", .any, exact: false, "story text shows")
        audit("story-text")
    }

    func testS03_LibraryFolders() {
        launch(area: "stories", tab: "library")
        expect("Pe raft", .staticText)
        tap("Pe telefon", .button)
        expect("Aladdin", .any, exact: false)
        check(!el("Ursulețul și luna", .button, exact: false).exists, "the offline filter excludes unsaved stories")
        tap("Sortează", .button)
        tap("Cele mai scurte", .any)
        shot("library-offline")
        tap("În curs", .button)
        shot("library-started")
        tap("Toate", .button)
        tap("Dosar nou", .button)
        settle(1)
        shot("folder-new")
        audit("folder-new")
        enter("Folder QA", into: "Muzică pentru copii")
        tap("🐻", .button, optional: true)
        tap("Creează dosarul", .button)
        settle(1.5)
        shot("folder-created")
        expect("Folder QA", .any, exact: false, "new folder shows in the library")

        app.swipeDown(); app.swipeDown(); settle()
        if !openFolderCard("Povești Disney") {
            goBack()
            launch(area: "stories", tab: "library", screen: "folder")
            log("opened the first folder with -screen folder instead")
        }
        for look in ["Raft", "Cover Flow", "Listă", "Pătrate"] {
            if tap("Mai multe", .button, pick: .highest) {
                tap(look, .any, pick: .highest)
                settle(1)
                shot("folder-look-\(look.replacingOccurrences(of: " ", with: "-"))")
            }
        }
        if tap("Caută în Povești Disney", .any, exact: false, optional: true) || app.searchFields.firstMatch.exists {
            let field = app.searchFields.firstMatch.exists ? app.searchFields.firstMatch : app.textFields.firstMatch
            field.tap()
            field.typeText("leu")
            settle(1)
            shot("folder-search")
            expect("Regele Leu", .any, exact: false, "folder search finds Regele Leu")
            check(!el("Aladdin", .any, exact: false).isHittable, "folder search hides Aladdin")
            // The open search field replaces the bar's buttons.
            tap("Închidere", .button, optional: true, scroll: false)
        }
        tap("Mai multe", .button, pick: .highest)
        shot("folder-more")
        dumpTree("folder-more")
        if tap("Partajează dosarul", .button, exact: false, optional: true) {
            shot("folder-share-dialog")
            if !tap("Renunță", .button, optional: true, scroll: false) { dismissMenu() }
        }
        tap("Mai multe", .button, pick: .highest)
        tap("Redenumește", .button, exact: false, optional: true)
        settle(1)
        shot("folder-rename")
        swipeDownToClose()

        // Context menu of a story.
        let story = el("Aladdin", .any, exact: false)
        if story.waitForExistence(timeout: 2) {
            story.press(forDuration: 1.2)
            settle(1)
            shot("story-context-menu")
            dismissMenu()
        }
        // Add a story into this folder.
        if tap("Adaugă o poveste în dosar", .button, optional: true) {
            shot("folder-add-menu")
            dismissMenu()
        }
    }

    func testS03b_ShelfSelection() {
        launch(area: "stories", tab: "library", screen: "folder-shelf",
               extra: ["-folder-look", "Raft", "-kt-qa-appearance", "light"])
        let spines = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "shelf.spine."))
        guard check(spines.firstMatch.waitForExistence(timeout: 5), "shelf opened") else { return }
        let books = spines.allElementsBoundByIndex
        check(books.count >= 2 && books.allSatisfy { $0.frame.width >= 44 }, "all spines have a full touch target")
        for _ in 0..<3 where !books.contains(where: { $0.isHittable && !$0.isSelected }) { app.swipeUp(); settle() }
        guard let next = books.first(where: { $0.isHittable && !$0.isSelected }) else {
            fail("no second book available to select")
            return
        }
        let selected = app.buttons[next.identifier]
        next.tap()
        settle()
        check(selected.isSelected, "first tap selects the next story")
        shot("shelf-selection")
        check(audit("shelf-selection"), "shelf audit ran")
    }

    func testS03c_CenteredCover() {
        launch(area: "stories", tab: "library", screen: "folder-flow",
               extra: ["-folder-look", "Cover Flow", "-kt-qa-appearance", "dark"])
        let cover = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "flow.cover.")).firstMatch
        guard check(cover.waitForExistence(timeout: 5), "cover flow opened") else { return }
        settle()
        check(abs(cover.frame.midX - app.frame.midX) < 3, "the first cover is centered")
        shot("cover-flow-dark")
        check(audit("cover-flow-dark"), "cover flow audit ran")
    }

    func testS04_Favorites() {
        launch(area: "stories", tab: "favorites")
        shot("favorites")
        audit("favorites")
        dumpTree("favorites")
        log("texts: " + screenTexts())
        expect("Aladdin", .any, exact: false)
        let hearts = app.buttons.matching(NSPredicate(format: "label == %@", "Scoate de la favorite"))
        log("hearts on Favorite: \(hearts.count)")
        if hearts.count > 0 {
            hearts.element(boundBy: 0).tap()
            settle(1)
            shot("favorites-after-unheart")
            log("after un-heart: " + screenTexts())
        }
    }

    func testS04b_SearchWithinFavorites() {
        launch(area: "stories", tab: "favorites")
        enter("Disney")
        expect("Aladdin", .any, exact: false)
        check(!el("Nemo", .any, exact: false).exists, "a non-favorite in the same folder stays hidden")
        app.searchFields.firstMatch.clearAndType("Nemo")
        expect("Niciun rezultat", .any)
        tap("Arată toate favoritele", .button)
        expect("Aladdin", .any, exact: false)
    }

    func testS05_AddStory() {
        launch(area: "stories", tab: "add")
        shot("add")
        audit("add")
        dumpTree("add")
        expect("Poveste nouă", .staticText)
        expect("Ideea ta", .staticText)
        expectGone("Mai departe", .button)
        tap("Am textul", .button)
        expect("Citește textul meu", .button)
        tap("Dintr-o idee", .button)
        tap("Inspiră-mă", .button)
        tap("Curaj", .button, exact: false)
        shot("create-idea")
        tap("Pentru", .button, exact: false)
        expect("Prenume", .any)
        tap("Pentru", .button, exact: false)
        expect("Vocea din profil", .any)
        tap("Creează povestea", .button)
        settle(1)
        shot("create-generating")
        log("after Creează: " + screenTexts())

        launch(area: "stories", tab: "add", screen: "add-finish")
        expect("Previzualizare", .staticText)
        expect("Pune pe raft", .button)
        expect("Coperta", .any)
        expect("Desenează coperta cu AI", .button)
        shot("create-cover")
        launch(area: "stories", tab: "add")
        tap("Înregistrez", .button)
        allowSystemAlert()
        settle(1)
        shot("record")
        dumpTree("record")
        audit("record")
        if tap("Începe înregistrarea", .button, optional: true) {
            allowSystemAlert()
            settle(3)
            shot("recording")
            log("recording: " + screenTexts())
            dumpTree("recording")
            tap("Înapoi", .button, optional: true)
            settle(1)
            shot("record-leave-confirm")
            if exists("Pleci fără să salvezi?", .any, timeout: 2) {
                tap("Pleacă și renunță", .button)
            }
        } else {
            tap("Înapoi", .button, optional: true)
        }
        settle(1)
        if !el("Import", .any, exact: false).isHittable { launch(area: "stories", tab: "add") }
        tap("Import", .any, exact: false)
        settle(1)
        shot("upload")
        audit("upload")
        tap("Alege un fișier audio", .any, exact: false)
        settle(2)
        shot("upload-picker")
        let cancel = el("Cancel", .button)
        if cancel.exists { cancel.tap() }
    }

    // MARK: Kid mode

    func testS06_KidMode() {
        launch(area: "recipes", tab: "profile")
        shot("profile")
        tap("Dă-i telefonul copilului", .any, exact: false)
        settle(1.5)
        shot("kid-home")
        audit("kid-home")
        dumpTree("kid-home")
        expect("Surpriză", .button, exact: false, "kid mode action Surpriză")
        expect("Caută", .button, exact: false, "kid mode tab Caută")
        check(!el("Rețete", .button).exists, "no Rețete / Povești switch in kid mode")
        check(!el("Profil", .button, exact: false).exists, "no Profil tab in kid mode")
        log("texts: " + screenTexts())
        // Only the kid folders (Povești de seară, Basme) should be shown.
        tab("Bibliotecă")
        settle(1)
        shot("kid-library")
        log("kid library: " + screenTexts())
        tap("Dosare", .button)
        check(!el("Dosar nou", .button).exists, "a child cannot create folders")
        check(!el("Povești Disney", .any, exact: false).exists, "kid library hides folders not chosen for the child (Povești Disney)")

        tab("Caută")
        settle(1)
        shot("kid-search")
        enter("tren")
        settle(1)
        shot("kid-search-tren")
        expect("Trenulețul curajos", .any, exact: false, "kid search finds a story in a kid folder")
        app.textFields.firstMatch.clearAndType("Aladdin")
        settle(1)
        shot("kid-search-aladdin")
        check(!el("Aladdin", .button, exact: false).exists, "kid search does not show stories outside the kid folders (Aladdin)")

        tab("Povești")
        tap("Surpriză", .button)
        settle(1.5)
        shot("kid-surprise")
        log("surprise: " + screenTexts(limit: 10))
        check(!el("Mai multe", .button).exists, "no ⋯ menu in the player in kid mode")
        swipeDownToClose()

        // Exit with a wrong PIN, then the right one.
        tap("Ieși din modul copil", .button, exact: false)
        settle(1)
        shot("kid-pin")
        audit("kid-pin")
        for d in ["0", "0", "0", "0"] { tap(d, .button, scroll: false) }
        settle(1)
        shot("kid-pin-wrong")
        expect("PIN greșit", .any, exact: false, "wrong PIN message")
        // Relaunch: kid mode must survive closing the app.
        app.terminate()
        app.launchArguments = ["-demo", "YES"]
        app.launch()
        settle(2)
        shot("kid-after-relaunch")
        check(el("Surpriză", .button, exact: false).exists, "kid mode stays on after the app is closed and opened")
        tap("Ieși din modul copil", .button, exact: false)
        for d in ["1", "2", "3", "4"] { tap(d, .button, scroll: false) }
        settle(1.5)
        shot("kid-exited")
        expect("Profil", .button, exact: false, "after the right PIN the parent tabs are back")
    }

    // MARK: Ora de culcare

    func testS07_Bedtime() {
        launch(area: "recipes", tab: "profile")
        tap("Ora de culcare", .button)
        settle(1)
        shot("bedtime-unfolded")
        audit("bedtime-unfolded")
        dumpTree("bedtime-unfolded")
        tap("Toate setările de seară", .any)
        settle(1)
        shot("bedtime-settings")
        audit("bedtime-settings")
        dumpTree("bedtime-settings")
        log("texts: " + screenTexts())
        // The row's centre is its text, which does not flip the switch.
        let routine = el("Rutina de seară", .switch, exact: false)
        // The setting survives relaunches, so an earlier run may have left it on.
        if routine.waitForExistence(timeout: 4), routine.value as? String != "1" {
            routine.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        }
        allowSystemAlert()
        settle(1)
        shot("bedtime-on")
        tap("Încearcă acum ecranul de noapte", .any, exact: false)
        settle(2)
        shot("bedtime-night")
        audit("bedtime-night")
        dumpTree("bedtime-night")
        log("night: " + screenTexts())
        expect("Poveștile de seară", .staticText)
        tap("Pornește poveștile", .any, exact: false)
        settle(2)
        shot("bedtime-started")
        log("after start: " + screenTexts(limit: 15))
        swipeDownToClose()
        tap("Închide", .button, optional: true)
        settle(1)
        shot("bedtime-closed")
    }
}
