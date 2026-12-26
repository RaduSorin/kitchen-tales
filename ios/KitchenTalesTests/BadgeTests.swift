import Foundation
import Testing
@testable import KitchenTales

struct BadgeTests {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        return c
    }
    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    @Test func catalogMatchesTheWeb() {
        #expect(BadgeCatalog.stamps.count == 38)
        #expect(BadgeCatalog.stickers.count == 39)
        #expect(Set(BadgeCatalog.all.map(\.id)).count == BadgeCatalog.all.count)
    }

    @Test func everyBadgeHasItsPictures() {
        for b in BadgeCatalog.all {
            for earned in [true, false] {
                #expect(Bundle.main.url(forResource: b.image(earned: earned), withExtension: "png") != nil, "\(b.id)")
            }
        }
    }

    @MainActor @Test func everyEnamelPinAndCoverIsBundled() {
        let keys = BadgeCatalog.all.map(\.id) + ["gift-k", "gift-s", "cover-k", "cover-s"]
        #expect(Set(keys) == Set(PinAtlas.frames.keys))
        #expect(Set(PinAtlas.frames.values).count == keys.count)
        for key in keys {
            #expect(PinAtlas.image(key) != nil, "Missing or invalid frame for \(key)")
        }
    }

    @MainActor @Test func childCelebrationSkipsKitchenWithoutConsumingIt() throws {
        let stamp = try #require(BadgeCatalog.byId["scrisa"])
        let star = try #require(BadgeCatalog.byId["k-star"])
        var state = BadgeState()
        state.earned = [stamp.id: "2026-01-01", star.id: "2026-01-02"]
        let badges = BadgeStore(state: state)
        #expect(BadgeCelebration.next(in: badges.pending, child: true) == star)
        badges.markSeen(star.id)
        #expect(BadgeCelebration.next(in: badges.pending, child: true) == nil)
        #expect(BadgeCelebration.next(in: badges.pending, child: false) == stamp)
    }

    @Test func secretPinsStayOutOfSearchAndProgressUntilEarned() throws {
        var state = BadgeState()
        state.counts["desserts"] = 9
        let sweet = try #require(BadgeCatalog.byId["dulce"])
        let ghost = try #require(BadgeCatalog.byId["k-ghost"])
        #expect(PinStatus(sweet, state).picture == "gift-k")
        #expect(PinStatus(ghost, state).picture == "gift-s")
        #expect(!PinStatus.closest(state).contains(sweet))
        #expect(PinStatus.search(BadgeCatalog.all, query: "dulce", state: state).isEmpty)
        state.earned[sweet.id] = BadgeEngine.isoString(Date())
        #expect(PinStatus(sweet, state).picture == "dulce")
        #expect(PinStatus.search(BadgeCatalog.all, query: "DULCE", state: state) == [sweet])
        #expect(PinStatus.search(BadgeCatalog.stickers, query: "dulce", state: state).isEmpty)
    }

    @Test func onlyEarnedPinsHaveFullColour() throws {
        var state = BadgeState()
        let sweet = try #require(BadgeCatalog.byId["dulce"])
        let stamp = try #require(BadgeCatalog.byId["cos"])
        #expect(PinStatus(sweet, state).saturation == PinStatus(stamp, state).saturation)
        #expect(PinStatus(sweet, state).opacity < 1)
        state.earned[sweet.id] = BadgeEngine.isoString(Date())
        #expect(PinStatus(sweet, state).saturation == 1)
        #expect(PinStatus(sweet, state).opacity == 1)
    }

    @Test func closestPinsUseCountersAndSkipDeferredListeningAwards() {
        var state = BadgeState()
        state.counts = ["listened": 23, "recipes": 21]
        let closest = PinStatus.closest(state)
        #expect(closest.first?.id == "k-owl")
        #expect(!closest.contains { $0.id == "k-book" })
        #expect(PinStatus.search(BadgeCatalog.stickers, query: "  bufnita ", state: state).first?.id == "k-owl")
        state.earned["k-owl"] = BadgeEngine.isoString(Date())
        #expect(PinStatus.closest(state).first?.id == "c25")
    }

    @Test func tiltIsTheSameAsOnTheWeb() {
        // Values from tiltOf in src/lib/badges/art.ts.
        #expect(badgeTilt("c10") == -2)
        #expect(badgeTilt("k-owl") == 2)
        #expect(badgeTilt("scrisa") == 4)
        #expect(badgeTilt("k-snow") == -4)
        #expect(badgeTilt("k-owl", range: 6) == 4)
    }

    @Test func longestRunOfDays() {
        #expect(BadgeEngine.longestRun(["2026-01-01", "2026-01-02", "2026-01-04", "2026-01-03", "2026-02-01"]) == 4)
    }

    @Test func firstRecipeEarnsItsStamp() {
        let now = at(2026, 11, 12, 18)
        let s = BadgeEngine.apply(.recipeAdded(way: .link, category: "Desert", photo: true), to: BadgeState(), now: now, calendar: cal)
        #expect(s.counts["recipes"] == 1)
        #expect(s.counts["way:link"] == 1)
        #expect(s.counts["desserts"] == 1)
        #expect(s.sets["categories"] == ["desert"])
        let (next, fresh) = BadgeEngine.evaluate(s, now: now, calendar: cal)
        #expect(fresh == ["link"])
        #expect(next.earned["link"] != nil)
    }

    @Test func listeningStickersComeOneAnEvening() {
        var s = BadgeState()
        let now = at(2026, 11, 12, 21)
        s.counts["listened"] = 5
        let (next, fresh) = BadgeEngine.evaluate(s, now: now, calendar: cal)
        #expect(fresh == ["k-star"])
        #expect(next.listenDay == "2026-11-12")
        let later = BadgeEngine.evaluate(next, now: at(2026, 11, 13, 20), calendar: cal)
        #expect(later.fresh == ["k-moon"])
    }

    @Test func storyAfterMidnightCountsForTheEveningBefore() {
        let s = BadgeEngine.apply(.storyFinished(storyId: "s1", folder: "a", folders: ["a", "b"], secs: 240, source: .recording, offline: false, kid: true),
                                  to: BadgeState(), now: at(2026, 11, 13, 1), calendar: cal)
        #expect(s.sets["evenings"] == ["2026-11-12"])
        #expect(s.sets["days"] == ["2026-11-12"])
        #expect(s.counts["short"] == 1)
        #expect(s.counts["rec:s1"] == 1)
        #expect(s.counts["kidListen"] == 1)
    }

    @Test func mergeKeepsTheMostOfEach() {
        var a = BadgeState(), b = BadgeState()
        a.counts = ["recipes": 3, "cooked": 1]; b.counts = ["recipes": 2, "listened": 4]
        a.earned = ["c5": "2026-02-01T00:00:00.000Z"]; b.earned = ["c5": "2026-01-01T00:00:00.000Z", "k-star": "2026-01-05T00:00:00.000Z"]
        a.seen = ["c5"]; b.seen = ["k-star"]
        a.since = "2026-01-10T00:00:00.000Z"; b.since = "2026-01-01T00:00:00.000Z"
        let m = BadgeEngine.merge(a, b)
        #expect(m.counts == ["recipes": 3, "cooked": 1, "listened": 4])
        #expect(m.earned["c5"] == "2026-01-01T00:00:00.000Z")
        #expect(Set(m.seen) == ["c5", "k-star"])
        #expect(m.since == "2026-01-01T00:00:00.000Z")
    }

    @Test func readsTheWebsJSON() throws {
        let json = #"{"counts":{"recipes":4,"cook:abc":2},"sets":{"days":["2026-11-01"]},"earned":{"scrisa":"2026-11-01T10:00:00.000Z"},"seen":["scrisa"],"since":"2026-11-01T09:00:00.000Z","epoch":2}"#
        let s = try JSONDecoder().decode(BadgeState.self, from: Data(json.utf8))
        #expect(s.counts["cook:abc"] == 2)
        #expect(s.epoch == 2)
        #expect(BadgeEngine.date(s.earned["scrisa"]!) != nil)
    }

    @Test func orthodoxEasterMatchesTheWeb() {
        #expect(BadgeEngine.dayOf(BadgeEngine.orthodoxEaster(2025, calendar: cal), calendar: cal) == "2025-04-20")
        #expect(BadgeEngine.dayOf(BadgeEngine.orthodoxEaster(2026, calendar: cal), calendar: cal) == "2026-04-12")
        #expect(BadgeEngine.dayOf(BadgeEngine.orthodoxEaster(2027, calendar: cal), calendar: cal) == "2027-05-02")
    }

    @Test func feastDaysAndSeasons() {
        #expect(BadgeEngine.isFeast(at(2026, 12, 24, 12), calendar: cal))
        #expect(BadgeEngine.isFeast(at(2026, 4, 8, 12), calendar: cal))
        #expect(BadgeEngine.isFeast(at(2026, 4, 12, 20), calendar: cal))
        #expect(!BadgeEngine.isFeast(at(2026, 4, 13, 12), calendar: cal))
        #expect(!BadgeEngine.isFeast(at(2026, 12, 25, 12), calendar: cal))
        let seasons = [(1, "iarna"), (4, "primavara"), (7, "vara"), (10, "toamna"), (12, "iarna")]
        for (m, name) in seasons { #expect(BadgeEngine.season(at(2026, m, 10, 12), calendar: cal) == name) }
    }

    @Test func newMedalsFromTheNativeApp() {
        var s = BadgeState()
        for e in [BadgeEvent.fromShare, .siri, .siriStory, .lockTimer] { s = BadgeEngine.apply(e, to: s, now: at(2026, 11, 10, 18), calendar: cal) }
        let fresh = BadgeEngine.evaluate(s, now: at(2026, 11, 10, 18), calendar: cal).fresh
        for id in ["safari", "siri", "ceas", "k-hedgehog"] { #expect(fresh.contains(id), "\(id)") }

        var cooked = BadgeState()
        for m in [1, 4, 7, 10] { cooked = BadgeEngine.apply(.cooked(recipeId: "a"), to: cooked, now: at(2026, m, 10, 12), calendar: cal) }
        #expect(BadgeEngine.progress(BadgeCatalog.byId["anotimpuri"]!, cooked).done)

        var bed = BadgeState()
        for d in 1...4 { bed = BadgeEngine.apply(.bedtime, to: bed, now: at(2026, 11, d, 20), calendar: cal) }
        #expect(!BadgeEngine.progress(BadgeCatalog.byId["k-firefly"]!, bed).done)
        bed = BadgeEngine.apply(.bedtime, to: bed, now: at(2026, 11, 6, 1), calendar: cal)
        #expect(BadgeEngine.progress(BadgeCatalog.byId["k-firefly"]!, bed).done)

        let easter = BadgeEngine.apply(.storyFinished(storyId: "s", folder: "a", folders: ["a"], secs: nil, source: nil, offline: false, kid: false, speaker: true),
                                       to: BadgeState(), now: at(2027, 5, 2, 19), calendar: cal)
        #expect(easter.counts["easter"] == 1)
        #expect(easter.counts["speaker"] == 1)
    }

    @Test func pagesAreSplitEvenly() {
        #expect(badgePages(Array(0..<13), max: 4).map(\.count) == [4, 3, 3, 3])
        #expect(badgePages(Array(0..<19), max: 4).map(\.count) == [4, 4, 4, 4, 3])
    }

    @Test func aTurnedPinStopsOnAFace() {
        #expect(PinSpin.rest(from: 0, width: 20, predicted: 30) == 0)
        #expect(PinSpin.rest(from: 0, width: 200, predicted: 200) == 180)
        #expect(PinSpin.rest(from: 180, width: -200, predicted: -200) == 0)
        // However hard the flick, one full turn at most.
        #expect(PinSpin.rest(from: 0, width: 300, predicted: 4000) == 360)
        #expect(PinSpin.rest(from: 0, width: -300, predicted: -4000) == -360)
        #expect(PinSpin.showsFront(0) && PinSpin.showsFront(360) && !PinSpin.showsFront(180))
    }

    @Test func passportLinesHaveNoDiacritics() {
        #expect(PassportView.mrz("Ștefan Iliescu") == "STEFAN<ILIESCU")
    }

    @Test func recipesAlreadyInTheNotebookCount() {
        var s = BadgeState()
        s = BadgeEngine.apply(.recipeAdded(way: .written, category: "Supe", photo: false), to: s, now: at(2026, 12, 1, 12), calendar: cal)
        s = BadgeEngine.apply(.recipesOwned(count: 21, categories: ["Supe", "Deserturi"], desserts: 3, photos: 9), to: s, now: at(2026, 12, 2, 12), calendar: cal)
        #expect(s.counts["recipes"] == 21)
        #expect(s.counts["desserts"] == 3)
        #expect(s.counts["photos"] == 9)
        #expect(s.sets["categories"] == ["supe", "deserturi"])
        #expect(BadgeEngine.progress(BadgeCatalog.byId["c10"]!, s).done)
        // Counts never fall: fewer recipes later (one deleted) keep the higher number.
        s = BadgeEngine.apply(.recipesOwned(count: 20, categories: [], desserts: 0, photos: 0), to: s, now: at(2026, 12, 3, 12), calendar: cal)
        #expect(s.counts["recipes"] == 21)
    }
}
