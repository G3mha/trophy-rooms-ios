# iOS redesign: let the art do it

Date: 2026-12-11
Status: approved by the owner on 2026-12-11
Web spec this follows: `trophy-rooms-web/docs/superpowers/specs/2026-12-09-web-redesign-design.md`
Web design skill (tokens, rules, component patterns): `trophy-rooms-web/.claude/skills/trophy-rooms-design/SKILL.md`

## Why

The website dropped the "trophy cabinet" look (walnut, brass, crimson, uppercase Anton with a red offset shadow, silhouette trophies) between 2026-12-09 and 2026-12-11. The owner found it amateur, as if it was trying too hard to have personality. The new web look is called "let the art do it": near-black, hairlines instead of boxes, game art supplies the color, and the trophy tiers are the only accents. The iOS app still wears the cabinet, so the two apps now look like different products. This project gives the iOS app the web's look.

The new data model ships at launch, together with the backend, the web and the iOS port. Nobody uses the app yet, so there's no in-between release to protect. The owner wants whatever is fastest to submit.

## Goals

- Every iOS screen uses the web's colors, display font, shape and trophy rules.
- The tokens are the web's token table, copied one-to-one into SwiftUI.
- The foundation and the shared components land on `main` before the catalog session's iOS port (its Plan 4) starts, so the port builds its new screens on them.
- The screens this project owns (see "Who owns what") get rebuilt in the new look.

## Non-goals

- **The screens the new data model reshapes.** That covers the game page, library, collection, buylist, sell list, bundles, DLC, journal, and the new release and product screens. The catalog port rebuilds them on its own branch, in this look, from this project's components. On `main` they only pick up the new colors through the shim (see "Foundation").
- **App Store cards.** They're screenshots of the library, collection, journal and game page, and the port rebuilds all four at launch. So they get redone once the launch build exists, as a follow-up. The current cards stay live meanwhile, because an update can be submitted without new screenshots.
- **The auth emails.** Another session is restyling them.
- **The logo and the app icon.** `TrophyRoomsIcon.icon` and the six-trophy logo are locked. Don't restyle, recolor or replace them.
- **A restyle-only App Store release before launch.** The restyle ships in the launch submission, together with the port.
- **Light mode.** The app goes dark-only, like the website.
- **Backend or API changes.** Nothing here needs one.

## Anti-goals

The work fails if it ends up with any of these, even when everything works:

- **Cabinet leftovers in the rebuilt screens:** wood, brass, crimson, Anton, Yellowtail, offset text shadows, silhouette trophies, the walnut canvas glow, brass plaques or shelf edges.
- **A copy of the website that fights iOS.** That means a custom tab bar, hand-drawn nav bars, or rebuilding system sheets, menus and alerts. Apple's chrome stays Apple's (see "System chrome").
- **A copy of a console interface.** The app must not look like the PlayStation or Xbox app, or look tied to any one platform.
- **Colored categories.** Status, condition, priority, game type, region, DLC type and bundle type are never colored.
- **Filler,** per the owner's standing rules:
  - no screen tags, no subtitle lines under headings, and no small labels above headings
  - no number shown twice on a screen (keep the fullest version)
  - prefer an icon to a text badge when the icon says the same thing
  - a heading and its count, badge or button stay on one row
- **Anything on the owner's "vibecoded" list.** That means:
  - no gradients in our own content other than the scrim that fades an image into the page
  - no glass or blur in our own content
  - no colored left stripes, no bento grids, no rows of three feature cards, no emoji headings
  - no em dashes in UI copy
  - no animations that move or scale things on press

## Decisions made with the owner

