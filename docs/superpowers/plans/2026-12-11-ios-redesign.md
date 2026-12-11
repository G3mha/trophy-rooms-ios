# iOS Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the iOS app the website's "let the art do it" look. That means the tokens, the display font, the `Cabinet` shim, the restyled shared components, and the screens this project owns, all on `main`, before and alongside the catalog port.

**Architecture:**
- Part 1 (Tasks 1 to 10) is the prep, the foundation and the shared components. It must be on `main` before the catalog session's iOS port (Plan 4) cuts its worktree, which is probably around 2026-12-12. Task 10 ends by messaging that session with the final inits.
- Part 2 (Tasks 11 to 15) rebuilds the screens this project owns and writes the iOS design skill.
- Every task is checked on the owner's iPhone before its commits land.

**Tech Stack:** Swift 5, SwiftUI, iOS 26 target, Xcode file-system-synchronized groups, fontTools 4.56 (already installed) for the font cut.

**Spec:** `docs/superpowers/specs/2026-12-11-ios-redesign-design.md` (commit d7336e6). It holds the decisions and the reasons. This plan holds the order, files, names and checks. Read both.

## Global Constraints

- **Repo:** `~/Developer/trophy-rooms/trophy-rooms-ios`, branch `main`. Never switch branches, never `git stash`, never run `xcodebuild`.
- **Shared checkout.** Other sessions edit here, so commit only this plan's files, from a private index. Check that `git diff --cached --name-only` prints nothing first:

  ```sh
  export GIT_INDEX_FILE=/private/tmp/claude-501/s/230186587217/scratchpad/ios-idx   # any scratch path
  old=$(git rev-parse HEAD)
  git read-tree HEAD
  git update-index --add --cacheinfo 100644,$(git hash-object -w "<file>"),"<file>"   # once per changed or new file
  git update-index --remove "<file>"                                                  # once per deleted file
  new=$(git commit-tree -p $old -m "<message>" $(git write-tree))
  git update-ref refs/heads/main $new $old
  unset GIT_INDEX_FILE
  git reset -q -- <files>
  git show --stat $new      # must list only your files
  ```

  Push with `git push origin main` after the task's last commit.
- **Commits:** small conventional commits (`style:`, `refactor:`, `feat:`, `chore:`, `docs:`), one logical change each, with no attribution lines. Hold every commit until the owner confirms the task on their phone.
- **Type-check gate** (run from the repo root, after every code step):

  ```sh
  P=$(ls -td ~/Library/Developer/Xcode/DerivedData/Trophy_Rooms-*/Build/Products/Debug-iphoneos ~/Library/Developer/Xcode/DerivedData/Trophy_Rooms-*/Index.noindex/Build/Products/Debug-iphoneos 2>/dev/null | head -1)
  files=(); while IFS= read -r -d '' f; do files+=("$f"); done < <(find "Trophy Rooms" -name "*.swift" -print0)
  xcrun -sdk iphoneos swiftc -typecheck -target arm64-apple-ios26.0 -swift-version 5 -I "$P" -F "$P/PackageFrameworks" "${files[@]}" 2>&1 | grep "error:"
  ```

  - Expected: no output. Concurrency warnings are normal, and the grep hides them.
  - If it prints `cannot load module ... built with SDK`, Xcode's cached modules are older than the installed SDK. On 2026-12-11 they were built with 27.1 and the SDK is 27.2. Ask the owner to build once in Xcode (Cmd+B), then rerun.
- **Phone check:** after the gate passes, run `open "Trophy Rooms.xcodeproj"` and ask the owner to build to their iPhone and open the screens the task lists. Two adjacent tasks may share one check. Each check should take the owner a couple of minutes.
- **Files:** new files go in existing folders (`Trophy Rooms/`, `Views/`, `Views/Components/`). Don't edit `project.pbxproj`.
- **Ownership:** don't change layout in files the catalog port owns (spec, "Who owns what"). The only edits allowed there are the ones a task names: the Task 1 deletions and moves in `HomeView.swift`, and the Task 4 `.borderedProminent` swap.
- **Rules from the spec, applied everywhere you touch:**
  - colors come only from `Theme`
  - no gradients, glass, blur or shadows in our own content
  - mixed-case headings
  - SF Symbols only
  - no em dashes in UI strings, and sentence-case labels
  - each number shown once
  - Dynamic Type through `relativeTo:`
  - VoiceOver labels kept
  - Reduce Motion respected
  - 44pt hit targets
- **The logo and `TrophyRoomsIcon.icon` are never touched.**

## Review Focus

- **Port-owned screens after the shim (Task 3):** no text becomes unreadable. That includes a light label on a fill that's now `text`, `Cabinet.inkOn` badges, and `.borderedProminent` labels. Task 3's sweep and Task 4's swap cover this, and the phone check opens the Library, Collection and a game page.
- **The largest accessibility text size:** the profile header, the leaderboard rows and the section headings wrap or truncate. They never overlap, and the heading and its count stay on one row. Tasks 11 and 12 check this at Settings > Accessibility > Larger Text, at maximum.
- **Missing art:** a nil or failed cover URL, or a nil avatar URL, shows the first-letter placeholder or the initials. It never shows an empty box or a gray SF Symbol. Tasks 6, 10 and 12 check this.
- **Empty data:** an empty leaderboard, an empty activity feed, or a profile with no pinned lists shows the empty state or hides the section. There's never a heading with nothing under it. `CoverShelf` with no entries renders nothing. Tasks 10, 11 and 12 check this.
- **Signed out:** the profile, the leaderboard, the activity tab and search all render. The nav bar shows "Sign in", and trophy rows have no tick control. Tasks 8, 9 and 11 check this.

