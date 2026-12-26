import XCTest

/// Profil (both sides), family, preferences, the phone page, the badges, and the login screens.
@MainActor
final class ProfileQATests: QABase {

    func testP01_Profile() {
        launch(area: "recipes", tab: "profile")
        shot("profile")
        audit("profile")
        dumpTree("profile")
        unlabeledButtons("profile")
        log("texts: " + screenTexts())
        expect("Sorin", .button, exact: false)
        app.swipeUp()
        settle()
        shot("profile-scrolled")

        // Rename.
        app.swipeDown()
        tap("Schimbă-ți numele", .button)
        shot("rename")
        let field = app.textFields["profile.name"]
        if check(field.waitForExistence(timeout: 3), "the name turns into a field") {
            field.clearAndType("Sorin QA\n")
            settle(1)
            expect("Sorin QA", .button, exact: false, "new name shows on Profil")
            shot("renamed")
        }

        // Sign out asks first; cancel.
        tap("Ieși din cont", .button)
        shot("signout-confirm")
        log("sign-out confirm: " + screenTexts(limit: 10) + " / buttons: " + app.buttons.allElementsBoundByIndex.prefix(12).map(\.label).joined(separator: " | "))
        let cancel = el("Cancel", .button).exists ? el("Cancel", .button) : el("Renunță", .button)
        if cancel.exists { cancel.tap() } else { dismissMenu() }
        settle()
        check(app.navigationBars["Profil"].exists, "still signed in after cancelling sign-out")
    }

    func testP02_FamilyAndInvite() {
        launch(area: "recipes", tab: "profile")
        tap("Familie și invitații", .any, exact: false)
        shot("family")
        audit("family")
        dumpTree("family")
        tap("family.invite", .button)
        shot("invite")
        audit("invite")
        let send = el("Trimite", .button)
        check(send.exists && !send.isEnabled, "Trimite is disabled with no e-mail")
        let field = app.textFields["invite.email"]
        guard check(field.waitForExistence(timeout: 3), "invitation e-mail field") else { return }
        field.clearAndType("a@")
        shot("invite-bad-email")
        check(!send.isEnabled, "an incomplete domain cannot be submitted")
        field.clearAndType("test@example.org")
        check(send.isEnabled, "a complete address enables Trimite")
        hideKeyboard()
        check(app.buttons["invite.separate"].isSelected, "separate space is the default")
        tap("invite.together", .button)
        check(app.buttons["invite.together"].isSelected, "full access can be selected explicitly")
        tap("Renunță", .button, pick: .highest)
        tap("family.people", .any)
        expect("Spațiul tău", .staticText, exact: false)
        expect("Retrimite invitația", .button, exact: false)
        shot("people")
        audit("people")
        goBack()
        tap("family.sharing", .any)
        shot("sharing")
        audit("sharing")
        dumpTree("sharing")
    }

    func testP02b_SharingSearch() {
        launch(area: "stories", tab: "profile", screen: "profile-sharing")
        let search = app.searchFields.firstMatch
        guard check(search.waitForExistence(timeout: 4), "sharing search available") else { return }
        search.tap()
        search.typeText("taranesti")
        hideKeyboard()
        expect("Cartofi țărănești", .switch)
        tap("Partajate", .button)
        expect("Niciun titlu găsit", .staticText, exact: false)
        shot("sharing-no-results")
        tap("Toate", .button)
        expect("Cartofi țărănești", .switch)
        search.clearAndType("Placinta Anei")
        expect("Niciun titlu găsit", .staticText, exact: false, "received recipes cannot be shared again")
        search.clearAndType("cantec")
        expect("Cântec de leagăn", .switch)
        shot("sharing-stories")
    }

