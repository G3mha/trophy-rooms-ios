# Catalog Model Plan 4: Port the iOS app to the new API

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every screen of the iOS app runs on the new catalog API, built in the "let the art do it" look. That means the Game screen with releases and runs, the library as runs, the collection as copies, an add-a-copy flow that scans barcodes and creates products, product screens, and admin. It ships at launch.

**Architecture:**
- Work happens on branch `catalog-model` in the worktree `~/Developer/trophy-rooms/trophy-rooms-ios-catalog`, never on `main`.
- Every task starts by merging `origin/main`, so the iOS restyle keeps flowing in.
- GraphQL lives in Swift string literals. A checker script validates every literal against the backend's committed `schema.graphql`, because iOS has no codegen and a renamed field would otherwise decode as `nil` at runtime.
- New screens use the restyle's `Theme` and shared components.

**Tech Stack:** Swift, SwiftUI (iOS 26), Supabase Swift client, VisionKit for barcode scanning. Checks are `swiftc -typecheck` and Swift Testing, run by the owner with Cmd+U.

**Spec:**
- The model: `~/Developer/trophy-rooms/trophy-rooms-backend-catalog/docs/superpowers/specs/2026-12-08-catalog-model-design.md` and that repo's `CLAUDE.md`
- The look: `docs/superpowers/specs/2026-12-11-ios-redesign-design.md` and `.claude/skills/trophy-rooms-design/SKILL.md`
- Per-operation mapping, models, screens and gaps: `docs/superpowers/plans/2026-12-11-catalog-model-4-api-mapping.md`
- The web port settled the same features first. Follow its rulings unless iOS has a reason to differ: `~/Developer/trophy-rooms/trophy-rooms-web-catalog/docs/superpowers/plans/2026-12-11-catalog-model-3b-rulings.md`

## Global Constraints

**Branch and worktree**
- Work only in `~/Developer/trophy-rooms/trophy-rooms-ios-catalog`, on branch `catalog-model`.
- Never commit to `main` or touch the shared checkout `trophy-rooms-ios`, where other sessions edit.
- Push `origin catalog-model` at the end. Never merge.
- The iOS restyle sessions own `main` and the look.

**Merge main first**
- Every task starts with `git fetch origin && git merge origin/main`.
- Resolve conflicts by keeping the restyle's markup and this branch's data code.
- Never change a shared component's init or delete one without telling the controller, who tells the restyle session. That covers anything in `Views/Components`, `Theme.swift`, `ButtonStyles`, `TierProgress`, `CoverShelf`, `ActivityFeedRow`, `AchievementRow` and `GameCoverCell`.

**The look**
- New and ported code uses `Theme`, `Hairline()`, `.buttonStyle(.primary / .secondary / .ghost)`, `TierProgress`, `CoverShelf`, `ActivityFeedRow`, `AchievementRow(earnedAt:)` and `TierBadge`.
- Never use `Cabinet.*`, `.borderedProminent`, or light glyphs on a light accent fill.
- Use SF Symbols, sentence-case labels and no em dashes in UI copy. Show each number once.

**Checking the code**
- Never run `xcodebuild` and never boot a simulator.
- Each task ends with `scripts/typecheck.sh`, which Task 2 adds. It runs `xcrun -sdk iphoneos swiftc -typecheck` over every Swift file in `Trophy Rooms/` against the newest `~/Library/Developer/Xcode/DerivedData/Trophy_Rooms-*` build products, as the owner's memory note describes. It must show 0 errors; the usual ~270 concurrency warnings are fine.
- Each task also runs `scripts/check-graphql.mjs` (Task 2), which must show 0 errors for every document the task touched.
- Pure logic, such as the selected release, the run label, the `playedOn` line and the add-copy steps, gets Swift Testing tests. These are typechecked the way the memory note shows, and the owner runs them with Cmd+U at milestones.

**Commits and phone checks**
- On this branch, commit each task after its typecheck and its review. This is the owner's decision of 2026-12-11.
- The owner checks on their iPhone at three milestones: after Task 5 (game and library), after Task 6 (collection), and after Task 9 (the end). The controller asks for each one and records what the owner finds.
- Commit by explicit path, small conventional commits, no attribution lines.

**Talking to the new API from the phone**
- Debug builds can point at the catalog API on the owner's Mac (Task 2).
- Release builds keep the production default in `NetworkService`. Never change it.
- Never sign in with real credentials yourself, and never point anything at production.