---

# Part 1: prep, foundation and shared components

### Task 1: Prep (dead code out, Home split)

**Files:**
- Delete: `Trophy Rooms/Views/LeaderboardView.swift`, `ActivityView.swift`, `BuylistView.swift`, `StatsView.swift` and `BundlesView.swift` (all under `Views/`)
- Modify: `Trophy Rooms/Views/HomeView.swift`
- Create: `Trophy Rooms/Views/HomeLeaderboardTab.swift`, `Trophy Rooms/Views/HomeActivityTab.swift`

**Interfaces:**
- Produces:
  - `LeaderboardTab(viewModel: LeaderboardViewModel)` and `ActivityTab(viewModel: ActivityViewModel)`, now internal, in their own files.
  - `HomeView.swift` keeps `HomeView`, `GamesGridTab` and `GameFiltersSheet`, which belong to the port.

- [ ] **Step 1: Confirm the dead code is dead**

  Run from `Trophy Rooms/`:

  ```sh
  for n in LeaderboardView ActivityView BuylistView StatsView BundlesView BuylistItemRow PriorityBadge ItemTypeBadge GlobalSearchResultsView SearchResultRow GameRowView GroupedGameRowView; do grep -rlw "$n" . | grep -v -e "Views/$n.swift" -e "Views/BuylistView.swift" -e "Views/HomeView.swift" ; done
  ```

  Expected: no output. If a file is listed, stop and report it to the controller, because the spec's dead-code claim would be wrong.

- [ ] **Step 2: Delete the five files.** Then remove `HomeView`'s search branch:
  - the `globalSearchViewModel` state, `isSearching`, the `if isSearching { … } else { … }` (keep the else body as is), and the `.onChange(of: searchText)` that calls `globalSearchViewModel`
  - `GlobalSearchResultsView`, `SearchResultRow`, `GameRowView` and `GroupedGameRowView`

  Keep `searchText` itself, because the port's `fetchGames` calls pass it.

- [ ] **Step 3: Move the tabs.**
  - Lines from `// MARK: - Leaderboard Tab` through `RankBadge` move to `HomeLeaderboardTab.swift`. That's `LeaderboardTab`, `LeaderboardSectionContent`, `LeaderboardEmptyState`, `LeaderboardTypeChip`, `LeaderboardPreview`, `LeaderboardRow`, `FastestCompletionsPreview`, `FastestRow` and `RankBadge`.
  - The `// MARK: - Activity Tab` block and everything from `// MARK: - Activity Section Content` through `ActivityRow` move to `HomeActivityTab.swift`.
  - Each new file gets `import SwiftUI`.
  - Drop `private` only from `LeaderboardTab` and `ActivityTab`, the two types `HomeView` references.
  - Nothing else changes, not even whitespace inside the moved bodies.

- [ ] **Step 4: Run the type-check gate.** Expected: no output.

- [ ] **Step 5: Phone check.** Home's three tabs swipe and load. The Search tab finds a game. The Collection tab's Buylist still works.

- [ ] **Step 6: Commit** after the owner confirms, then push:
  - `chore: delete five unreachable screens` (the 5 deletions)
  - `chore: drop Home's unreachable search branch` (`HomeView.swift`, search parts only)
  - `refactor: move Home's leaderboard and activity tabs into their own files` (`HomeView.swift` and the two new files)

  The private index lets the second and third commits carry `HomeView.swift` states. If splitting them is impractical, fold them into one `refactor:` commit and say so in the report.

- [ ] **Step 7:** Message the catalog session (`Steam account login integration`) that Task 1 has landed. `HomeView.swift` now holds only the port's code.

### Task 2: Display font and tokens

**Files:**
- Create: `Trophy Rooms/ArchivoExpandedDisplay.ttf`, `Trophy Rooms/Archivo-OFL.txt`, `Trophy Rooms/Theme.swift`
- Modify: `Info.plist` (repo root): add `<string>ArchivoExpandedDisplay.ttf</string>` to `UIAppFonts`, and keep Anton and Yellowtail
- Modify: `Trophy Rooms/TrophyRoomsApp.swift` (the debug font check only)

**Interfaces:**
- Produces, in `Theme.swift`:

  ```swift
  enum Theme {
      static let bg, surface, line, lineStrong, text, text2, text3: Color
      static let bronze, silver, gold, platinum, destructive: Color
      static let displayFontName: String          // "ArchivoExpandedDisplay"
      static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font
      static func displayUIFont(_ size: CGFloat) -> UIFont   // falls back to .systemFont(ofSize: size, weight: .semibold)
  }
  struct Hairline: View   // full-width 1pt rectangle filled with Theme.line
  ```

- [ ] **Step 1: Ask the owner before downloading.** Say: "I'd like to download two files from the google/fonts GitHub repo (ofl/archivo/): `Archivo[wdth,wght].ttf` (658,596 bytes) and `OFL.txt` (4,388 bytes), the Archivo font and its open font license. OK?" Wait for a yes.

