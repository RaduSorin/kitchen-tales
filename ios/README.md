# Kitchen Tales for iOS (native SwiftUI)

The native iPhone app, built next to the web app in the same repo and on the same Amplify backend
(eu-central-1). The plan, by phase:

1. **Foundation** (this folder's first PRs): Xcode project, CI on macOS, style A components,
   then TestFlight upload, then Cognito sign-in with the family spaces and an on-device cache.
2. **Stories**: library, native player (Lock Screen, sleep fade with real volume, offline),
   adding stories, kid mode, sticker album.
3. **Recipes**: list and search, recipe view with scaling, adding, cooking mode with native
   timers, week plan and shopping list, culinary passport.
4. **Profile**: settings, family and invites, PDF cookbook.
5. Răgaz is not part of this app: it becomes the separate app Fallow (RaduSorin/fallow-ios).
6. **Extras**: widget, Live Activity, Siri.

## Requirements

- iOS 18 or newer (iPhone and iPad). iOS 26 features (Liquid Glass, AlarmKit) are used only
  where available.
- Nobody on the project has a Mac: everything builds in GitHub Actions on macOS runners
  (`.github/workflows/ios.yml`). The workflow runs only when `ios/` changes, and a merge that
  only touches `ios/` does not redeploy the backend (see `amplify.yml`).

## Layout

| Path | What |
| --- | --- |
| `project.yml` | XcodeGen spec; the `.xcodeproj` and `Info.plist` are generated, not committed |
| `KitchenTales/App` | App entry point and launch options |
| `KitchenTales/Auth` | Cognito sign-in without an SDK: SRP math (`BigUInt`, `CognitoSRP`), the user pool API, Keychain session, device cache |
| `KitchenTales/Design` | C3 colors (`Theme`), fonts (`AppFont`), shared components |
| `KitchenTales/Features` | Screens, one folder per area |
| `KitchenTales/Resources` | Asset catalog (icon, accent color) and the bundled fonts |
| `ShareExtension` | "Salvează în Bucătăria" in the Share sheet |
| `Widgets` | Widget extension: home and Lock Screen widgets, the cooking timers' Live Activity |
| `KitchenTalesTests` | Unit tests (Swift Testing) |
| `scripts` | Simulator picking and the Linux precheck for CI |

## C3 family navigation

The adult app uses three native tabs with independent navigation stacks. Azi contains
the meal plan and shopping shortcuts. Rețete owns browsing, filtering and creation.
Povești owns listening, the library and bedtime. Child mode has a separate listening shell.
The three landing pages follow the system appearance. The catalog under Profil shows
shared components and the C3 paper patterns in both appearances.

See the [milestone inventory and regression matrix](../docs/qa/ios-c3-milestone-1.md)
for the reference artwork and routing rules. The [Milestone 6 checklist](../docs/qa/ios-c3-milestone-6.md)
covers interrupted imports, partial refreshes, accessibility and remaining device checks.
The [Milestone 8 checklist](../docs/qa/ios-c3-milestone-8.md) covers the mini-player while
typing, with local XCUITest runs for shopping and search in the demo account.
The [Milestone 9 checklist](../docs/qa/ios-c3-milestone-9.md) covers family members,
invitation access, searching shared titles and retrying an individual change.
The [Milestone 10 checklist](../docs/qa/ios-c3-milestone-10.md) covers preferences,
voice samples, offline copies and the cookbook PDF export.
The [Milestone 11 checklist](../docs/qa/ios-c3-milestone-11.md) covers section headings,
adaptive collections, magazine actions, bookshelf contrast and Cover Flow alignment.

Fonts are Google Fonts static instances (SIL Open Font License), subset to Latin and Latin
Extended so they include ă â î ș ț.

### Layout rules

Every screen uses the same few values (`Design/Theme.swift`, `AppFont.swift`, `FamilyDesign.swift`):

- Spacing: 4, 8, 16, 24 or 32 pt; 8 inside a group, 24 between groups; 16 pt screen margins and card padding.
- Text: 28 page title, 20 section, 17 body, 15 details, 13 only for tiny labels. Bold titles, semibold
  buttons and values, regular reading text; longer paragraphs align left.
- Corners: `Theme.Radius` (12, 16, 24); an inner shape takes the outer radius minus the padding. Covers
  of 40 pt or less use 8.
- Buttons: `.ktPrimary` / `.ktSecondary` (stories: `StoryActionStyle`), 52 pt for the main action and 48 for the rest.
- Small photos in a grid or a row stand with their words on an ivory card (`photoCard()`, `PhotoCardWords`).
- In light mode the picture on top of Azi and Povești fades into clean paper and its words are in ink (`leadMelts`,
  `LeadMelt`); dark mode keeps white words on a shade.
- One shadow, `softShadow()`. Books, badges and sticky notes keep their own.
- The drawn paper (`paperGround()`, stories: `storyPaper()`) is the ground of every screen. Only the cook
  mode steps sit on a plain one, and the player on the blurred colours of its cover (`PlayerGround`).
- Movement: springs without bounce, a little of it only after a flick. What a finger drags stays under it and
  can be caught on its way (`CoverSwipe`, `PlayerQueue`, `PlayerSlide`), a page leaves the way it came, and dish
  photos grow into their recipe (`recipeZoomSource`). With Reduce Motion these fade or jump.
- Links set `zoomKey` on their label and the picture inside calls `zoomPicture`. A key is unique in the whole
  navigation stack, not only on its page. What a gesture removes or moves can be undone from the message
  (`KitchenModel.say(_:undo:)`; the editor covers that message, so it has its own `StepUndoBar`).
- Adding keeps one place: the ways to add a recipe open under their own row, the page shown while a recipe is
  read (`RecipeReadingView`) is laid out like the editor, the editor like the recipe page, and the picture over a
  new story grows to the whole screen while it is written (`StoryWorkshopPicture`).
- Settings used often open under their row (`ProfileFold`) and link to the full page. A badge page grows from its
  pin (`pinZoomSource`), and an earned pin turns under the finger (`PinTurntable`). Pins blend into the paper, so
  never group one or rotate it in 3D: its white square would show.
- Cook mode keeps its plain ground and big text. Its steps lie side by side (`CookPages`), the clock grows out of
  the timer's button, and the ingredients are pulled up from the buttons (`PullUpPanel`).
- The night screen and the end of kid mode share `NightSky` and `NightMoon`; the moon rises with the routine's
  steps. The parent's PIN grows out of the lock (`KidPinOverlay`), and rows with a grip use `DragSlots`.
- Short things are written where they are read (a name, a new folder, another appliance), not in an alert. A rule
  about an allergy keeps its own sheet, so a change can be given up.
- SF Symbols for interface icons, `basket` for shopping, and the word "Dosar" for a story folder.

## Building on a Mac (optional)

```sh
brew install xcodegen
cd ios && xcodegen generate && open KitchenTales.xcodeproj
```

## CI

The workflow runs on every push to a `claude/**` branch (and to `main`) that changes `ios/`, and
on pull requests from other branches. It first runs `scripts/precheck.py` on Linux (about 15
seconds), then on macOS builds the app and runs the unit tests on an iOS 18 iPhone simulator
(the app's minimum version; the runner boots it in about a minute, an iOS 26 one takes four to
five). DerivedData is cached between runs (file and folder dates are restored from git), so a
warm run takes about 4 minutes. The app is built before any simulator starts: while CoreSimulator
boots a device, the asset catalog step takes minutes instead of seconds. A `claude/**` branch is
not built again for its pull request: the push run's result shows on the PR. The run only
compiles and tests: no screenshots and no artifact uploads (visual checks are done by hand on an
iPhone). When it fails, the errors are in the job log of the build or test step; the build step
also prints its timing summary.

On demand only (Actions > iOS QA > Run workflow): **iOS QA** (`ios-qa.yml`) runs the XCUITest
walk in `KitchenTalesUITests` over every screen (over an hour). Results go to
`ios-screenshots/qa-<run>/`.

## Before pushing Swift without a Mac

Nobody here has a Mac, so the macOS job is the first compiler that sees the code. On
2026-11-10..12 almost every first run of a push failed, always on a real compile or test error.
Run `python3 ios/scripts/precheck.py` before every push (it catches 1 and 2 below), then go
through the rest by hand:

1. **Unique names.** Every non-private top-level type and every `.swift` file name must be unique
   in its target. Search before naming a new view (`grep -rn "struct StoryRow" ios/`), or make
   helper views `private`.
2. **Target membership.** A file listed for the Share extension in `project.yml` may only use
   types from files the extension also compiles, and never `UIApplication.shared`.
3. **Small expressions in views.** Keep string building out of view builders: no ternaries or
   nested interpolations inside `Text("…\(…)…")`, no `[a, b].compactMap{}.joined()` inline in an
   initializer argument. Move them into a `static func … -> String`. Split a view body over ~60
   lines into subviews. Give closures and generic views explicit types when they return
   different views (`AnyView`, `@ViewBuilder`, or a stored height) so nothing has to be inferred.
4. **Swift 6 concurrency.** `SWIFT_VERSION` is 6.0 with strict checking. Types that touch UI
   or shared state are `@MainActor`. A `static let` used off the main actor must be `Sendable`
   and outside a `@MainActor` type. Do not send non-Sendable values (`NSItemProvider`, closures)
   into a `Task` or across actors: do the work on the main actor or copy the value first.
5. **Tests.** When a change alters user-visible text or rules, update the expected values in
   `KitchenTalesTests` in the same commit, and check them against the web app's logic.
6. **Wait for green.** Push, wait for the iOS run on the branch to pass, and only then open the
   pull request or report the work as done.

## TestFlight

`.github/workflows/testflight.yml` archives the app, signs it and uploads it to TestFlight
whenever a change to `ios/` reaches `main` (or by hand: Actions › TestFlight › Run workflow).
No certificates live in the repo: the archive is signed for development through the App Store
Connect API key, then `scripts/appstore_signing.py` creates a distribution certificate and App
Store profiles for that run, the export re-signs every bundle with codesign's own designated
requirement, `altool` uploads the .ipa and the certificate is revoked at the end. Xcode's own
(cloud-managed) export does not work for this team: the certificate name "CATÁLIN SORIN" ends up
in the designated requirement with a differently encoded "Á" and App Store Connect rejects the
signature. Without the four secrets the job skips with a warning.

One-time setup:

1. In developer.apple.com › Certificates, Identifiers & Profiles › Identifiers, register the App
   Group `group.app.kitchentales`, then three App IDs, each with the App Groups capability set
   to that group: `app.kitchentales.ios` (the app), `app.kitchentales.ios.share` (the Share
   extension) and `app.kitchentales.ios.widgets` (widgets and Live Activity). The Keychain group
   shared by the app and the Share extension needs no capability.
2. In App Store Connect, accept the agreements, then *Apps › + › New App*: platform iOS, name
   "Bucătăria cu povești", bundle ID `app.kitchentales.ios`, SKU e.g. `kitchentales`.
3. *Users and Access › Integrations › App Store Connect API › Team Keys › +*, role **Admin**
   (needed for cloud-managed certificates). Download the `.p8` (only possible once).
4. In GitHub, *Settings › Secrets and variables › Actions*: `ASC_KEY_ID`, `ASC_ISSUER_ID`,
   `ASC_KEY_P8` (the whole file), `APPLE_TEAM_ID`.
5. *TestFlight › Internal Testing*: add a group with Sorin and Lori; both install TestFlight.

## Sign-in

The app talks to the same Cognito user pool as the web app, directly over its JSON API (no AWS
SDK, which would add minutes to every CI build). It signs in with SRP like Amplify does, so the
password never leaves the phone, handles the first sign-in with an invitation's temporary
password (NEW_PASSWORD_REQUIRED) and "Ai uitat parola?" (code by e-mail). Tokens are kept in the
Keychain and refreshed when they expire; without internet the saved session keeps the app open.
The family space comes from the `space-<id>` Cognito group, as on the web.

`KitchenTales/Resources/AuthConfig.json` holds the `auth` part of Amplify's
`amplify_outputs.json` (region, user pool ID, app client ID). These are public identifiers.
They point at the family user pool (`eu-central-1_mH3Vk6Rfm`) and its single app client, the one the web app uses (SRP and refresh flows, no client secret).

The SRP unit tests use vectors from `scripts/srp-vectors.py`, a Python reference checked
against pycognito.

## Siri, Shortcuts and Spotlight

`Features/Shortcuts/` holds App Intents: play a story (by name or the one started last), add to
the shopping list, read the list, "ce gătim azi", open the list. They show in the Shortcuts app
under Bucătăria and can go on the Action button or the Lock Screen. Siri has no Romanian voice,
so each phrase also exists in English; a Shortcut you name yourself ("Poveste de seară") works
with any Siri language. Stories and recipes are indexed in Spotlight after each refresh and the
index is cleared on sign-out. Actions that open a screen go through `AppCommands`, handled in
`SignedInRoot`.

## Share extension

`ShareExtension/` is "Salvează în Bucătăria" in the Share sheet (target `KitchenTalesShare`). It
reads a link, text or photo, runs the same `startImportRecipe` job as the editor and shows the card
from `Features/ShareIn/ShareCard.swift`, which the app also compiles (screens `-screen share-*`).
The sign-in is shared through the Keychain group `$(AppIdentifierPrefix)app.kitchentales.shared`
(both targets' entitlements). "Gata, lucrează în fundal" leaves the job in `PendingImports`; the
app saves it the next time it becomes active. A link with no recipe can be kept as a recipe in the
category "De încercat", and the server gives that AI use back (`refundAi`).

## Ora de culcare

`Features/Bedtime/`: settings per phone (Profil › Copilul › Ora de culcare), weekly local
notifications with "Începe acum" / "Peste 10 min" (`NotificationRouter`), the night screen
(`BedtimeNightView`: steps, tonight's stories, kid mode, dimmed screen), the Siri intent and a
Sleep Focus filter (`BedtimeFocusFilter`). Story jobs ask for background time and post "Povestea
e gata" when they finish while the app is in the background.

## Widgets and Live Activity

The `KitchenTalesWidgets` extension shares the app’s C3 palette and paper in
`Design/Paper.swift`. Its target bundles the pattern PNG directly and uses system fonts.
See the [Milestone 7 checklist](../docs/qa/ios-c3-milestone-7.md) for Xcode previews,
local tests and signed-device checks.

- **Povestea de diseară** (small, medium, Lock Screen): tonight's story as `Bedtime.tonight` picks
  it. “Ascultă” starts it without opening the app. An empty widget opens the stories home
  with `kitchentales://stories` and leaves playback alone.
- **Ce gătim azi** (small, medium, Lock Screen): today's plan and tomorrow's dish, or an idea from
  `TodayIdeas` with "Pune azi în plan" and "Altă idee". With no plan, the Lock Screen
  opens the week and the Home Screen opens the displayed suggestion, if any.
- **Lista de cumpărături** (round, Lock Screen): how many lines are left.
- **Cooking timers** (Live Activity, Lock Screen and Dynamic Island): started by `CookTimers` in
  Modul de gătit, with Pauză / Continuă, +1 min and "Pasul N" once a timer has rung. The content
  goes stale at the first end time, which is how the card turns to "Gata" with the app asleep.

The widgets never call the server. The app writes `WidgetSnapshot` and small JPEG copies of the
covers and photos into the App Group `group.app.kitchentales` (`Features/Widgets/WidgetSync.swift`)
whenever the stories, the plan, the list or the bedtime change, and when it goes to the
background; the timelines also refresh after midnight and every hour. The files in
`Features/Widgets/Shared` are compiled into both targets. The buttons' intents are
`AudioPlaybackIntent` or `LiveActivityIntent`, which iOS runs in the app's process (starting it in
the background if needed), where `WidgetBridge` carries them out; "Altă idee" only bumps a counter
in the App Group and runs in the widget. In an unsigned simulator build there is no App Group, so
the app keeps the copy in its own Application Support folder.

Signing: the App Group and the new bundle ID `app.kitchentales.ios.widgets` are registered by
Xcode's automatic signing in the TestFlight job (`-allowProvisioningUpdates` with the Admin API
key). If that ever fails, add the App Group under developer.apple.com › Identifiers and enable it
for `app.kitchentales.ios` and `app.kitchentales.ios.widgets`.