1. **A native iOS app in the new look (option A).** Apple keeps drawing the tab bar, nav bars, sheets, menus, alerts and Settings-style forms, set to the new colors. iOS 26 draws its bars as glass, and that glass stays. Archivo Expanded goes on screen titles, section headings and big numbers. Everything else stays in SF Pro on Apple's text styles, so larger text sizes keep working. Our own content follows the web rules. The owner turned down option B, a close copy of the website with custom headers, Hanken Grotesk and hand-drawn lists.
2. **One launch submission.** There's no restyle-only release, and no layout work on the port's screens on `main`.
3. **App Store cards come later,** after the launch build exists.
4. **Home gets the web's two shelves,** "Popular this week" and "Recent platinums", above the Games grid. "Popular this week" is a row of covers (`CoverShelf`), fed by `popularGames(limit: Int = 6): [Game!]!`. The new API already has it, and it always fills because it falls back to all-time popularity. "Recent platinums" is a section of hairline rows, as on the web, fed by `recentTrophyActivity`. Its entries carry no cover URL in either API, so it can't be a cover row. Both shelf views are this project's shared components. The port wires them into the Games tab.
5. **Build order: recolor everything first, then rebuild piece by piece on `main`.** The alternatives are under "Approaches".

## Who owns what

Agreed with the catalog session ("Steam account login integration") on 2026-12-11. It works the same way as the web split. The shared notes copy is `ios-redesign-port-split.md` in the side-session notes folder.

| | This project, on `main` | Catalog port (Plan 4), branch `catalog-model` in `~/Developer/trophy-rooms/trophy-rooms-ios-catalog` |
|---|---|---|
| Foundation | Tokens, font, dark-only, accent color, `Cabinet` shim, tier colors, nav bar appearance | Uses them |
| Shared components | All of them (list under "Shared components"), with init signatures kept; new ones: `CoverShelf`, `ActivityFeedRow`, `TierProgress`, button styles, `Hairline` | Messages first before adding a shared component |
| Home | The leaderboard tab, the activity tab, and the shell's tab picker and nav bar (through shared components) | The shell and `GamesGridTab`, plus wiring both shelves into the Games tab |
| Rebuilt on `main` | `AuthView`, `AccountView`, `EditProfileView`, the parts of `UserProfileView` and `ProfileDetailsViews` whose data survives launch, the user menu sheet, the global search sheet in `RootView`, `AdminDashboardView`, `AdminUsersView` | Rewires their data and keeps the markup |
| Sections whose data is gone at launch | Only the shim | Builds what replaces them, in this look: the run events in the activity feed, and the profile's runs section in place of "Recent achievements". It also wires the profile's "Games" stat to the new `User.gamesPlayedCount` |
| Model-reshaped screens | Only the shim | `GameDetailView`, `GameFamilyView` and its router, `DLCDetailView`, `BundleDetailView` (becomes Product), `LibraryView` (runs), `PlayJournalView`, `LogPlaySheet`, `CollectionView` (collection, buylist and sell list tabs) and its sheets, `TrophyRoomView` (its `myGameProgress` and `myStats` are gone, so it becomes runs grouped by game), `StatusPickerSheet`, the buylist add sheets, `ScreenshotGalleryView`, the admin views tied to the model, and the new release, product, barcode and run screens |
| Dead code | Deletes `LeaderboardView.swift`, `ActivityView.swift`, `BuylistView.swift`, `StatsView.swift` and `BundlesView.swift`, which nothing references. Also deletes the search branch in `HomeView`: `searchText` is never written, so `GlobalSearchResultsView` can't show. The live search is the Search tab in `RootView`. | Agreed |

**Merging:**
- The port merges `origin/main` at the start of each task. It keeps this project's styling and its own data code.
- This project messages the port before it renames or deletes a shared component or changes an init.
- `Cabinet`, `CabinetCanvas`, Anton and Yellowtail get deleted only after the port says its branch no longer uses them.

**Timing:** Plan 4 starts after the web port finishes, probably around 2026-12-12. The foundation and shared components have to be on `main` by then. This project messages the port when they land, with the final component inits.

## Visual system

### Color

`Trophy Rooms/Theme.swift` holds `enum Theme`, with the web values unchanged:

| `Theme.` | Value | Use |
|---|---|---|
| `bg` | `#0b0b0c` | Screen background |
| `surface` | `#121214` | Our own overlays, text field fills, and the row fill of grouped `Form`s and `List`s. Never a content section |
| `line` | white at 0.08 | Hairlines between sections and rows, and list separators |
| `lineStrong` | white at 0.14 | Text field and secondary button borders |
| `text` | `#edebe7` | Primary text, primary button fill, app tint |
| `text2` | `#a19f9a` | Secondary text, icons, categories |
| `text3` | `#858380` | Faint text: dates, counts, "Not earned" |
| `bronze` | `#c08552` | Bronze tier |
| `silver` | `#a9adb3` | Silver tier |
| `gold` | `#d9b25f` | Gold tier |
| `platinum` | `#c6dcea` | Platinum tier, a pale icy blue so it never reads as silver |
| `destructive` | `#e5534b` | Errors and destructive actions only |

- Every text color passes 4.5:1 on `bg`. The lowest is `text3` at 5.2:1. This was measured for the web, and the sRGB values are identical here.
- The four tier colors are the only accents. They appear on trophies and on the top three leaderboard ranks, nowhere else.
- White at low alpha is fine for pressed states and rings.
- `AccentColor` in the asset catalog changes from crimson to `text`. That's the app tint, so buttons, links, switches and the selected tab use it.
- `AchievementTier.tierColor`, `accentColor` and `secondaryAccentColor` return the `Theme` tier colors. Platinum is `platinum`, not the near-white it is today.

### Type

- **Display:** Archivo at width 125 and weight 560, the same instance the web uses. Bundle one static TTF cut from Google's variable `Archivo[wdth,wght].ttf` with fontTools (`varLib.instancer`, wdth=125, wght=560), and give it its own PostScript name. List it in `UIAppFonts` and ship the font's OFL license text next to it. `Theme.display(_ size: CGFloat, relativeTo: Font.TextStyle)` wraps `Font.custom(_:size:relativeTo:)`, so it scales with Dynamic Type. Headings are always mixed case. Big numbers add `.monospacedDigit()`.
- **Everything else:** SF Pro on Apple's text styles (`.body`, `.subheadline`, `.footnote`, `.caption`), as today. Hanken Grotesk isn't used on iOS.

| Use | Font |
|---|---|
| Nav bar title, inline (every screen today) | `display` 17, relative to `.headline`. It's set app-wide in `TrophyRoomsApp.swift`, where `UINavigationBar.appearance()` already sets the title attributes today |
| Nav bar title, large (if a screen uses one) | `display` 32, relative to `.largeTitle` |
| Hero title in content (profile name, sign-in title) | `display` 32, relative to `.largeTitle` |
| Section heading | `display` 22, relative to `.title2` |
| Big stat number | `display` 28, relative to `.title`, with `.monospacedDigit()` |
| Tier name | SF 11 semibold, uppercase, tracking 1.1, in the tier color |
| Small label that is the heading of its block | SF 12 semibold, uppercase, tracking 1.2, `text3` |

- Uppercase appears only in those last two rows.
- Anton and Yellowtail stay bundled until the port is done with them. The rebuilt screens don't use them.

### Shape and depth

- **Radius:** 4pt on covers and icons, 6pt on buttons and text fields, and 8pt on our own overlays. Avatars and small round markers are circles. Nothing in our content goes above 8pt. System sheets, menus and alerts keep Apple's own shapes.
- **Covers and trophy icons** get a 1pt white ring at 0.06, so dark art doesn't melt into the background.
- **Shadows:** none in our own content.
- **Pressed states** change opacity only. Nothing moves or scales.

### Layout

- **Sections are separated by hairlines and whitespace, not boxes.** No card ever sits inside another card. `Cabinet.card` panels disappear from every rebuilt screen.
- **Content lists are rows divided by hairlines,** sitting on `bg` with no row fill. That covers the leaderboard, activity, search results and trophy rows. `Hairline` is a 1pt line in `line`. The builder confirms on the phone that 1pt reads as a hairline at 3x, and if it doesn't, uses one display pixel.
- **Grids are covers.** Keep `GameCoverGridLayout.columns()` and the existing grid spacing.
- **Settings-style screens** (account, edit profile, and the admin users list) stay `Form` or `List` in the grouped style, with `.scrollContentBackground(.hidden)` on `bg`. The rows are `surface`, separators are `line`, and section headers are the small uppercase label style.
- **Gutters** are the system default (`.padding(.horizontal)`, 16pt on iPhone).