- [ ] **Step 2: Download into a new empty directory** in the scratchpad, for example `<scratch>/archivo-dl/`. Use `https://raw.githubusercontent.com/google/fonts/main/ofl/archivo/Archivo%5Bwdth%2Cwght%5D.ttf` and `.../ofl/archivo/OFL.txt`.

- [ ] **Step 3: Cut the static instance and rename it,** with a script kept outside the download directory:
  - `fonttools varLib.instancer "<dl>/Archivo[wdth,wght].ttf" wdth=125 wght=560 -o "<scratch>/ArchivoExpandedDisplay.ttf"`
  - Then, with `python3 -I` and fontTools' `name.setName` on every platform record, set:
    - IDs 1, 4 and 16 to `Archivo Expanded Display`
    - IDs 2 and 17 to `Regular`
    - ID 6 to `ArchivoExpandedDisplay`

    Remove ID 25 if it's present, and save.

- [ ] **Step 4: Verify the font file.** Run:

  ```sh
  python3 -I -c "
  from fontTools.ttLib import TTFont; f=TTFont('<scratch>/ArchivoExpandedDisplay.ttf')
  assert 'fvar' not in f, 'still variable'
  assert f['name'].getDebugName(6)=='ArchivoExpandedDisplay'
  assert f['OS/2'].usWeightClass==560, f['OS/2'].usWeightClass
  assert f['OS/2'].usWidthClass==7, f['OS/2'].usWidthClass
  print('ok')"
  ```

  Expected: `ok`. Copy the TTF and `OFL.txt` (as `Archivo-OFL.txt`) into `Trophy Rooms/`.

- [ ] **Step 5: Write `Theme.swift`** with the spec's values exactly:
  - bg `#0b0b0c`, surface `#121214`, line white 0.08, lineStrong white 0.14
  - text `#edebe7`, text2 `#a19f9a`, text3 `#858380`
  - bronze `#c08552`, silver `#a9adb3`, gold `#d9b25f`, platinum `#c6dcea`, destructive `#e5534b`

  Write each as `Color(red: 0x0b/255, …)`, and put the hex in a comment. `display` wraps `Font.custom(displayFontName, size:relativeTo:)`.

- [ ] **Step 6: Add a debug self-check** to `TrophyRoomsApp.init()`:

  ```swift
  assert(UIFont(name: Theme.displayFontName, size: 17) != nil, "ArchivoExpandedDisplay.ttf isn't registered in UIAppFonts")
  ```

- [ ] **Step 7: Run the contrast check** (the expected values were measured on 2026-12-11):

  ```sh
  python3 -I -c "
  L=lambda h:(lambda c:0.2126*c[0]+0.7152*c[1]+0.0722*c[2])([x/12.92 if x<=0.03928 else ((x+0.055)/1.055)**2.4 for x in [int(h[i:i+2],16)/255 for i in (0,2,4)]])
  bg=L('0b0b0c')
  for h in ['edebe7','a19f9a','858380','c08552','a9adb3','d9b25f','c6dcea','e5534b']: r=(L(h)+0.05)/(bg+0.05); assert r>=4.5,(h,r)
  print('ok')"
  ```

  Expected: `ok`. The lowest are text3 at 5.2 and destructive at 5.31.

- [ ] **Step 8: Run the type-check gate.** Then do the phone check: the app launches in a Debug build, which means the assert passed. Nothing should look different yet.

- [ ] **Step 9: Commit** after the owner confirms:
  - `chore: bundle Archivo Expanded for display type` (TTF, OFL, `Info.plist`)
  - `feat: add the redesign's color and type tokens` (`Theme.swift`, `TrophyRoomsApp.swift`)

### Task 3: The Cabinet shim, tier colors, tint and nav titles

**Files:**
- Modify: `Trophy Rooms/CabinetTheme.swift`, `Trophy Rooms/Extensions/AchievementTier+Color.swift`, `Trophy Rooms/Views/Components/TierBadge.swift` (only the `accentColor` and `secondaryAccentColor` values), `Trophy Rooms/Assets.xcassets/AccentColor.colorset/Contents.json`, `Trophy Rooms/TrophyRoomsApp.swift`

**Interfaces:**
- Consumes: `Theme` (Task 2).
- Produces: every existing `Cabinet.*` name keeps compiling with new values. `Cabinet.script(_:)` is deleted. `AchievementTier.tierColor`, `accentColor` and `secondaryAccentColor` all return `Theme.bronze`, `silver`, `gold` or `platinum`.

- [ ] **Step 1: Confirm `script` is unused.** Run `grep -rn "Cabinet.script" "Trophy Rooms"`. Expected: no output.

- [ ] **Step 2: Rewrite the `Cabinet` values** in `CabinetTheme.swift`, keeping every name:
  - `walnut`, `walnutDeep`, `canvas` and `ink` become `Theme.bg`
  - `card` becomes `Theme.surface`
  - `bone`, `brass` and `brassLight` become `Theme.text`
  - `brassDeep` becomes `Theme.text3`
  - `crimson` becomes `Theme.destructive`
  - `shadowRed` and `amber` become `.clear`
  - every `Tint` becomes `Theme.text2`, except `alert`, which becomes `Theme.destructive`
  - `display(_:)` returns `Theme.display(size)`, and `script` is deleted
  - `CabinetCanvas` draws `Theme.bg.ignoresSafeArea()` only

  Update the doc comments to say this is a shim, deleted after the port.

