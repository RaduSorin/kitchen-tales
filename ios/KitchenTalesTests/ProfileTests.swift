import Foundation
import Testing
@testable import KitchenTales

@MainActor
struct ProfileTests {
    @Test func familyInvitationRequiresACompleteAddress() {
        #expect(FamilyMember.invitationAddress("  TEST+QA@Example.org\n") == "test+qa@example.org")
        for input in ["", "a@", "@example.org", "a@no-domain", "a@@example.org",
                      "a@.org", "a@site.", "a b@example.org", "a@example.org\nx"] {
            #expect(FamilyMember.invitationAddress(input) == nil)
        }
    }

    @Test func quickSettingsKeepTheFamilysOwnLength() {
        #expect(ChildQuickSettings.minutes(with: 30) == [15, 30, 45, 60])
        #expect(ChildQuickSettings.minutes(with: 20) == [15, 20, 30, 45, 60])
        #expect(ChildQuickSettings.minutes(with: 0) == [15, 30, 45, 60, 0])
        #expect(ChildQuickSettings.ageLabel(nil) == "nu e aleasă")
        #expect([0, 1, 5].map { ChildQuickSettings.ageLabel($0) } == ["sub 1 an", "1 an", "5 ani"])
    }

    @Test func familyListDistinguishesEmptyAndIncompleteResponses() {
        let home: [String: Any] = ["email": "home@example.org", "pending": false, "sameSpace": true]
        let away: [String: Any] = ["email": "away@example.org", "pending": true, "sameSpace": false]
        #expect(FamilyMember.list(from: nil) == nil)
        #expect(FamilyMember.list(from: [home, ["pending": true]]) == nil)
        #expect(FamilyMember.list(from: [home, ["email": "invalid@example.org"]]) == nil)
        #expect(FamilyMember.list(from: [home, home]) == nil)
        #expect(FamilyMember.list(from: [[String: Any]]()) == [])
        let list = FamilyMember.list(from: [away, home])
        #expect(list?.map(\.email) == ["home@example.org", "away@example.org"])
        #expect(list?.last?.pending == true)
    }

    @Test func sharingShowsOwnedTitlesAndDistinguishesCollections() throws {
        let recipes = SharingItem.recipes([
            Recipe(id: "same", title: "Cartofi țărănești", category: "", shared: false),
            Recipe(id: "other", title: "Primită", category: "", mine: false, shared: true)
        ])
        let stories = SharingItem.stories([
            Story(id: "same", title: "Cântec de leagăn", emoji: "", shared: true),
            Story(id: "other", title: "Primită", emoji: "", mine: false, shared: true)
        ])
        #expect(recipes.count == 1)
        #expect(stories.count == 1)
        let recipe = try #require(recipes.first)
        let story = try #require(stories.first)
        #expect(recipe.id != story.id)
        #expect(story.matches("cantec", sharedOnly: true, saving: false))
        #expect(!story.matches("cartofi", sharedOnly: false, saving: false))
        #expect(recipe.matches("taranesti", sharedOnly: false, saving: false))
        #expect(!recipe.matches("", sharedOnly: true, saving: false))
        #expect(recipe.matches("", sharedOnly: true, saving: true))
    }

    @Test func sharingFailureKeepsTheOriginalTargetAndOnlyBlocksTheAffectedRow() {
        let recipe = SharingItem(id: .recipe("same"), title: "Supă", shared: true)
        let story = SharingItem(id: .story("same"), title: "Luna", shared: false)
        var updates = SharingUpdates()
        let started = updates.begin(recipe, to: false)
        let duplicate = updates.begin(recipe, to: false)
        let other = updates.begin(story, to: true)
        #expect(started && !duplicate && other)
        updates.finish(recipe.id, saved: false)
        #expect(updates.saving(story.id))
        #expect(!updates.saving(recipe.id))
        #expect(updates.retryTarget(for: recipe) == false)
        #expect(updates.retryTarget(for: story) == nil)
        let refreshed = SharingItem(id: recipe.id, title: recipe.title, shared: false)
        #expect(updates.retryTarget(for: refreshed) == nil)
        let retried = updates.begin(recipe, to: false)
        #expect(retried)
        updates.finish(recipe.id, saved: true)
        updates.finish(story.id, saved: true)
        #expect(!updates.busy)
        #expect(updates.retryTarget(for: recipe) == nil)
    }

    @Test func emptyAndUnavailableFolderSelectionsHaveDifferentMeanings() {
        let names = ["Basme", "De seară"]
        #expect(ChildView.folderSummary(selected: [], available: names) == "Toate dosarele")
        #expect(ChildView.folderSummary(selected: ["Vechi"], available: names) == "Niciun dosar disponibil")
        #expect(ChildView.folderSummary(selected: ["Vechi", "Basme"], available: names) == "Basme")
        #expect(ChildView.folderSummary(selected: names, available: names) == "2 din 2")
    }

    @Test func hashesThePinLikeTheWeb() {
        // sha256("abc:1234") as hex, the same as kidMode.ts hashPin.
        #expect(KidPin.hash("1234", salt: "abc") == "1755a2d5b309d75bede226f2b6cf858bb14287b917e76ad3b943de0dda4683fb")
        #expect(KidPin.newSalt().count == 32)
    }

    @Test func preferenceChoicesPreserveCustomToolsWithoutDuplicates() {
        let options = KitchenTools.choices(including: ["Blender", "Wok", "Wok", "", "Grătar"])
        #expect(options == KitchenTools.presets + ["Wok"])
    }