**Data rules (same as the web)**
- Ticks go to a run with `setRunAchievement`, and the server's `earnedAt` and progress are kept.
- The first tick on a release starts one run through one shared start, so it can't create two.
- `Release.myTrophy` is selected only on the one selected release.
- Game links go by slug, never by title or a family id.
- Signed out, the app never sends an auth-only query.
- A failed write shows an error and leaves the state as the server last returned it.

## Review Focus

- **Several runs of one release.** Ticking goes to the selected run, and switching runs shows that run's ticks. A replay never shows the first run's trophy as its own. Task 3 pins this in tests.
- **A brand-new player.** Every signed-in screen shows its empty state, with no crash and no endless spinner. Tasks 3 to 7 each check this.
- **A renamed field.** The checker and non-optional decoding, wherever the schema says non-null, make a mismatch fail loudly instead of decoding as `nil`. This is the bug behind today's `ActivityEntry.gameFamilyId`, which is always `nil`. Task 2 builds the checker, and every task runs it.
- **Signed-out browsing.** The Game, product, DLC, profile, catalog and search screens all work signed out. Tasks 3, 4, 6 and 7 check this.
- **Camera denied.** If the user refuses camera access, the add-a-copy flow still works by typing a barcode or searching. Task 6 tests the denied state.

---

### Task 1: Backend additions for iOS

**Files:** in `~/Developer/trophy-rooms/trophy-rooms-backend-catalog`, branch `catalog-model`: the Run, Copy and search types, the verify scripts, and `schema.graphql`.

**Interfaces:**
- **Produces:**
  - `Run.createdAt: DateTime!`, which is public.
  - `Run.updatedAt: DateTime`, owner-only, `null` for other viewers. The activity feed was changed to keep "when edited" private; this doesn't undo that.
  - `Copy.createdAt: DateTime!` and `Copy.updatedAt: DateTime!`.
  - `GlobalSearchItem.releaseYear: Int` and `GlobalSearchItem.platformSlugs: [String!]!`, filled for GAME and RELEASE items and empty or null for others.
- **Only if the Prisma model already has the column (no migrations):**
  - `games(type: GameType)`, when `Game` has a type field.
  - `slug` and `promotionalPictures` on the platform inputs, when `Platform` has those columns.
  - If a column is missing, write in the report that the iOS feature is dropped.

- [ ] **Step 1:** Write the failing checks in the verify script that owns each type:
  - another viewer sees `Run.updatedAt` as `null`, and the owner sees it
  - search items carry year and platforms
- [ ] **Step 2:** Implement, run `schema:print`, lint, build, and every `verify-*` on trophy_test. Commit, one commit per field group, and push `origin catalog-model`.

### Task 2: iOS foundation

**Files:**
- Create: `scripts/typecheck.sh`, `scripts/check-graphql.mjs`, the new model files under `Trophy Rooms/Models/`, `Trophy Rooms/Network/RunTick.swift`
- Modify: `Trophy Rooms/Network/NetworkService.swift` (Debug override only), and the Debug build settings or Info.plist entry the override needs
- Delete: nothing yet. Old models stay until the screens that use them are ported.

**Interfaces:**
- **Produces:**
  - **`scripts/typecheck.sh`** prints the error count and exits non-zero on any error.
  - **`scripts/check-graphql.mjs`** finds every GraphQL literal in `Trophy Rooms/`, using the `"""…"""` blocks that hold `query`, `mutation` or `fragment`. It resolves fragments the same way the Swift code composes them, validates each document with graphql-js against `../trophy-rooms-backend-catalog/schema.graphql`, and lists the errors by file and operation. Use `graphql` from the backend checkout's `node_modules` rather than adding node to this repo. Print the count of documents that are still on the old schema, so later tasks can watch it fall to 0.
  - **Debug API override.**
    - In Debug builds only, `NetworkService` reads an override URL, for example a `GRAPHQL_URL` scheme environment variable or a Debug-only Info.plist value.
    - Allow plain-http local networking in Debug only.
    - Release must still resolve to the production default.
    - Write the owner's steps in the report: start `catalog-api` on the Mac, find the Mac's LAN IP, set the URL, build to the phone.
  - **Models.** New Codable models for the catalog, following mapping §3: `CatalogGame`, `Edition`, `Release`, `ReleaseDate`, `Product`, `Copy`, `Run`, `RunAchievement`, `Trophy`, `PublicUser`, `DLC` and `AchievementSet`, plus the enums (`RunStatus`, `PlayMethod`, `RunSubscription`, `ProductFormat`, `Region`, `ItemCondition`).
    - Name them so they don't clash with old models that screens still use.
    - Decode non-optional wherever the schema says non-null.
  - **`RunTick`** is an observable helper: `tick(achievementId, earned, runId)` returns the trophy. Alongside it sits a shared `startRun(releaseId)` that can't create two runs at once. It keeps the server's dates and reports errors. It replaces `TrophyTick`, which stays until Tasks 3 and 7 move off it.
  - **`Route`** is a navigation enum for Game (slug, release?, run?), Product (id), DLC (id, release?) and User (id). Every link uses it.