- [ ] **Step 3: Set the tier colors** in both extensions, as in the Interfaces block.

- [ ] **Step 4: Set `AccentColor`** to sRGB 0.929 / 0.922 / 0.906 (`#edebe7`).

- [ ] **Step 5: Set the nav bar titles.** In `TrophyRoomsApp.init()`, replace the Anton title attributes with:
  - `Theme.displayUIFont(17)` for `titleTextAttributes`
  - `Theme.displayUIFont(32)` for `largeTitleTextAttributes`
  - foreground `UIColor(Theme.text)` for both

- [ ] **Step 6: Sweep for unreadable pairs.** Run:

  ```sh
  grep -rnE "(fill|background)\(Cabinet\.(brass|bone|brassLight)" "Trophy Rooms"
  ```

  For each light fill (2026-12-11: `GameDetailView.swift:809`, `TrophyList.swift:231`), check that the glyph drawn on it uses `Cabinet.ink`, which is now `bg`, so it reads. If one draws `.white` or `Cabinet.bone` on it, change only that glyph to `Cabinet.ink`. That's a one-token edit, allowed even in port files.

- [ ] **Step 7: Run the type-check gate.**

- [ ] **Step 8: Phone check.** Open Home, Library, Collection, a game page, the sign-in sheet and a profile. Expected:
  - near-black backgrounds with no walnut and no glow
  - off-white tint on buttons and the selected tab
  - Archivo nav titles
  - gray category badges
  - tier colors on trophies
  - all text readable, with nothing white on white

- [ ] **Step 9: Commit** after the owner confirms:
  - `style: point the cabinet tokens at the new palette`
  - `style: use the new tier colors`
  - `style: tint the app off-white and set nav titles in Archivo`

### Task 4: Button styles and the `.borderedProminent` swap

**Files:**
- Create: `Trophy Rooms/Views/Components/ButtonStyles.swift`
- Modify: the 11 files (12 uses) that still use `.borderedProminent` after Task 1. On 2026-12-11 that's `Components/States/EmptyStateView.swift`, `Components/States/ErrorStateView.swift`, `Views/Components/SignInPrompt.swift`, `Views/Admin/AdminCSVImportSheet.swift` (2 uses), and `AdminAchievementSetsView`, `AdminAchievementsView`, `AdminBundlesView`, `AdminDLCsView`, `AdminGameVersionsView`, `AdminGamesView` and `AdminPlatformsView` (`StatsView` is gone after Task 1)

**Interfaces:**
- Produces: `PrimaryButtonStyle`, `SecondaryButtonStyle` and `GhostButtonStyle`, with static accessors `.primary`, `.secondary` and `.ghost` on `ButtonStyle`.
  - Primary: `Theme.text` fill, `Theme.bg` label.
  - Secondary: clear, with a 1pt `Theme.lineStrong` border and a `Theme.text` label.
  - Ghost: a `Theme.text` label only.
  - Radius 6pt, 44pt minimum height for primary and secondary, `.subheadline.weight(.semibold)` label.
  - Pressed: opacity 0.85. Disabled: opacity 0.4.

- [ ] **Step 1:** Write `ButtonStyles.swift` per the Interfaces.
- [ ] **Step 2:** Replace every `.buttonStyle(.borderedProminent)` with `.buttonStyle(.primary)`. Check with `grep -rn borderedProminent "Trophy Rooms"`. Expected: no output.
- [ ] **Step 3:** Run the type-check gate.
- [ ] **Step 4: Phone check.** The admin dashboard's list screens and the sign-in prompt: primary buttons are off-white with dark labels.
- [ ] **Step 5: Commit:** `feat: add primary, secondary and ghost button styles` and `style: use the primary button style instead of bordered prominent`.

### Task 5: States (loading, empty, error, sign-in prompt)

**Files:**
- Modify: `Views/Components/CabinetLoadingView.swift`, `Views/Components/CabinetEmptyState.swift`, `Components/States/EmptyStateView.swift`, `ErrorStateView.swift`, `LoadingStateView.swift`, `AsyncContentView.swift`, `Views/Components/SignInPrompt.swift`
- Delete: `Views/Components/TrophyShelfView.swift`, after `grep -rlw "TrophyShelfView\|TrophySilhouette" "Trophy Rooms"` lists only that file and `CabinetEmptyState.swift`

**Interfaces:**
- Consumes: `Theme`, `Hairline`, `.secondary` and `.primary` button styles.
- Produces: unchanged inits:
  - `CabinetLoadingView(_ message: String, layout: Layout = .rows)`
  - `CabinetEmptyState(title:message:)`
  - `EmptyStateView`, `ErrorStateView(_:retryAction:)`, `LoadingStateView(_:)`, `AsyncContentView`
  - `SignInPrompt(message:onSignIn:)`

- [ ] **Step 1: Restyle** per the spec's "Shared components" rows:
  - The loading `.rows` layout drops the `Cabinet.card` box for `Hairline`-separated rows. The bones keep `Color(.tertiarySystemFill)` and the pulse stays.
  - `CabinetEmptyState` loses `TrophyShelfView`.
  - Empty and error states show an SF Symbol at 32pt in `text3`, the title in `text`, the message in `text2`, and a `.secondary` button. The error button reads "Try again".
  - `SignInPrompt` shows the message in `text2` and a `.primary` "Sign in" button.