    func testP02c_InviteLargeText() {
        launch(area: "stories", tab: "profile", screen: "profile-invite",
               extra: ["-kt-qa-appearance", "dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        expect("invite.email", .textField)
        shot("invite-ax5-dark")
        check(audit("invite-ax5-dark"), "invite audit ran")
        tap("invite.together", .button)
        expect("invite.together", .button)
        shot("invite-access-ax5")
        tap("Renunță", .button, pick: .highest)
        expect("family.invite", .button)
    }

    func testP03_PrefsAndCookbook() {
        launch(area: "recipes", tab: "profile")
        tap("Preferințe", .any, exact: false)
        settle(1.5)
        shot("prefs")
        audit("prefs")
        dumpTree("prefs")
        log("texts: " + screenTexts())
        if tap("prefs.addTool", .button) {
            shot("prefs-add-tool")
            let f = app.textFields["prefs.tool"]
            if f.waitForExistence(timeout: 2) { f.typeText("Wok electric"); tap("Adaugă", .button) }
            settle()
            expect("Wok electric", .any, exact: false, "new kitchen tool shows")
        }
        app.swipeUp()
        shot("prefs-scrolled")
        app.swipeUp()
        shot("prefs-scrolled-2")
        if tap("Caietul de rețete", .any, exact: false) {
            settle(2)
            shot("cookbook")
            audit("cookbook")
            dumpTree("cookbook")
            log("cookbook: " + screenTexts())
        }
    }

    func testP03b_CookbookFromProfile() {
        launch(area: "stories", tab: "profile")
        tap("Caietul de rețete", .button, exact: false)
        tap("Favorite", .button, exact: false)
        tap("Seară", .button)
        tap("A4", .button)
        shot("cookbook-favorites")
        tap("Creează PDF-ul", .button)
        expect("Deschide caietul", .button, exact: false, timeout: 12)
        expect("Partajează", .button, exact: false)
        shot("cookbook-ready")
        tap("Deschide caietul", .button, exact: false)
        settle(1.5)
        shot("cookbook-open")
        tap("Gata", .button)
        tap("Fă alt caiet", .button)
        expectGone("Deschide caietul", .button, exact: false)
        expect("Creează PDF-ul", .button)
        tap("Închide", .button)
        expect("Colecțiile noastre", .staticText)
    }

    func testP03c_DietDraft() {
        launch(area: "stories", tab: "profile", screen: "profile-prefs", extra: ["-kt-qa-appearance", "dark"])
        guard tap("prefs.rule.nuci", .button) else { return }
        expect("diet.who", .textField)
        check(app.buttons["Alergie"].isSelected, "the demo rule is marked as an allergy")
        tap("Evităm", .button)
        app.textFields["diet.who"].clearAndType("Test")
        shot("diet-draft")
        tap("Renunță", .button, pick: .highest)
        guard tap("prefs.rule.nuci", .button) else { return }
        check(app.buttons["Alergie"].isSelected, "cancelling preserved the strict rule")
        check(app.textFields["diet.who"].value as? String == "Ana", "cancelling preserved the person")
        shot("diet-restored")
        check(audit("diet-restored"), "diet audit ran")
        tap("Renunță", .button, pick: .highest)
    }

    func testP03d_VoiceSampleRecovery() {
        launch(area: "recipes", tab: "profile", screen: "profile-prefs")
        guard tap("Ascultă Bunica Ileana", .button) else { return }
        expect("Reîncearcă mostra", .button)
        check(app.buttons["Carmen"].isSelected, "sample failure did not change the default voice")
        shot("voice-sample-failed")
        tap("Reîncearcă mostra", .button)
        expect("Mostrele nu merg în modul demo.", .staticText)
        tap("Bunica Ileana", .button)
        check(app.buttons["Bunica Ileana"].isSelected, "explicit choice changes the selected voice")
    }

    func testP04b_OfflineCopies() {
        launch(area: "stories", tab: "profile", screen: "profile-phone",
               extra: ["-kt-qa-appearance", "dark", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        guard tap("phone.savedStories", .any) else { return }
        expect("Aladdin", .any, exact: false)
        shot("offline-stories")
        check(audit("offline-stories"), "saved stories audit ran")
        guard tap("phone.clearCopies", .button) else { return }
        expect("Șterge de pe telefon", .button)
        shot("offline-confirm")
        if !tap("Renunță", .button, optional: true, scroll: false) { dismissMenu() }
        expectGone("Șterge de pe telefon", .button)
        expect("phone.clearCopies", .button)
    }

    func testP04_PhoneAndCatalog() {
        launch(area: "recipes", tab: "profile")
        tap("Pe acest telefon", .any, exact: false)
        settle(1)
        shot("phone")
        audit("phone")
        log("texts: " + screenTexts())
        let toggle = app.switches.firstMatch
        if toggle.exists {
            let before = toggle.value as? String
            toggle.tap()
            settle()
            log("Clic pe raft: \(before ?? "?") → \(toggle.value as? String ?? "?")")
            toggle.tap()
        }
        tap("Componente de design", .any, exact: false)
        settle(1)
        shot("catalog")
        app.swipeUp(); shot("catalog-2")
        app.swipeUp(); shot("catalog-3")
    }

    func testP05_ChildSettings() {
        launch(area: "recipes", tab: "profile")
        tap("Copilul", .button)
        shot("child-unfolded")
        audit("child-unfolded")
        tap("Toate setările copilului", .any)
        settle(1)
        shot("child")
        audit("child")
        dumpTree("child")
        log("texts: " + screenTexts())
        app.swipeUp(); shot("child-2")
        app.swipeUp(); shot("child-3")
        if tap("Schimbă PIN-ul", .any, exact: false, optional: true) {
            settle(1)
            shot("child-pin")
            dumpTree("child-pin")
            tap("Renunță", .button, optional: true)
        }
    }

    func testP05c_FolderAccessConfirmation() {
        launch(area: "recipes", tab: "profile", screen: "profile-child")
        tap("Dosare", .any, exact: false)
        tap("Toate dosarele", .button, exact: false)
        expect("Permiți toate dosarele?", .any)
        tap("Renunță", .button)
        // Cancelling must leave the restriction in place.
        tap("Toate dosarele", .button, exact: false)
        tap("Permite toate dosarele", .button)
        tap("Povești de seară", .button, exact: false)
        tap("Povești de seară", .button, exact: false)
        expect("Permiți toate dosarele?", .any)
        tap("Renunță", .button)
        goBack()
        expect("Povești de seară", .any, exact: false)
    }

    /// qa-1: the app stopped twice while Apple's accessibility audit ran while the name was being
    /// changed (P05 and S07 tapped the profile header by mistake). Same steps, on purpose.
    func testP05b_RenameAudit() {
        launch(area: "recipes", tab: "profile")
        tap("Schimbă-ți numele", .button)
        settle(1)
        shot("rename")
        audit("rename")
        settle(2)
        crashCheck(after: "audit of the name field")
        shot("after-audit")
        dumpTree("rename")
        crashCheck(after: "tree of the name field")
        app.textFields["profile.name"].typeText("\n")
        settle(1)
        shot("after-done")
    }

    func testP06_Badges() {
        launch(area: "recipes", tab: "profile")
        tap("Insigne", .button, exact: false)
        settle(1)
        shot("badges-1")
        audit("badges-1")
        dumpTree("badges-1")
        for name in ["passport", "album"] {
            guard tap("insigne." + name, .button) else { return }
            shot(name)
            audit(name)
            let filters = app.buttons["Toate"].firstMatch
            let top = filters.frame.minY
            tap("Obținute", .button)
            settle(1)
            check(abs(filters.frame.minY - top) < 1, "the filters stay in place on Obținute")
            let id = name == "passport" ? "pin.scrisa" : "pin.k-star"
            guard tap(id, .button) else { return }
            shot(name + "-detail")
            tap("Revezi momentul", .button)
            expect("Gata", .button)
            shot(name + "-replay")
            tap("Gata", .button)
            // The gallery behind the sheet has its own "Închide": tap the one that can be tapped.
            tap("Închide", .button, pick: .highest)
            tap("De obținut", .button)
            expectGone(id, .button)
            settle(1)
            check(abs(filters.frame.minY - top) < 1, "the filters stay in place on De obținut")
            shot(name + "-missing")
            tap("Închide", .button)
        }
        goBack()

        launch(area: "stories", tab: "profile")
        shot("stories-profile")
        audit("stories-profile")
    }

    func testP06b_BadgeSearch() {
        launch(area: "stories", tab: "profile", screen: "album", extra: ["-kt-qa-appearance", "dark"])
        tap("Caută insigne", .button)
        let field = app.textFields.firstMatch
        guard check(field.waitForExistence(timeout: 4), "badge search opened") else { return }
        field.clearAndType("bufnita")
        expect("pin.k-owl", .button)
        tap("pin.k-owl", .button)
        expect("14 din 25", .staticText)
        shot("badge-progress")
        tap("Închide", .button, pick: .highest)
        field.clearAndType("stafia")
        expect("Nicio insignă aici deocamdată.", .staticText)
        expectGone("pin.k-ghost", .button)
    }

    func testP06c_NewBadge() {
        launch(area: "stories", tab: "home", screen: "badge-sticker")
        expect("Norișorul", .staticText)
        shot("badge-award")
        tap("Vezi în album", .button)
        expect("pin.k-cloud", .button)
        tap("Închide", .button)
        expectGone("Vezi în album", .button)
    }

    // MARK: Login (signed out: no -demo)

    func testP07_Login() {
        launch(demo: false)
        shot("login")
        audit("login")
        dumpTree("login")
        unlabeledButtons("login")
        log("texts: " + screenTexts())
        let go = el("Intră în cont", .button)
        check(go.exists && !go.isEnabled, "'Intră în cont' disabled while e-mail and password are empty")
        enter("qa-test@example.invalid", into: "E-mail")
        let pw = app.secureTextFields.firstMatch
        if check(pw.waitForExistence(timeout: 2), "password field") {
            pw.tap()
            pw.typeText("Gresit123!")
        }
        tap("Arată parola", .button, optional: true)
        shot("login-filled")
        tap("Intră în cont", .button)
        settle(12)
        shot("login-wrong")
        log("after wrong sign-in: " + screenTexts())
        check(el("Profil", .button, exact: false).exists == false, "wrong credentials do not sign in")
        tap("Ai uitat parola?", .button)
        settle(1)
        shot("forgot")
        audit("forgot")
        log("forgot: " + screenTexts())
        tap("Înapoi la intrare", .button)
        settle(1)
        shot("back-to-login")
        expect("Intră în cont", .button)
    }
}