- [ ] **Step 1:** Merge `origin/main`, then write the two scripts. Run the checker to record the baseline.
- [ ] **Step 2:** Add the models, `RunTick`, `Route` and the Debug override. Write Swift Testing tests for the model decoding (a fixture JSON per model) and for the shared start's single-flight guard.
- [ ] **Step 3:** Typecheck, plus the test-file typecheck. Commit by concern.

### Task 3: The Game screen

**Files:**
- Replace: `GameFamilyView.swift`, `GameFamilyRouter.swift` and `GameDetailView.swift` with one Game screen reached by slug
- Delete: `ScreenshotGalleryView.swift`, since the new import has no screenshots

**Interfaces:**
- **Consumes:**
  - `game(slug:)` with editions, releases, relations, DLC, `trophyHolders`, `achievementCount` and `trophyCount`
  - `release(id:) { gatingAchievementSets achievementSets { achievements { earnedPercent } } myTrophy }`
  - `myRuns(gameId:)`, `myCollection`, the buylist add and remove calls, and `RunTick`
- **Rules (the same as the web Game page):**
  - **Selected release:** the route's release, else the release of the viewer's most recently updated run that isn't dropped, else the first-released release. If release dates tie, the default Edition's release wins.
  - **Release picker:** lists `platform · edition`, grouped by edition.
  - **Lists:** gating lists come first, then the others, marked "Doesn't count toward the trophy". Rarity comes from `earnedPercent`. `AchievementRow` gets the selected run's `earnedAt`.
  - **Ticking:** no tick boxes when signed out. The first tick starts a PLAYING run on the release's own platform, NATIVE. When the viewer has several runs, a run switcher appears. A run's label is "Run N", ordered by start date and then id.
  - **Your play:** the viewer's runs. Editing a run opens the run editor from Task 5; until Task 5 lands, show a status menu backed by `updateRun`. Show the trophy date once.
  - **Your copies:** read-only. Task 6 adds "Add to collection".
  - **Also on the screen:** holders, relations ("Remake of", "Based on" and the reverse), and DLC rows linking to the DLC route with the selected release.

- [ ] **Step 1:** Merge main, then build the screen.
- [ ] **Step 2:** Write Swift Testing tests for the selection rules: the release default and its tie-break, the run order and labels, and which run holds the trophy.
- [ ] **Step 3:** Typecheck, and run the GraphQL checker on this screen's documents. Commit by concern.

### Task 4: Home, catalog and search

**Files:** `HomeView.swift` (the shell, `GamesGridTab` and `GameFiltersSheet`), `GlobalSearchViewModel.swift` and its result rows, and the browse and filter view models.

**Interfaces:**
- **Consumes:**
  - `games(first, after, search, platformSlug, orderBy, hasAchievements[, type])` and `popularGames(limit: 6)`
  - `recentTrophyActivity`
  - `globalSearch` with `releaseYear` and `platformSlugs` (Task 1)
- **Rules:**
  - The grid is one cell per Game. Sorts map onto `GameOrderBy`. While searching with no sort picked, results rank by relevance ("Best match").
  - **The home shelves** sit above the Games grid, as the owner asked:
    - "Popular this week" is a `CoverShelf` fed by `popularGames`.
    - "Recent platinums" is a list of `ActivityFeedRow`s from `recentTrophyActivity`, linking to the Game at the release.
  - The leaderboard and activity tabs are the restyle's files. This task rewires only their data where it fails on the new schema.
  - Search rows link through `Route`.

- [ ] **Step 1:** Merge main and rewire. Typecheck and run the checker. Commit by concern.

### Task 5: Runs: library, run editor and journal

**Files:** `LibraryView.swift`, `LibraryViewModel.swift`, `StatusPickerSheet.swift` (replaced by the run editor), `PlayJournalView.swift`, `LogPlaySheet.swift` and their view models.
- Create: `RunEditorSheet.swift`