- [ ] **Step 2:** Delete `TrophyShelfView.swift`. Run the type-check gate.
- [ ] **Step 3: Phone check.** Pull to refresh on Library (the loading skeleton). A signed-out Library or Collection tab (the sign-in prompt). An empty Collection or Buylist tab (the empty state). Airplane mode on Home, then pull to refresh (the error state with "Try again").
- [ ] **Step 4: Commit:** `style: restyle the loading, empty and error states` and `chore: delete the trophy shelf emblem`.

### Task 6: Covers, overlays and badges

**Files:**
- Modify: `Views/Components/GameCoverGrid.swift`, `Components/Badges/*.swift` (all 8), `Views/Components/TierBadge.swift` (the view body)

**Interfaces:**
- Produces:
  - Unchanged inits for `GameCoverCell`, `GameCoverPlaceholder`, every overlay badge, `Tag`, `TypeBadge` and every badge view.
  - Every `badgeColor`, `statusColor`, `regionColor`, `priorityColor`, `itemTypeColor` and `conditionColor` returns `Theme.text2`. Today's alert cases (crimson or `Tint.alert`) return `Theme.destructive`.
  - `TierBadge(tier:)` draws the uppercase tier name: `.system(size: 11, weight: .semibold)`, tracking 1.1, in the tier color, with no gradient. `.accessibilityLabel(tier.accessibilityLabel)` is kept.

- [ ] **Step 1: Covers.** Use a 4pt radius plus `strokeBorder(Color.white.opacity(0.06), lineWidth: 1)`. The placeholder is `Theme.surface` with the title's first letter in `Theme.display(28, relativeTo: .title)` in `text2`. The `icon` parameter stays and is ignored.
- [ ] **Step 2: Overlays.** Each becomes one neutral chip: an SF Symbol or short text in `Theme.text`, on `Theme.bg.opacity(0.8)`, 4pt radius, no blur, no colored dots. Each overlay gets an `.accessibilityLabel` naming its value (for example "Complete", "Mint condition", "High priority"), because the color no longer carries it.
- [ ] **Step 3: Badges.** `Tag` and `TypeBadge` draw `text2` text with an optional SF Symbol, with no capsule, fill or `Style` difference. The `style` parameter stays and is ignored.
- [ ] **Step 4:** Run `grep -n "Cabinet\.\|LinearGradient\|\.shadow(" <changed files>`. Expected: no output. Then run the type-check gate.
- [ ] **Step 5: Phone check.** Library and Collection grids (overlay chips, and a game with no cover shows its letter). A game page's badges. Any trophy row's tier name. Turn on VoiceOver on one Collection cell and confirm the condition is read out.
- [ ] **Step 6: Commit:** `style: restyle game covers and their overlay badges`, `style: turn category badges into plain text` and `style: show tiers as their name in the tier color`.

### Task 7: Controls and stats

**Files:**
- Modify: `Views/Components/InlineTabPicker.swift`, `FilterComponents.swift`, `SortGroupControls.swift`, `PaginationBar.swift`, `CollapsibleStatsBar.swift`, `ExpandableText.swift`, `ProgressBar.swift` (all under `Views/Components/`)

**Interfaces:**
- Produces: unchanged inits.
  - `FilterPill.color`, `FilterChip.activeColor`, `StatItem.color` and `StatCard.color` stay and are ignored.
  - `ProgressBar`: the default `foregroundColor` is `Theme.text`, and the default `backgroundColor` is `Color.white.opacity(0.08)`. The default `height` changes to 4, with square ends.
  - `ExpandableText`: the default `foregroundColor` is `Theme.text2`.

- [ ] **Step 1:**
  - **Tabs and filters:** text with a 1pt `Theme.text` underline on the active item. Active labels are `text` and the others `text2`, with counts in `text3`. No fills.
  - **`PlatformSectionHeader`:** the small uppercase label style (SF 12 semibold, tracking 1.2, `text3`) with its count on the same row.
  - **`PaginationBar`:** `.secondary` buttons, and the jump sheet's number in `Theme.display(34, relativeTo: .largeTitle)`.
  - **Stats:** numbers in `Theme.display(28, relativeTo: .title).monospacedDigit()`, labels in `text3`, separated by `Hairline`, with icons in `text2`.
  - Replace `ProgressBar_Previews` with a `#Preview`.
- [ ] **Step 2:** Run the grep from Task 6 Step 4 on these files, then the type-check gate.
- [ ] **Step 3: Phone check.** Home's tab picker. The Collection tab's filters and its stats bar. A paginated list's page bar and jump sheet. A game page's description "More".
- [ ] **Step 4: Commit:** `style: underline tabs and filters`, `style: restyle pagination and stats` and `style: restyle the progress bar and expandable text`.

### Task 8: Trophy rows and `TierProgress`

**Files:**
- Modify: `Views/Components/TrophyList.swift`
- Create: `Views/Components/TierProgress.swift`, `Trophy RoomsTests/TierProgressTests.swift`