    @Test func dietDraftIsSeparateUntilSavedAndCannotRestoreARemovedRule() {
        var diet = Diet(avoid: [DietRule(key: "nuci", strict: true, who: "Ana")], dislikes: "mărar")
        var draft = diet.avoid[0]
        draft.strict = false
        draft.who = "  \n"
        #expect(diet.avoid[0].summary == "Alergie · Ana")
        diet.replace(draft)
        #expect(diet.avoid[0].who == nil)
        #expect(diet.avoid[0].summary == "Evităm · toată familia")
        #expect(diet.dislikes == "mărar")
        diet.avoid.removeAll()
        diet.replace(draft)
        #expect(diet.avoid.isEmpty)
    }

    @Test func narratorResponsesDistinguishEmptyFromIncomplete() {
        let voice = ["id": "v1", "name": "Prima voce"]
        #expect(NarratorVoice.list(from: [voice])?.first?.name == "Prima voce")
        #expect(NarratorVoice.list(from: [[String: String]]()) == [])
        #expect(NarratorVoice.list(from: [voice, ["name": "Fără ID"]]) == nil)
        #expect(NarratorVoice.list(from: [voice, voice]) == nil)
        #expect(NarratorVoice.list(from: nil) == nil)
    }

    @Test func cancelledPreviewCannotPublishAnErrorOverTheNextVoice() async {
        let preview = VoicePreview()
        let first = preview.play("v1") {
            // Return the older error only after the new request has finished.
            let second = preview.play("v2") { throw BackendError.server("A doua mostră") }
            await second?.value
            throw BackendError.server("Prima mostră")
        }
        await first?.value
        #expect(preview.state == .failed("v2", "A doua mostră"))
        preview.stop()
        #expect(preview.state == .idle)
    }

    @Test func secondTapCancelsLoadingWithoutStartingAnotherSample() async {
        let preview = VoicePreview()
        let first = preview.play("v1") { throw BackendError.offline }
        #expect(preview.state == .loading("v1"))
        let second = preview.play("v1") { throw BackendError.offline }
        #expect(second == nil)
        await first?.value
        #expect(preview.state == .idle)
    }

    @Test func cookbookUsesAnImmutableSelectionAndMergesFavoriteLogs() {
        let recipes = [
            Recipe(id: "b", title: "Brioșe", category: "Desert", demoPhoto: "briose"),
            Recipe(id: "a", title: "Ardei", category: "Gustări")
        ]
        let logs = [RecipeLog(id: "1", recipeId: "b"), RecipeLog(id: "2", recipeId: "b", favorite: true)]
        var options = CookbookRequest.Options()
        let all = CookbookRequest(options: options, authors: "Familia", recipes: recipes, logs: logs)
        #expect(all.recipes.map(\.id) == ["a", "b"])
        #expect(all.photoSources.map(\.id) == ["b"])
        options.which = .favorites
        options.photos = false
        options.a4 = true
        let favorites = CookbookRequest(options: options, authors: "Familia", recipes: recipes, logs: logs)
        #expect(favorites.recipes.map(\.id) == ["b"])
        #expect(favorites.photoSources.isEmpty)
        #expect(!all.options.a4 && all.options.photos)
        #expect(CookbookRequest(options: options, authors: "", recipes: recipes, logs: []).recipes.isEmpty)
        options.which = .categories
        #expect(CookbookRequest(options: options, authors: "", recipes: recipes, logs: logs).recipes.isEmpty)
        options.categories = ["Gustări"]
        #expect(CookbookRequest(options: options, authors: "", recipes: recipes, logs: logs).recipes.map(\.id) == ["a"])
        let foreign = [Recipe(id: "c", title: "Cozonac", category: "Desert", mine: false)]
        #expect(CookbookRequest(options: .init(), authors: "", recipes: foreign, logs: []).recipes.isEmpty)
        var changed = recipes
        changed[0].title = "Prăjituri"
        #expect(favorites != CookbookRequest(options: options, authors: "Familia", recipes: changed, logs: logs))
    }

    @Test func readsAndWritesTheDietJSON() throws {
        let diet = try #require(Diet.parse(#"{"avoid":[{"key":"nuci","strict":true,"who":"Ana"},{"key":"lactoza","strict":false,"who":""}],"dislikes":"ciuperci"}"#))
        #expect(diet.avoid.count == 2)
        #expect(diet.avoid[0] == DietRule(key: "nuci", strict: true, who: "Ana"))
        #expect(diet.avoid[1].who == nil)
        #expect(diet.dislikes == "ciuperci")
        #expect(Diet.parse(diet.json) == diet)
        #expect(diet.summary == "fără nuci, lactoză")
        #expect(Diet().summary == "de toate")
    }

    @Test func readsASettingsRow() {
        let s = FamilySettings(row: ["childName": "Ana", "childBirthYear": 2021, "childGender": "girl", "kitchenTools": ["Air fryer", ""],
                                     "kidMinutes": NSNull(), "narrator": NSNull(), "diet": NSNull()])
        #expect(s.childName == "Ana")
        #expect(s.kitchenTools == ["Air fryer"])
        #expect(s.kidMinutes == 30)
        #expect(s.voiceName == "Carmen")
        #expect(!s.hasPin)
    }

    @Test func sendsOnlyWhatChanged() {
        var a = FamilySettings()
        a.childName = "Ana"
        var b = a
        b.kitchenTools = ["Blender"]
        #expect(b.changedKeys(from: a) == ["kitchenTools"])
        #expect(a.changedKeys(from: a).isEmpty)
    }

    @Test func saysCountsInRomanian() {
        #expect(1.ro("aparat", "aparate") == "1 aparat")
        #expect(4.ro("aparat", "aparate") == "4 aparate")
        #expect(21.ro("aparat", "aparate") == "21 de aparate")
        #expect(30.kidMinutesLabel == "30 min")
        #expect(90.kidMinutesLabel == "1 h 30")
        #expect(0.kidMinutesLabel == "fără limită")
    }
}