**Interfaces:**
- **Consumes:**
  - `myRuns`, `createRun`, `updateRun` and `deleteRun`
  - `platforms { compatibleWith }`
  - `myPlaySessions`, `logPlaySession`, `updatePlaySession` and `deletePlaySession`
  - `myCollection`, for the copy picker
- **Run editor:** status, device, method, subscription, copy, start and finish dates, and notes.
  - **Device:** suggests from `compatibleWith`, but never blocks a pick.
  - **Method:** NATIVE preselected when the device equals the release's platform.
  - **Copy:** offers only copies whose product holds the release. Changing the game or release resets device, method and copy.
  - **Dates:** a picked day is saved as 00:00 UTC and shown back in UTC.
  - **Delete:** asks first: "Its ticks and logged sessions go with it."
- **Library:** runs in status tabs. A release can appear twice. Each row reads "on <device>, <method>" when the device differs or the method isn't native. A row opens the Game route with its release and run. Sorts use `Run.createdAt` and `updatedAt` (Task 1), on the client.
- **Journal:** a session belongs to a run. Logging one picks a run or starts one in the editor. A failed load shows an error and a retry; it never shows an empty state.
- Wire the run editor into the Game screen's "Your play" (Task 3), replacing its status menu.

- [ ] **Step 1:** Merge main and build these screens.
- [ ] **Step 2:** Write Swift Testing tests for the editor's reset and its method preselect, and for the UTC date round trip.
- [ ] **Step 3:** Typecheck and run the checker. Commit by concern.

**Milestone 1, the owner's phone check.** The controller asks the owner to build `catalog-model` to the phone with the Debug override pointed at `catalog-api`, then sign in and try Game, Home, Library and Journal. The findings become a fix round before Task 6.

### Task 6: Collection, adding a copy, products, buylist and sell list

**Files:** `CollectionView.swift` (with its Buylist and Sell List tabs) and its view models.
- Replace: `AddToCollectionSheet.swift`, `ConvertToCollectionSheet.swift`, `BundleDetailView.swift` and the bundle models.
- Create: `AddCopyFlow.swift`, `BarcodeScannerView.swift`, `ProductFormView.swift`, `ProductView.swift`

**Interfaces:**
- **Consumes:**
  - `myCollection`, `addCopy`, `updateCopy` and `removeCopy`
  - `productByBarcode`, `products(search | releaseId | platformSlug)` and `product(id)`
  - `createProduct`, `updateProduct` and `setProductImage`
  - `myBuylist`, `addToBuylist`, `removeFromBuylist` and `buylistStats`
  - `mySellList`, `addToSellList`, `updateSellListItem`, `removeFromSellList` and `markAsSold`
- **Add a copy:**
  1. Find the product by scanning, typing a barcode, or searching.
  2. Create the product if it's missing. The release comes prefilled. Box photos come from PhotosPicker or the camera and upload to the `product-images` bucket at `<productId>/<side>-<uuid>.jpg`, through the Supabase client the avatar upload uses. Then call `setProductImage`. Keep each photo under 5 MB. A failed upload still creates the product and says the photos can be added later.
  3. Fill in the copy's details.
- **Scanning:** VisionKit `DataScannerViewController` for EAN and UPC. Add the camera permission string to the Debug and Release Info.plist settings: "Trophy Rooms uses the camera to scan a game's barcode." When the camera is denied or unavailable, show the typed-barcode field instead.
- **Duplicates:** a product can't be created twice by a double tap or a "Back" after creating.
- **Product screen:** box art, releases (each linking to its Game route), DLC, the viewer's copies, and the buylist button. The editor appears for the creator and for TRUSTED and ADMIN users, and can remove a photo after confirming.
- **Buylist:** items are a Release or a Product. "Mark as purchased" opens the add-a-copy flow, then removes the item, which is two calls, as on the web.
- **Sell list:** items are copies. Sorts run on the client, because the list isn't paged. Condition comes from the copy. The old `conditionNotes` field is dropped.
- **Game screen:** gets "Add to collection" (from Task 3).

- [ ] **Step 1:** Merge main and build.
- [ ] **Step 2:** Write Swift Testing tests: the flow's steps and its duplicate guard, the photo size and type rule, and the denied-camera fallback.
- [ ] **Step 3:** Typecheck and run the checker. Commit by concern.