**Interfaces:**
- Produces:
  - `AchievementRow` gains `earnedAt: Date? = nil` as the last init parameter. Every other parameter is unchanged.
  - `TrophyIcon` and `TrophyControls` are restyled.
  - New:

    ```swift
    // The spec sketched `tiers` as tuples; a small struct reads better at call sites.
    struct TierProgress: View {
        struct Tier { let tier: AchievementTier; let earned: Int; let total: Int }
        init(tiers: [Tier], showsEarned: Bool)
        /// Width share and fill fraction per tier, in the order given, skipping tiers with total 0.
        static func segments(_ tiers: [Tier]) -> [(tier: AchievementTier, share: Double, fill: Double)]
    }
    ```

- [ ] **Step 1: Write the failing tests** in `TierProgressTests.swift` (Swift Testing, `@testable import Trophy_Rooms`):
  - `segmentsSplitByShare`: GOLD 3, SILVER 7, BRONZE 30, earned 2, 0, 15. Expect shares 0.075, 0.175, 0.75 and fills 2/3, 0, 0.5.
  - `emptyTiersAreSkipped`: GOLD total 0, BRONZE total 4 earned 4. Expect one segment, BRONZE, share 1, fill 1.
  - `allEmptyGivesNoSegments`: every total 0. Expect `[]`, with no division by zero.
  - `earnedIsClamped`: BRONZE total 2, earned 5. Expect fill 1.
- [ ] **Step 2: Implement `TierProgress`.**
  - One bar, 4pt tall, with segments laid out by `share`, each filled to `fill` in its tier color over a white 0.08 track, and 2pt gaps.
  - Under it, one line of per-tier counts ("2 / 3 Gold"): SF footnote, `.monospacedDigit()`, with the tier name in the tier color. It shows only when `showsEarned` is true, and otherwise shows "3 Gold".
  - The Platinum never appears: callers pass only GOLD, SILVER and BRONZE, and a PLATINUM entry is dropped by `segments`. Add a test for that, `platinumIsDropped`.
- [ ] **Step 3: Restyle the rows** per the spec's "Trophies" section:
  - a 1pt inset tier ring with a 2pt gap
  - unearned: `.saturation(0).colorMultiply(Color(white: 0.65))`, with the title in `text2`
  - the tier name in the tier color
  - the tick circle: 24pt, `text2` stroke; ticked, it's filled `Theme.text` with a `Theme.bg` checkmark, inside a 44pt hit area
  - `earnedAt`, when set, shown as `.dateTime.day().month().year()` in `text3`
  - rows separated by `Hairline`; the `trophyCard()` modifier draws no box
- [ ] **Step 4:** Run the type-check gate. It doesn't cover the test target, so ask the owner to run the tests with Cmd+U in Xcode. Expected: the 5 tests pass. If the owner skips Cmd+U, say so in the report and keep the tests.
- [ ] **Step 5: Phone check.**
  - Signed in: a game page's trophies (rings, an unearned one grayed, the tick works, the eye toggle reveals a description).
  - Signed out: the same page with no tick circles.
- [ ] **Step 6: Commit:** `feat: add the three-tier progress bar` (`TierProgress.swift` and its tests) and `style: restyle trophy rows with tier rings and earned dates`.

### Task 9: Nav bar, user menu and avatars

**Files:**
- Modify: `Views/Components/NavigationBarModifier.swift`, `Views/Components/ProfileDetailsViews.swift` (only `ProfileAvatar`)

**Interfaces:**
- Produces: unchanged inits.
  - `ProfileAvatar(url:name:userId:size:framed:)`: `framed` stays and is ignored, and `ProfileAvatar.tint(name:userId:)` is deleted if `grep` shows no other caller.
  - `NavigationBarModifier`'s private `ProfileImage` uses `ProfileAvatar`.

- [ ] **Step 1:** The avatar is a circle. With no picture, or when the load fails, it shows initials (the first letters of up to two words of the name, else of the id) in `Theme.text` on `Theme.surface`, sized `size * 0.38`. In the user menu, the admin icon is `text2` instead of purple. The sign-out and delete rows keep `role: .destructive`.
- [ ] **Step 2:** Run the type-check gate.
- [ ] **Step 3: Phone check.** The avatar button in the nav bar (signed in, with and without a picture). The user menu sheet. Signed out, the nav bar shows "Sign in".
- [ ] **Step 4: Commit:** `style: draw avatars as circles with initials`.

### Task 10: `CoverShelf`, `ActivityFeedRow`, and the hand-off to the port

**Files:**
- Create: `Views/Components/CoverShelf.swift`, `Views/Components/ActivityFeedRow.swift`
- Modify: `Views/HomeActivityTab.swift` (it uses `ActivityFeedRow`, and the private `ActivityRow` is removed)

**Interfaces:**
- Produces:

  ```swift
  struct CoverShelf<Destination: View>: View {
      struct Entry: Identifiable { let id: String; let title: String; let coverUrl: String?; var caption: String? = nil }
      init(title: String, entries: [Entry], destination: @escaping (Entry) -> Destination)
  }
  struct ActivityFeedRow: View {
      init(activity: ActivityEntry)
  }
  ```

- [ ] **Step 1: `CoverShelf`.**
  - The heading is `Theme.display(22, relativeTo: .title2)`.
  - Then a horizontal `ScrollView` of 100pt-wide `GameCoverCell`s (3:4), each with a two-line `.footnote` title in `text`, plus the caption in `.caption` `text3` when it's set. Each one is wrapped in `NavigationLink { destination(entry) }`.
  - It renders `EmptyView()` when `entries` is empty, so no heading shows.
  - Add a `#Preview` with three entries, one with a nil `coverUrl`.