### System chrome

- The tab bar, nav bars, toolbars, sheets, menus, alerts, confirmation dialogs and pickers are drawn by iOS. Tint them with `text`, and give nav bar titles the display font. Don't hide their glass and don't replace them.
- `glassEffect` stays where it decorates a system-style floating control, like the Games filter button in `HomeView`, which is the port's. It's never used on our own content.
- The app is already dark-only: the target sets `INFOPLIST_KEY_UIUserInterfaceStyle = Dark` in `project.pbxproj`. Nothing to change, and `AuthView`'s own `.preferredColorScheme(.dark)` can go.
- `cabinetCanvas()` keeps its name for now and draws plain `Theme.bg`, without the spotlight. New code uses `.background(Theme.bg)`. The rename happens at cleanup, once the port is done.

### Trophies

- **Icons** sit inside a 1pt inset ring in their tier color, with a 2pt gap.
- **Unearned trophies** get `.saturation(0)` plus `.colorMultiply(Color(white: 0.65))`. That matches the web's `grayscale brightness-[0.65]`, since SwiftUI's `.brightness` adds and the web's multiplies. The title goes to `text2`.
- **Tier names** are the uppercase tier-name style above, in the tier color.
- **`TierProgress`** (new): one bar split into three segments (gold, silver, bronze). Each segment's width is that tier's share of the list, and it's filled to the earned fraction. Under it is one line of per-tier counts ("2 / 3 Gold"). The total appears once, in the display font, wherever the screen puts it. The port uses it on the game page.
- **The Platinum stays out of every count and every bar.** Its status shows only in the Platinum frame, which gets a `platinum` ring.
- **Descriptions stay hidden** behind the eye toggle, as today.
- **The tick control** (signed-in rows) is a 24pt circle in `text2`. Ticked, it's filled `text` with a `bg` checkmark. It keeps its 44pt hit area.
- **Earned date:** `AchievementRow` gains an optional `earnedAt: Date? = nil` and shows it in `text3` when it's set. Today's `Achievement` model has no earned date, so on `main` nothing passes one. The port fills it from the new API. When the row is earned but has no date (an old bulk import), it shows no date.

### Buttons and controls

- **Primary:** `text` fill with `bg` label, 6pt radius. **Secondary:** clear, with a `lineStrong` border. **Ghost:** text only. These are three `ButtonStyle`s in one shared file.
- **`.borderedProminent` goes.** With the tint near-white, its label could end up light on light. Phase 1 replaces all 13 uses (in 12 files, mostly admin) with `.primary`. That's a mechanical change, made before the port's worktree is cut.
- **Destructive:** use `role: .destructive`, which draws in `destructive`. It belongs only in confirmation dialogs and on the delete rows that already exist.
- **Tabs** (`InlineTabPicker`): text with a 1pt `text` underline under the active tab. The active label is `text`, the others are `text2`. The SF Symbol stays if the tab has one.
- **Filters** (`FilterPill`, `FilterChip`): plain text segments, with the count in `text3` and the active one in `text` with the underline. No fills and no category colors. The `color` and `activeColor` parameters stay in the inits so callers compile, but they're ignored.
- **Text fields:** `surface` fill, a `lineStrong` border, 6pt radius.
- **Sign in with Apple and Google** buttons follow each brand's own rules.

### Icons and motion

- **Icons** are SF Symbols, in `text2`, at the weight of the text next to them. They're never colored, except a tier symbol in its tier color or a destructive one in `destructive`. The web's "Lucide only" rule becomes "SF Symbols only" here, with no emoji and no other icon sets.
- **Motion:** system transitions (push, sheet, menu) stay as they are. Our own animations change color or opacity only, over about 150ms, and nothing animates in. The skeleton pulse stays and still respects Reduce Motion. Haptics stay unchanged.