**Milestone 2, the owner's phone check.** Scan a real game's barcode, add a copy, create a product with photos, use the buylist and use the sell list.

The bucket policy is applied only at launch, so a real photo upload may fail now. The flow must handle that cleanly.

### Task 7: DLC, trophy room, profiles, activity and leaderboards

**Files:** `DLCDetailView.swift`, `TrophyRoomView.swift`, `UserProfileView.swift` and `ProfileDetailsViews` (data only, keeping the restyle's markup), the activity and leaderboard data, `EditProfileView` (showcase candidates), `AccountView` (delete text) and their view models.

**Interfaces:**
- **Consumes:**
  - `dlc(id) { game releases achievementSets }`, ticking through `RunTick` in the run of the selected release
  - `User.trophyCount`, `achievementCount`, `gamesPlayedCount` and `stats`. `completionRate` runs 0–100.
  - `userRuns`, `myTrophies`, `activityFeed`, `recentRunActivity`, the leaderboards and `setProfileShowcase`
- **Rules:**
  - **Profiles:** in-progress runs come from `userRuns`. Never show another player's private run fields.
  - **Feed:** run events say "started playing" (dated by createdAt) or "completed". Tell the controller before changing `ActivityFeedRow`'s init; the controller tells the restyle session.
  - **Showcase:** candidates follow the server's eligibility rules, the same as the web's.
  - **Account:** the delete text matches the web's privacy wording. Products you added stay without your name, and their photos are deleted.

- [ ] **Step 1:** Merge main and rewire. Write tests for the stats formatting.
- [ ] **Step 2:** Typecheck and run the checker. Commit by concern.

### Task 8: Admin

**Files:** every view under `Views/Admin/`, `Network/Admin*API*.swift` and the admin view models.

**Interfaces:**
- **Consumes:** the same admin API the web port uses (its Plan 3b Task 9):
  - the catalog deletes, which refuse with a message
  - `updatePlatform` and `deletePlatform`, plus the PlatformRelease create, update and delete
  - `setCompatibility`
  - `achievementSets(gameId, search)`, with `type` updates (ADMIN only, refused on PRIVATE lists) and `dlcId` set at create only
  - `DLC.soldForReleases` for "Sold for"
  - `createProduct`, `updateProduct`, `deleteProduct` and `mergeProducts`
  - `setUserRole`
- **Rules:**
  - **Paging:** cursor-based, with "Load more".
  - **Dropped:** bulk mutations (loop on the client instead) and the IGDB import, which the web doesn't have either.
  - **CSV achievement import:** skips titles already in the list, checked on the client, and reports created and skipped counts.
  - **Refusals:** a refused delete shows the API's message.

- [ ] **Step 1:** Merge main and rewire, one commit per admin area. Typecheck and run the checker.

### Task 9: Cleanup, the full check and milestone 3

- [ ] **Step 1:** Merge main.
- [ ] **Step 2:** Delete every model, API file and view that nothing uses any more, including the old `TrophyTick`. The checker shows 0 documents on the old schema, and the typecheck shows 0 errors.
- [ ] **Step 3:** Make sure no port-owned screen uses `Cabinet`, and tell the restyle session. It deletes `Cabinet`, Anton and Yellowtail only after this branch stops using them.
- [ ] **Step 4:** Check the privacy manifest (`PrivacyInfo.xcprivacy`). The camera use is on-device. Add whatever the new upload paths need.
- [ ] **Step 5: Milestone 3, the owner's full phone pass.** Tell the owner which routes and flows to try, then fold their findings into a fix round.
- [ ] **Step 6:** Push `origin catalog-model`.

## Calls Claude made writing this plan

- **Backend gaps:**
  - Expose run and copy timestamps, keeping `Run.updatedAt` owner-only so editing a private field stays private.
  - Add year and platforms to search rows.
  - Add the type filter and platform slug and pictures only if the columns exist.
- **Dropped:** screenshots (no source), bulk mutations, the IGDB import, `allDlcs`, the sell list's `conditionNotes`, and DLC price and date. Each is gone on the web too, or has no source in the new import.
- **Following the web:** the first tick starts a run, and "Mark as purchased" is two calls.
- **Barcode scanning:** VisionKit's `DataScannerViewController`, with typed entry as the fallback when the camera is denied.
- **Commits and checks:** commits per task and phone checks at three milestones, as the owner chose on 2026-12-11.
- **The checker:** `check-graphql.mjs` stands in for codegen, so a renamed field can't fail silently.