- [ ] **Step 2: `ActivityFeedRow`.**
  - Move `ActivityRow`'s logic. A TROPHY entry gets `trophy.fill` in `Theme.platinum`. A single-trophy entry gets `star.fill` in its tier color, or `text2` with no tier.
  - Name in `.subheadline.weight(.medium)` `text`, the line in `.footnote` `text2`, and the relative date in `.caption` `text3` on the name's row.
  - The tier name is a `TierBadge`, and the row has vertical padding of 10 with no box.
  - Keep the existing copy: "Earned the Platinum in <game>".
- [ ] **Step 3:** Run the type-check gate. Do the phone check: Home's activity tab rows. The `CoverShelf` preview is checked through Task 11's profile.
- [ ] **Step 4: Commit:** `feat: add a horizontal cover shelf` and `refactor: make the activity row a shared component`.
- [ ] **Step 5: Hand-off.** When Tasks 1 to 10 are all pushed, message the catalog session (`Steam account login integration`) with:
  - the commit range
  - the exact inits of `Theme`, `Hairline`, `PrimaryButtonStyle`, `SecondaryButtonStyle` and `GhostButtonStyle`, `TierProgress`, `CoverShelf` and `ActivityFeedRow`, plus `AchievementRow`'s new `earnedAt`

  Then update `ios-redesign-port-split.md` in the shared notes folder with the same list.

# Part 2: screens this project owns

### Task 11: Home's leaderboard and activity tabs

**Files:**
- Modify: `Views/HomeLeaderboardTab.swift`, `Views/HomeActivityTab.swift`

**Interfaces:**
- Consumes: `Theme`, `Hairline`, `ProfileAvatar`, `ActivityFeedRow`, `InlineTabPicker` (or `FilterChip`), `CabinetEmptyState` and `CabinetLoadingView`.

- [ ] **Step 1: Leaderboard.**
  - Rows show the rank, `ProfileAvatar` at 32, the name and the count, separated by `Hairline`, with no boxes.
  - Ranks 1 to 3 are in `gold`, `silver` and `bronze`. Every other rank is in `text3`, `.monospacedDigit()`.
  - The signed-in player's row appends " (you)" in `text3`. Compare `entry.userId` with `authManager.userId`.
  - The type chips become underline tabs.
  - `RankBadge`'s fills go.
- [ ] **Step 2: Activity.** Rows are `ActivityFeedRow`s separated by `Hairline`, and the filter chips become underline tabs.
- [ ] **Step 3:** In both files, inline errors (`Text("Error: …").foregroundColor(.red)`) become `ErrorStateView(error, retryAction:)`. Run `grep -n "Cabinet\.\|\.red\b\|\.blue\b\|\.green\b\|\.orange\b\|\.purple\b\|\.yellow\b"` on both files. Expected: no output. Run the type-check gate.
- [ ] **Step 4: Phone check.**
  - Both tabs, signed in and signed out.
  - Your own row says "(you)".
  - At the largest accessibility text size, the rows wrap without overlapping.
  - With airplane mode, the error state shows.
- [ ] **Step 5: Commit:** `style: restyle Home's leaderboard` and `style: restyle Home's activity feed`.

### Task 12: Profile

**Files:**
- Modify: `Views/UserProfileView.swift`, `Views/Components/ProfileDetailsViews.swift`

**Interfaces:**
- Consumes: `ProfileAvatar`, `CoverShelf`, `Theme`, `Hairline` and `ErrorStateView`.
- Produces: `ProfileAbout(profile:)` and `ProfileShowcases(profile:)` with unchanged inits, now drawn as `CoverShelf`s. `CabinetPlaque`, `WalnutPanel`, `walnutPanel()`, `ShowcaseShelf`, `ShelfEdge` and `ShowcaseCover` are deleted once `grep` shows no other caller (`EditProfileView` uses `Cabinet.display`, not these, but check anyway).

- [ ] **Step 1: The header**, replacing `ProfileNameplate`:
  - `ProfileAvatar` at 72.
  - The name in `Theme.display(32, relativeTo: .largeTitle)`, mixed case, with no shadow or `.uppercased()`.
  - "Member since <Month Year>" in `text3`, then `ProfileAbout`.
  - Then one row of stats, separated by hairlines: Platinums, Trophies, Games and Completion. Each number is in `Theme.display(28, relativeTo: .title).monospacedDigit()`, with its label in `text3`. The "Games" stat stays: the port rewires it to `User.gamesPlayedCount`.
  - Then the gold, silver and bronze totals as one line of text in tier colors ("12 Gold · 40 Silver · 130 Bronze"). The total isn't repeated.
- [ ] **Step 2: Pinned lists** are one `CoverShelf` per list, titled with the list's name, with the rank as the caption ("#1"). The destination is the same game destination the shelf uses today.
- [ ] **Step 3:** Leave `RecentAchievementsSection` alone (shim only), because the port replaces it. The error branch uses `ErrorStateView`, and "User not found" uses `CabinetEmptyState`.
- [ ] **Step 4:** Run `grep -n "Cabinet\.\|uppercased()\|\.shadow("` on both files. Expected: matches only inside `RecentAchievementsSection`, or none. Run the type-check gate.
- [ ] **Step 5: Phone check.**
  - Your profile (from Edit Profile > the profile link) and another player's (from the leaderboard).
  - A player with no pinned lists: no empty headings.
  - A player with no avatar: initials.
  - The largest accessibility text size: the stats row wraps cleanly.