## Shared components

Restyled with their init signatures kept. A builder may add a parameter only with a default value.

| Component | File | New look |
|---|---|---|
| `CabinetLoadingView` (`.rows`, `.grid`, `.detail`) | `Views/Components/CabinetLoadingView.swift` | Same layouts. Rows lose the `Cabinet.card` box and become hairline rows. The bones keep `tertiarySystemFill`, because `surface` is too close to `bg` to see |
| `CabinetEmptyState` | `Views/Components/CabinetEmptyState.swift` | No shelf emblem. The title is in `text` (`.headline`) and the message in `text2` |
| `EmptyStateView`, `ErrorStateView`, `LoadingStateView`, `AsyncContentView` | `Components/States/` | Like the web's `EmptyState` and `ErrorState`: an SF Symbol at 32pt in `text3`, a title, a message in `text2`, and one secondary button ("Try again" for errors) |
| `GameCoverCell`, `GameCoverPlaceholder` | `Views/Components/GameCoverGrid.swift` | 4pt radius plus the ring. The placeholder is `surface` with the title's first letter in `display`, as the web's `CardCover` does |
| Cover overlays (`StatusOverlayBadge`, `RegionOverlayBadge`, `CollectionConditionOverlay`, `PriorityOverlayBadge`, `ItemTypeOverlayBadge`, `GroupIndicatorOverlay`) | same file | One neutral chip: an SF Symbol or short text in `text`, on `bg` at 0.8 opacity, 4pt radius, no blur. The `*Color` properties return `text2` (`destructive` for today's alert cases). Status and condition are told apart by symbol and VoiceOver label, never by color |
| `Tag`, `TypeBadge` and the badge files (`BundleBadge`, `DLCBadge`, `GameRegionBadge`, `GameTypeBadge`, `PlatformTypeBadge`, `GameVersionBadge`, `GameStatusBadge`) | `Components/Badges/` | Plain `text2` text with an optional SF Symbol, with no capsule and no fill. Every `badgeColor` returns `text2`. `Cabinet.inkOn` is no longer needed by these |
| `TierBadge` | `Views/Components/TierBadge.swift` | The uppercase tier name in the tier color |
| `ProgressBar` | `Views/Components/ProgressBar.swift` | A `text` fill on a track of white at 0.08, 4pt tall, square ends. The default `foregroundColor` becomes `Theme.text` |
| `TrophyControls`, `TrophyListView`, `AchievementRow`, `TrophyIcon` | `Views/Components/TrophyList.swift` | The trophy rules above, plus `earnedAt` |
| `InlineTabPicker`, `InlineTabButton` | `Views/Components/InlineTabPicker.swift` | Underline tabs |
| `FilterPill`, `FilterChip`, `FilterBarContainer` | `Views/Components/FilterComponents.swift` | Text segments |
| `SortGroupControls`, `PlatformSectionHeader` | `Views/Components/SortGroupControls.swift` | `text2` controls. The header uses the small uppercase label style with its count in `text3` on one row |
| `PaginationBar` | `Views/Components/PaginationBar.swift` | Secondary buttons. The page-jump sheet's big number uses `display` 34 instead of Anton |
| `SignInPrompt` | `Views/Components/SignInPrompt.swift` | The message in `text2` and a primary "Sign in" button |
| `CollapsibleStatsBar`, `StatCard`, `StatItem` | `Views/Components/CollapsibleStatsBar.swift` | Numbers in `display` 28 and labels in `text3`, separated by hairlines. Icons are `text2`, and `StatItem.color` is ignored |
| `ExpandableText` | `Views/Components/ExpandableText.swift` | The default color becomes `text2`, and "More" is `text` |
| `NavigationBarModifier` and its `UserMenuSheet` | `Views/Components/NavigationBarModifier.swift` | The avatar is a circle with initials when there's no picture, like the web's `UserAvatar`. The admin row's purple icon goes to `text2` |
| `ProfileAvatar` | `Views/Components/ProfileDetailsViews.swift` | A circle with no frame. Without a picture, it shows initials in `text` on `surface`, and the per-user tint goes away |

New shared components:

- **`CoverShelf`** (`Views/Components/CoverShelf.swift`):
  - The init is `CoverShelf(title: String, entries: [CoverShelf.Entry], destination: @escaping (CoverShelf.Entry) -> Destination)`.
  - `Entry` holds `id: String`, `title: String`, `coverUrl: String?` and `caption: String? = nil`.
  - It renders a section heading, then a horizontal row of `GameCoverCell`s about 100pt wide, each with a two-line title and an optional faint caption, wrapped in a `NavigationLink`.
  - It renders nothing when `entries` is empty.
  - The port feeds it for Home's "Popular this week", and this project uses it for the profile's pinned lists.
- **`ActivityFeedRow`** (`Views/Components/ActivityFeedRow.swift`): today's private `ActivityRow` from `HomeView`, made shared and restyled. It has an SF Symbol, the player's name, one line of text, and the relative date in `text3`, on a hairline row. A platinum uses `trophy.fill` in `platinum`. A single-trophy entry uses `star.fill` in its tier color, for as long as the current API sends those. The init stays `ActivityFeedRow(activity: ActivityEntry)` on `main`. The port changes its data and copy for the new RUN and TROPHY events, and it messages first, as with any init change. The Home activity tab uses it, and so does the port's "Recent platinums" section.
- **`TierProgress`** (`Views/Components/TierProgress.swift`): `TierProgress(tiers: [(tier: AchievementTier, earned: Int, total: Int)], showsEarned: Bool)`. This is the web's `TierProgress`.
- **Button styles** (`Views/Components/ButtonStyles.swift`): `.primary`, `.secondary` and `.ghost`.
- **`Hairline`** (in `Theme.swift`): the 1pt `line` divider.

Deleted:
- `TrophyShelfView.swift` and `TrophySilhouette`, once `CabinetEmptyState` stops using them.
- `CabinetPlaque`, `WalnutPanel`, `walnutPanel()`, `ShowcaseShelf`, `ShelfEdge`, and `AuthView`'s `CabinetShelfEdge` and `CabinetPanelBackground`, when their screens are rebuilt.
- The `ProgressBar_Previews` provider is replaced by a `#Preview`, as the rest of the app uses.

## Foundation

This is phase 1. Every screen gets the new palette at once.

1. Add `Theme.swift` (the tokens, `display`, `Hairline`) and the font.
2. Point every `Cabinet` name at the new values:
   - `walnut`, `walnutDeep`, `canvas` and `ink` become `bg`
   - `card` becomes `surface`
   - `bone`, `brass` and `brassLight` become `text`
   - `brassDeep` becomes `text3`
   - `crimson` becomes `destructive`
   - `shadowRed` and `amber` become `.clear`, so the offset shadows and glows disappear
   - every `Cabinet.Tint` becomes `text2`, except `alert`, which becomes `destructive`
   - `inkOn(_:)` returns `bg` on light fills and `text` on dark ones, as it does today
   - `display(_:)` returns the Archivo display font, and `script(_:)` is deleted, since nothing uses it
   - `CabinetCanvas` draws `bg` only

   The port's screens keep their boxes and uppercase titles until the port rebuilds them, but they're near-black and gray right away.
3. Set the tier colors, the accent color and the nav bar title font, and replace `.borderedProminent` with `.primary` everywhere.

The system colors used directly (`.red`, `.blue`, `.green`, `.orange`, `.purple` and so on, about 200 uses) can't be reached by the shim. The rebuilt screens and components replace theirs with `Theme` colors, and the port's screens keep theirs until the port rebuilds them.

## Screens this project rebuilds

Each one keeps its current content and only gets the new look. The no-filler rules apply throughout.

- **Home: leaderboard tab** (moved to its own file, see "Build approach"):
  - Rows are rank, avatar, name and count, divided by hairlines.
  - Ranks 1 to 3 show their number in `gold`, `silver` and `bronze`, which is the only colored rank. Every other rank is `text3`.
  - The signed-in player's own row adds " (you)" in `text3`, with no background highlight.
  - The leaderboard type chips become underline tabs.
- **Home: activity tab:** `ActivityFeedRow`s, and the filter chips become underline tabs. At launch the feed only has platinums and run events, so the port changes the rows' copy and the filters.
- **Global search:** the Search tab's sheet in `RootView` and its `SearchResultsView`. Results are hairline rows grouped under section headings, each with its count ("Games 12") on the same row. The empty prompt uses `EmptyStateView`.
- **`AuthView`:**
  - A plain screen on `bg`: the title ("Sign in" / "Create account") in `display` 32, the provider buttons, a hairline with "or", the fields, then a primary button.
  - The cabinet panel, shelf edge, hard shadow, crimson button and offset title shadow all go.
  - Flows, validation and focus handling stay unchanged.
- **`AccountView` and `EditProfileView`:** the grouped `Form` rules above. `EditProfileView`'s Anton label goes.
- **`UserProfileView` and `ProfileDetailsViews`:**
  - The header follows the web's `ProfileHeader`: avatar, name in `display` 32 (mixed case, no shadow), "Member since" in `text3`, the about text and social handles.
  - Then one row of stats in `display` 28: Platinums, Trophies, Games, Completion. Each number appears once.
  - Then the tier totals as text in tier colors.
  - Pinned lists become `CoverShelf`s, with the rank as the caption.
  - "Recent achievements" gets only the shim. `user.recentAchievements` is gone at launch, and the port replaces the section with the player's runs, as the web does.
  - The "Games" stat stays. At launch the port wires it to `User.gamesPlayedCount`, which the catalog session is adding to the backend. It counts the distinct games where the player has a run that isn't BACKLOG, and the web uses the same field.
- **Admin:** `AdminDashboardView` and `AdminUsersView` get the grouped `List` rules. The other admin screens are the port's.

## Build approach

### Approaches considered

- **A. Recolor everything first, then rebuild piece by piece on `main` (chosen).** The app works at every step. Each step is a few small commits that the owner checks on the phone. This is the same order the web used, and the port's timing depends on it.
- **B. Build a parallel set of new components, then switch screens over.** This was rejected. It doubles the code for a while, and the port would build on components no screen uses yet.
- **C. Recolor only, through the shim.** This was rejected. It's fastest, but it keeps the boxes, the Anton nameplates and the shelf, which are exactly what the web threw out.

### Phases

**0. Prep (pure moves and deletes, no visual change)**
- Delete the five dead screen files.
- Delete `HomeView`'s unreachable search branch: the `isSearching` branch, `GlobalSearchResultsView`, and the row views and view model only it uses.
- Move the leaderboard tab and the activity tab out of `HomeView.swift` into `Views/HomeLeaderboardTab.swift` and `Views/HomeActivityTab.swift`, with no code changes. That leaves `HomeView.swift` to the port. Private types used across files become internal as needed, and nothing else changes.

**1. Foundation** (see above).

**2. Shared components** (see above). When phases 0 to 2 have landed, message the catalog session with the final inits of `CoverShelf`, `ActivityFeedRow`, `TierProgress`, the button styles, `Hairline` and `Theme`.

**3. Screens this project owns,** most-seen first: Home leaderboard and activity, global search, `UserProfileView`, `AuthView`, `EditProfileView`, `AccountView`, then the two admin screens.

**4. Design skill and docs**
- Write `trophy-rooms-ios/.claude/skills/trophy-rooms-design/SKILL.md`, the iOS version of the web skill, with this spec's tokens, type, components, states and rules.
- Point the "Visual Identity" section of the iOS `CLAUDE.md` at it.
- Keep `trophy-cabinet-design` in the repo for the App Store cards until they're redone, and say so in its description.

**5. Cleanup** (after the port ships at launch, and only after the port confirms)
- Delete `Cabinet`, `CabinetCanvas`, `inkOn`, and Anton and Yellowtail with their `UIAppFonts` entries.
- Rename `cabinetCanvas()` and `cabinetAnimation()`.
- Merge `CabinetEmptyState` into `EmptyStateView` if they still repeat each other.

## Constraints

- **Verification is on the owner's phone:**
  - Don't run `xcodebuild`.
  - Type-check with `swiftc -typecheck` against the DerivedData modules from the owner's last Xcode build. The command is in the `ios-verify-on-phone` memory.
  - Then ask the owner to build to their iPhone from Xcode.
  - Hold every commit until they confirm, then push to `origin main`.
  - Each batch for the owner should be small enough to check in a couple of minutes, and say exactly which screens to open.
- **Shared checkout:** other sessions edit and commit in `trophy-rooms-ios`.
  - Commit only this project's files, from a private `GIT_INDEX_FILE`, as the `shared-working-trees` memory describes.
  - Never `git stash`, never switch branches, and check that `git diff --cached` is empty first.
  - Small conventional commits (`style:`, `refactor:`, `feat:`, `chore:`, `docs:`) with no attribution lines.
- **New files go in existing folders** (`Trophy Rooms/`, `Views/`, `Views/Components/`), so Xcode's synchronized groups pick them up with no `project.pbxproj` edits.
- **The font download** (`Archivo[wdth,wght].ttf` and `OFL.txt` from the `google/fonts` GitHub repo, `ofl/archivo/`) needs the owner's OK first. The ask states the file names, the source and the size. fontTools 4.56 is already installed.
- **No new dependencies.**
- **Accessibility:**
  - Dynamic Type through `relativeTo:`.
  - VoiceOver labels kept, or added where a colored badge used to carry the meaning.
  - AA contrast through the tokens.
  - Reduce Motion respected, and 44pt hit targets kept.
  - Tier color is never the only signal: the tier name or a label is always there.
- **Production data:** don't seed, reset or write to production for test data. The screens this project owns are checked on the owner's account and on the phone.

## Left to the builder

- Exact spacing inside rows and sections, using the web skill as the pattern.
- Whether `Hairline` is 1pt or one display pixel, decided on the phone.
- How commits split inside each phase.
- Smaller layout choices on the owned screens that this doc doesn't cover. Follow the web's equivalent page on `main` (`src/app/users/[id]`, `src/app/leaderboards`, `src/app/activity`, `src/app/account`, `src/app/profile`, `src/app/sign-in`), using hairlines, rows, covers and one display heading per section.

## Follow-ups (separate work)

- **App Store cards,** in the new look, from the launch build. That includes the generator in `AppStore/generator/` and the `fastlane` `store` lane.
- **Cleanup** (phase 5), after launch and the port's go-ahead.

## Calls Claude made while writing this up

These weren't discussed with the owner, so check them first:

- The app tint and `AccentColor` change from crimson to `text`.
- Nav bar titles use the display font app-wide, through `UINavigationBarAppearance`.
- Display font weight 560 is cut as a static TTF, to match the web exactly, rather than using Google's static SemiBold (600).
- Grouped `Form` and `List` rows use `surface`. The web keeps `surface` for overlays and inputs, and on iOS those rows are the inputs.
- Skeleton bones keep `tertiarySystemFill`, because `surface` is invisible against `bg`.
- Cover overlay badges stay on the covers as neutral chips, rather than moving to a caption line as on the web, because the library, collection and buylist grids rely on them. The port can change that on its screens.
- The leaderboard's top three ranks use tier colors, as the web does.
- "Recent platinums" is drawn as rows, like the web, not as a row of covers. Its data has no cover URL.
- Sections whose data is gone at launch (profile "Recent achievements", the per-trophy activity rows, all of `TrophyRoomView`) get only the shim on `main`, and the port designs their replacements in this look. That's the fastest path to submission. The catalog session has been told about the `TrophyRoomView` move.
- The five dead screen files and `HomeView`'s unreachable search branch get deleted, and `HomeView.swift` gets split up (agreed with the catalog session).