- [ ] **Step 6: Commit:** `style: restyle the profile header and stats`, `style: show pinned lists as cover shelves` and `chore: delete the cabinet plaque and walnut panel`.

### Task 13: Sign-in

**Files:**
- Modify: `Views/AuthView.swift`

- [ ] **Step 1: Build the plain screen** on `Theme.bg`:
  - the title ("Sign in" or "Create account", and the verification title) in `Theme.display(32, relativeTo: .largeTitle)`, mixed case, with no shadow
  - the Apple and Google buttons, keeping their brand styles
  - a `Hairline` row with "or" in `text3`
  - the fields: `Theme.surface` fill, 1pt `lineStrong` border, 6pt radius
  - a `.primary` submit button replacing the crimson button style

  Delete `CabinetShelfEdge`, `CabinetPanelBackground` and the panel shape, and delete `.preferredColorScheme(.dark)` (the target is already dark-only). Keep every flow, validation, `textContentType`, focus state and error message unchanged.
- [ ] **Step 2:** Run `grep -n "Cabinet\.\|uppercase\|\.shadow("` on the file. Expected: no output. Run the type-check gate.
- [ ] **Step 3: Phone check.**
  - Sign out, open sign-in, then switch to "Create account" and back.
  - A wrong password shows the error.
  - The 6-digit code screen shows the new title.
  - Password autofill offers your saved login. Don't submit anything you weren't asked to.
- [ ] **Step 4: Commit:** `style: restyle sign-in in the new look`.

### Task 14: Account, Edit Profile, the search sheet and admin

**Files:**
- Modify: `Views/AccountView.swift`, `Views/EditProfileView.swift`, `Views/RootView.swift` (`GlobalSearchSheet` and `SearchResultsView` only), `Views/Admin/AdminDashboardView.swift`, `Views/Admin/AdminUsersView.swift`

- [ ] **Step 1: Grouped forms and lists** (Account, Edit Profile, admin dashboard and users):
  - `.scrollContentBackground(.hidden)` with a `.background(Theme.bg)`
  - `.listRowBackground(Theme.surface)` and `.listRowSeparatorTint(Theme.line)`
  - section headers in the small uppercase label style
  - `EditProfileView`'s `Cabinet.display(15)` becomes `Theme.display(15, relativeTo: .subheadline)`
  - system colors become `Theme` (`.red` becomes `Theme.destructive`, others become `text2`)
- [ ] **Step 2: Search.**
  - Results are `Hairline`-separated rows under section headings, with the count on the heading's row ("Games 12").
  - The empty prompt uses `EmptyStateView(icon: "magnifyingglass", …)` with today's copy: title "Search Trophy Rooms" and subtitle "Find games, bundles, and DLCs". Change the subtitle to sentence case if it isn't already.
- [ ] **Step 3:** Run `grep -n "Cabinet\.\|\.red\b\|\.blue\b\|\.green\b\|\.orange\b\|\.purple\b"` on the changed files. Expected: no output. Run the type-check gate.
- [ ] **Step 4: Phone check.** Account settings. Edit Profile (change nothing and save nothing). The Search tab, empty and with "zelda". Admin dashboard > Users (admin account only).
- [ ] **Step 5: Commit:** `style: restyle account and edit profile`, `style: restyle search results` and `style: restyle the admin dashboard and users list`.

### Task 15: The iOS design skill and docs

**Files:**
- Create: `.claude/skills/trophy-rooms-design/SKILL.md`
- Modify: `CLAUDE.md` ("Visual Identity"), `.claude/skills/trophy-cabinet-design/SKILL.md` (frontmatter description only)

- [ ] **Step 1: Write the skill.** Model it on `trophy-rooms-web/.claude/skills/trophy-rooms-design/SKILL.md`, using the iOS facts as built:
  - the `Theme` table, `display` sizes and the uppercase rules
  - the shape, hairline and system-chrome rules
  - every shared component with its init, as it is in the code after Tasks 1 to 14
  - state patterns, trophy rules, copy rules, the banned list and accessibility
  - the type-check gate, the phone check and the private-index commit

  Say where the code and the spec differ, and that the code wins.
- [ ] **Step 2:** In `CLAUDE.md`, point "Visual Identity" at the new skill. Say the cabinet skill now covers only the App Store cards until they're redone after launch, and update its description to match.
- [ ] **Step 3: Commit** (docs need no phone check): `docs: add the iOS design skill` and `docs: point the iOS visual identity at the new skill`. Push.
- [ ] **Step 4:** Message the catalog session that Part 2 has landed and the skill exists. Update the shared notes file.

## Not in this plan

- **Phase 5 cleanup,** after launch, once the port confirms its branch no longer uses these. That's deleting `Cabinet`, `CabinetCanvas`, `inkOn`, Anton and Yellowtail with their `UIAppFonts` entries, renaming `cabinetCanvas()` and `cabinetAnimation()`, and merging `CabinetEmptyState` into `EmptyStateView`.
- **App Store cards** in the new look, from the launch build.
