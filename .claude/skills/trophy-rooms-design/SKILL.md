---
name: trophy-rooms-design
description: Trophy Rooms' iOS visual system ("let the art do it"), covering the Theme tokens, display type, shape, system chrome, the shared SwiftUI components and their inits, state patterns, trophy and copy rules, accessibility, the type-check gate and the shared-checkout commit protocol. Use it for any visual work in the Trophy Rooms iOS app, such as a new screen, a restyled component or an empty, loading or error state, so it matches the redesign.
---

# Trophy Rooms iOS design

This covers the iOS app. The web app has its own skill, `trophy-rooms-web/.claude/skills/trophy-rooms-design`, with the same tokens. The App Store cards (`AppStore/generator/generate.py`) use this look too.

The spec is `docs/superpowers/specs/2026-12-11-ios-redesign-design.md` and the plan is `docs/superpowers/plans/2026-12-11-ios-redesign.md`. Where they and the code differ, the code wins. The known differences are listed at the end.

## Direction

Let the art do it. Game covers and trophy icons bring the color. The screen around them stays near-black and quiet: hairlines instead of boxes, one display heading per section, and tier colors only on trophies. It's a native iOS app: Apple draws the tab bar, nav bars, sheets, menus, alerts and grouped forms, glass included, and we only recolor them. It shouldn't look like a copy of the website, a console app or the old trophy cabinet (wood, brass, crimson, Anton). If something only adds decoration, leave it out.

## Tokens

`Trophy Rooms/Theme.swift` holds `enum Theme`, with the web's values unchanged. New code uses `Theme`, never `Cabinet` or a system color like `.red` or `.blue`.

| `Theme.` | Value | Use |
|---|---|---|
| `bg` | `#0b0b0c` | Screen background |
| `surface` | `#121214` | Text field fills, grouped Form/List rows, cover and avatar placeholders, our own overlays. Never a content section |
| `line` | white at 0.08 | Hairlines between sections and rows, list separators |
| `lineStrong` | white at 0.14 | Text field borders |
| `text` | `#edebe7` | Main text, the app tint (`AccentColor`), so the primary button's glass tint |
| `text2` | `#a19f9a` | Secondary text, icons, categories |
| `text3` | `#858380` | Faint text: dates, counts, "Not earned", section labels |
| `bronze` | `#c08552` | Bronze tier |
| `silver` | `#a9adb3` | Silver tier |
| `gold` | `#d9b25f` | Gold tier |
| `platinum` | `#c6dcea` | Platinum tier, an icy blue so it never reads as silver |
| `destructive` | `#e5534b` | Errors and destructive actions only |

- Every text color passes 4.5:1 on `bg`. The lowest is `text3` at 5.2:1.
- The tier colors are the only accents. They show on trophies and on the top three leaderboard ranks, nowhere else. `AchievementTier.tierColor` and `accentColor` both return them.
- White at low alpha is fine for tracks and rings.
- The app tint is off-white, so anything drawn on a tint or `Color.accentColor` fill needs a `Theme.bg` label. A white or `Cabinet.bone` glyph on it is unreadable. That's why `.primary` draws its `.glassProminent` label in `bg`.
- The app is dark-only (`INFOPLIST_KEY_UIUserInterfaceStyle = Dark` in the target), so don't add `.preferredColorScheme(.dark)`.

### The `Cabinet` shim

`CabinetTheme.swift` keeps the old names so the catalog port's screens compile until it rebuilds them: `walnut`, `walnutDeep`, `canvas` and `ink` are `bg`, `card` is `surface`, `bone`, `brass` and `brassLight` are `text`, `brassDeep` is `text3`, `crimson` is `destructive`, `shadowRed` and `amber` are `.clear`, and every `Cabinet.Tint` is `text2`, `alert` included. `CabinetCanvas` and `cabinetCanvas()` draw plain `Theme.bg`. Don't use any of it in new code. It gets deleted after launch, once the port says it's done with it, together with Anton and Yellowtail.

## Type

- **Display:** `Theme.display(_ size:, relativeTo:)` is Archivo at width 125 and weight 560, the web's instance, cut as the static `ArchivoExpandedDisplay.ttf` (license in `Archivo-OFL.txt`). It scales with Dynamic Type through `relativeTo:`. Headings are always mixed case, and big numbers add `.monospacedDigit()`. `Theme.displayUIFont(_:)` is for UIKit appearance proxies.
- **Everything else** is SF Pro on Apple's text styles (`.body`, `.subheadline`, `.footnote`, `.caption`). Hanken Grotesk isn't used on iOS.

| Use | Font |
|---|---|
| Nav bar title (set app-wide in `TrophyRoomsApp.swift`) | display 17 inline, 32 large, fixed size (a `UIFont` from `displayUIFont`) |
| Hero title (profile name, sign-in title) | `Theme.display(32, relativeTo: .largeTitle)` |
| Section heading (`CoverShelf`, search results) | `Theme.display(22, relativeTo: .title2)` |
| Big stat number (profile, `StatCard`) | `Theme.display(28, relativeTo: .title).monospacedDigit()` |
| Page-jump number | `Theme.display(34, relativeTo: .largeTitle)` |
| Tier name (`TierBadge`) | SF 11 semibold (scaled from `.caption2`), uppercase, tracking 1.1, tier color |
| Small label that heads its block (`SectionLabel`, platform headers) | `.caption.weight(.semibold)`, uppercase, tracking 1.2, `text3` |

Uppercase appears only in those last two rows.

## Shape and depth

- **Radius:** 4pt on covers and icons, 6pt on text fields, 8pt on our own overlays. Buttons are Apple's Liquid Glass capsules (see Buttons). Avatars and small round markers are circles. Nothing in our content goes above 8pt, except toasts (see Toasts). System sheets, menus and alerts keep Apple's shapes.
- **Covers** get a 1pt white ring at 0.06 (`GameCoverCell` draws it), so dark art doesn't melt into the background.
- **Shadows:** none in our own content.
- **Pressed states** change opacity only. Nothing moves or scales.

## Layout

- **Sections** are split by hairlines (`Hairline()`) and whitespace, not boxes. Never put a card inside a card.
- **Content lists are rows** on `bg` with no fill, divided by `Hairline()`: put one between rows with `ForEach(Array(items.enumerated()), id: \.element.id)` and `if index > 0 { Hairline() }`. Rows get about 10pt of vertical padding and no horizontal padding of their own.
- **Grids are covers:** keep `GameCoverGridLayout.columns()` and the existing 12pt spacing.
- **Settings-style screens** (account, edit profile, admin, the user menu) stay grouped `Form` or `List`. Put `.themedGroupedList()` on the List, wrap its sections in a `Group` with `.themedGroupedRows()` (a modifier on the List itself doesn't reach the rows), and use `SectionLabel("…")` for headers. A saved value is a row with a pencil that opens a sheet to change it, like Email and Password (`AccountSheets.swift`). Don't leave empty fields open on the page.
- **Gutters** are the system default (`.padding(.horizontal)`, 16pt on iPhone). `CoverShelf` pads itself, so place it without horizontal padding and its row scrolls edge to edge.
- **Heading rows** keep the heading and its count on one line ("Games 12").
- **Gaps:** a display heading sits 6pt above its rows, so with the row's 10pt the first row's text is 16pt under it, and 16pt above a row of covers. Sections on a screen are 28pt apart. Lines go between rows only, never above the first or under the last.
- Screens set `.background(Theme.bg)`.

## Toasts

A message that needs no answer is a toast: the floating glass card from the `SharedAccount` package, the same one Shiny Radar shows. Its look lives there, so change it there, for both apps. `RootView` gives it our colors.

- A screen's error: `.errorToast($model.error)` on the screen, or in the sheet, that owns it. It takes several (`.errorToast($a.error, $b.error)`), and `edge: .top` where the bottom edge has the screen's main button.
- It stays until it's closed or the next try clears it, so set the error to `nil` at the start of every write.
- It has no title, so the message has to say what failed.
- `.accountNotice()` floats the one-time notice about the shared account. It goes on the tabs' own pages only.
- Alerts are for questions, like Suspend or Delete account. Never one with only an OK button.

## System chrome

The tab bar, nav bars, toolbars, sheets, menus, alerts, confirmation dialogs, pickers and `ContentUnavailableView.search` are iOS's. Tint them with `text` (the `AccentColor` does that) and leave their glass alone. Buttons are Liquid Glass through Apple's button styles (see Buttons). Never put `glassEffect` on our own content (toasts bring their own), and never fake a glass button with `glassEffect` on a plain button: use `.buttonStyle(.glass)`, as the Games filter button does.

Each nav bar rule lives in one place, so a screen only names itself and adds its own buttons:

- **Title font:** `TrophyRoomsApp.swift` sets the display font on every bar.
- **Top edge:** `RootView` asks every scroll view, sheets included, for the soft scroll edge effect. iOS picked the hard one (a frosted band with a dividing line) on some screens. Don't set `scrollEdgeEffectStyle` or `scrollEdgeEffectHidden` on a screen. Home's pager keeps the effect always on, and the soft style keeps that invisible over the empty background. The soft style doesn't reach a pager inside another (Collection's), so `TabPager` hides that one's effect until its list is scrolled.
- **Title:** every screen and sheet uses `.screenTitle(_:)` (`NavigationBarModifier.swift`), which shows it inline. Don't pair `navigationTitle` with `navigationBarTitleDisplayMode` by hand. A tab's root screen uses `.navigationBar(title:)`, which adds the account button (or Sign in) and Share. The admin list screens keep plain `navigationTitle` and their large titles.
- **Pinned controls:** a list's filter pills (and its totals line) that stay under the bar go in `.pinnedControls { … }` (`FilterComponents.swift`), as Library and Collection do. It's `safeAreaBar(edge: .top)`, so content scrolls under them and fades behind them like behind the bar. Never stack them in a `VStack` above the scroll view: that makes a fixed header block.
- **Sorting and filtering:** the pills hold one choice that splits the list (All, Complete, Sealed; All and the priorities; For sale and Sold), and only the choices with items, so the row fits without scrolling. For sale always shows, so the sell list keeps a first page. The list of choices must not depend on the selected one: a tab that goes away mid-swipe makes the pager lose its place. Every other filter (platform, region, condition, games or products) and the sort and Group by platform live in `SortMenu` in the nav bar (`SortGroupControls.swift`), each filter a `.pickerStyle(.menu)` submenu. Never a row of sort, group or dropdown buttons above the list.
- **Buttons:** each screen's own, since they differ (Edit in admin, Share, Save). Icon buttons follow the tab picker, the model for spacing: the label gets `.barIcon()` (15pt semibold in a 44pt slot), and two or more side by side go in one `ToolbarItem` as `BarButtons { … }`, so they share one capsule with nothing between the slots. Never several separate `ToolbarItem`s in one corner: iOS spaces those its own way, unlike the tab picker. A tab root passes its trailing icons to `.navigationBar(title:) { … }`, which puts them in the same group as Share and the account button.

## Components to reach for

The catalog port builds on these, so existing inits don't change. A new parameter needs a default value, and a rename or init change gets a message to the port first.

**Tokens and helpers (`Theme.swift`)**
- `Hairline()`: a full-width 1pt `line` rectangle.
- `SectionLabel(_ text:)`: the small uppercase `text3` label.
- `.themedGroupedList()` and `.themedGroupedRows()`: see Layout.

**Buttons (`Views/Components/ButtonStyles.swift`)**
- Buttons are Apple's Liquid Glass: never draw a rectangle or capsule behind a button label by hand. Both styles below are `CapsuleButtonStyle`, Apple's glass capsule at `.large` size with its own font, press response and disabled state.
- `.buttonStyle(.primary)`: `.glassProminent`, glass tinted `text` with the label drawn in `bg`. A `Button(role: .destructive)` tints `destructive` instead.
- `.buttonStyle(.secondary)`: `.glass`, clear glass with a `text` label (`destructive` for the destructive role).
- `.menuStyle(.secondary)`: the same button for a `Menu`, like the release picker. Never `.menuStyle(.button)` with `.buttonStyle(.secondary)`: a menu ignores our button style and shows plain text.
- Buttons that sit side by side (the sign-in providers, the duration presets) go in one `GlassEffectContainer`, so their glass is rendered together.
- `CapsuleButtonStyle(prominent:size:)` for another size or a choice that switches between the two, like the play journal's duration presets (`.small`).
- `.buttonStyle(.ghost)`: a `text` label only. Pressed is opacity 0.85 and disabled is 0.4.
- `.buttonStyle(.icon)`: a 13pt icon on a small glass circle, for a button that shares a row with other content (Sync, Connect, Home's Filter, and the pencil that edits a run, a copy or a saved value). Taps count out to 44pt. No word there: a capsule crowds the row's text and wraps when the text is large. Write it as `Button("Sync Steam", systemImage: "arrow.triangle.2.circlepath")`, since VoiceOver reads the title. `IconButtonStyle(prominent:)` fills the circle while it's on, like Filter.
- `RemoveButton(title:role:isBusy:action:)`: the X at the end of a row (Disconnect, Unlink, Unblock). It opens a menu with that one action by name, because an icon can't say what it's about to undo.
- For a full-width button, put `.frame(maxWidth: .infinity)` on the label. For a spinner while it works, put `.loadingLabel(isLoading)` on the label instead of swapping the label for a `ProgressView`, so the button keeps its size; a primary button passes `tint: Theme.bg`. Nav bar Save buttons still swap to a `ProgressView`, as iOS does.
- Sign-in provider buttons (`AuthView.swift`) tint the same `.glassProminent` capsule with each brand's color (`providerButtonStyle`), so they match the Continue button. The glass's edge is their outline.

**Covers (`Views/Components/GameCoverGrid.swift`)**
- `GameCoverCell(coverUrl:title:aspectRatio:cornerRadius:overlay:)`, 3:4 and 4pt corners by default: the cover with its ring. A nil or failed URL shows `GameCoverPlaceholder`, the title's first letter in display 28 on `surface`. Use it for every cover, including small ones in rows (`.frame(width: 48)`).
- `CatalogGrid(viewModel:games:filters:skeleton:header:empty:)` (`CatalogGrid.swift`): the catalog as covers alone, each opening its game, with its loading, error and empty states and infinite scroll. Home's games, under the shelves, and Search's before you type. Both open on `SortOption.random` and reload on the way out of the tab, so every visit shows other games.
- `PlatformIcon(slug:name:size:)`: a platform's logo from `Assets.xcassets/Platforms` (`platform-<slug>-logo`, vector PDFs made from the web's SVGs with `rsvg-convert`), so it shows at once and offline. `name` is the VoiceOver label; leave it out when text beside it names the platform. Without a logo, the name shows. A new platform gets its PDF the same way.
- `PlatformIcons(platforms:size:)`: several logos, once each. `.platformIcons(_:leading:)` puts them beside a title on its first line: after it in a row, before it on a cover card (`CoverCard`), as on the web.
- Copies and regions read as collectors write them, the same on the web:
  - `CopyLine(copy:fallback:)` shows a copy: "Sealed", "CIB", "Boxed", "Box only" and so on, with "+ extras" after, then the condition ("CIB", a gap, "Good"). A loose copy (a game with no box) is its medium's SF Symbol (`opticaldisc`, `sdcard`, `ticket`). VoiceOver hears it in words, "Loose disc, Good". The logic is `Copy.completeness`. Rows use `CopyLine`; cover cards put the shorthand on the cover as `CopyTag` (bottom-left corner, dark fill with a hairline) and only the condition under the title.
  - Cards and rows show `Region.code` (NTSC-U, NTSC-J, PAL, PAL-AU, NTSC-K, NTSC-C, BR, Region free) through `Product.line`, which leaves the format out. Pickers and the product details use `optionLabel`, "North America (NTSC-U)", which teaches the code.
  - Cards and rows show platforms as logos: Library, Trophy Room, Collection's cards, the journal, the product page's releases and the Game page header. Library's "played on" line shows the device's logo too.
  - Names stay where the platform is picked or read: release and device pickers, the Home platform filter, the product form, sentences ("Mario on Nintendo Switch"), a run's name on the Game page, the grouped grids' platform headers (logo and name) and admin. Leaderboard rows keep the name until the API sends the platform's slug.
- The overlay badges (`StatusOverlayBadge`, `RegionOverlayBadge`, `CollectionConditionOverlay`, `PriorityOverlayBadge`, `ItemTypeOverlayBadge`, `ConditionOverlayBadge`, `GroupIndicatorOverlay`, `SoldStatusOverlay`, `PriceOverlay`) are neutral chips: a symbol or short text in `text` on `bg` at 0.8, 4pt radius. Each has a VoiceOver label, because the color no longer carries the value.
- `PlatformGridSectionHeader` and `PlatformSectionHeader` share `PlatformHeaderLabel` (`SortGroupControls.swift`): the small uppercase label with its count on the same row.

**Shelves and feeds**
- `CoverShelf(title: String, entries: [CoverShelf.Entry], destination: @ViewBuilder (CoverShelf.Entry) -> some View)`, with `CoverShelf.Entry(id:title:coverUrl:caption: = nil)`. A display 22 heading over a horizontal row of 100pt covers, each with a two-line title and an optional `text3` caption. It renders nothing when `entries` is empty. It isn't generic, so `[CoverShelf.Entry]` can be built before the call. The profile's pinned lists use it, with the rank as the caption.
- `ActivityFeedRow(activity: ActivityEntry)`: an SF Symbol (a platinum is `trophy.fill` in `platinum`, a single trophy is `star.fill` in its tier color), the name in `text` with the relative date in `text3` on the same row, then a line in `text2`. A single trophy adds the game title in `text3` under it. The API sends `type` "trophy" for a Platinum and "achievement" for one trophy. No box: callers put `Hairline()` between rows.

**Trophies (`Views/Components/TrophyList.swift`, `TierProgress.swift`, `TierBadge.swift`)**
- `AchievementRow(achievement:tracksProgress:canToggle:revealsDescription:onToggle:earnedAt: Date? = nil)`. `earnedAt` shows only when the trophy is earned and the date is set.
- `TrophyListView`, `TrophyControls` and `trophyCard()` (which now returns the view unchanged).
- `TierProgress(tiers: [TierProgress.Tier], showsEarned: Bool)` with `TierProgress.Tier(tier:earned:total:)`: one bar split per tier by share, filled to the earned fraction, over a "2 / 3 Gold" line. A PLATINUM entry and empty tiers are dropped. Put the total once, elsewhere, in the display font. `segments(_:)` is covered by `Trophy RoomsTests/TierProgressTests.swift`.
- `TierBadge(tier:)`: the uppercase tier name in the tier color. It never truncates.

**Controls**
- `InlineTabPicker(selectedTab:tabs:)` with `InlineTab(title:icon:value:)`: icons in the nav bar's leading slot, built from `BarButtons` and `barIcon()`. The active one is `text` on a 36pt `lineStrong` circle, like the tab bar's selection, and the rest are `text2`. The circle fades between tabs rather than sliding. Dragging a finger across the icons moves the selection to the one under it, as on the tab bar. `title` is the VoiceOver label.
- `TabPager(selection:tabs:page:)`: a tab's pages side by side, to swipe between, as Home, Library and Collection do. The page's own tabs (`InlineTabPicker` or `TabPills`) set the same `selection`. A pager can sit inside another: Collection's three views each page through their own pills, and a swipe past the last one goes to the next view. Each view keeps its pill. The bottom tab bar doesn't always shrink on scroll in a pager.
- `TabPills(selection:tabs:title:count:)` (`FilterComponents.swift`): the row of pills that picks a `TabPager` page, as in Library and Collection. It scrolls the selected pill into view.
- `.fadesBehindSideBar()` and `.fadesBeforeSideBar()` (`SideBarFade.swift`): iPhone Duo keeps the tab bar, nav buttons and clock in a column at the side. Put the first on each page of a row of pages and the second on a row that scrolls sideways, so nothing shows behind the column. `TabPager`, `FilterBarContainer` and `CoverShelf` already do. On other devices they do nothing.
- `FilterPill(title:count:isSelected:color:action:)` and `FilterChip(title:isActive:activeColor:)`: text segments, the count in `text3`, the active one `text` with the underline. `color` and `activeColor` are ignored. Wrap a `FilterChip` in a `Button` with `.buttonStyle(.plain)` for text tabs, as Home's leaderboard and activity tabs do. `FilterBarContainer` scrolls a row of them.
- `View.activeUnderline(_ isActive: Bool)` (`FilterComponents.swift`) draws the 1pt `text` underline under the active filter pill.
- `SortMenu(sort:groupByPlatform:)`: the nav bar's ⇅ menu with the sort choices and, given a binding, Group by platform, as Library uses it. With `offersFilters:isFiltered:filters:` it adds a Filter section, its icon turns into the filter icon, and it sits on the tab picker's selection circle (`barSelection`) while a filter is on. VoiceOver hears "Sort" or "Sort and filter", the current sort, and "filtered".
- `PasswordField(title:text:contentType:)`: a password with an eye that shows it, on sign-in, sign-up and when changing the password. One field, never a second one to type it again.
- `CodeBoxes(code:onComplete:)`: the six boxes for an emailed code, on sign-up and when changing the password. It fills from the Mail suggestion and runs `onComplete` on the last digit.
- `PaginationBar(currentPage:totalPages:totalCount:itemNoun:isLoading:showsEndJumps:onGoToPage:)`: secondary buttons and a page indicator that opens the jump sheet.
- `CollapsibleStatsBar(stats:collapsedSummary:isExpanded:)` with `StatItem(title:value:icon:color:)` and `StatCard`: display 28 numbers over `text3` labels, split by thin vertical rules. `color` is ignored.
- `ProgressBar(progress:height:backgroundColor:foregroundColor:label:)`: 4pt tall by default, a `text` fill with square ends on a white 0.08 track.
- `ExpandableText(content:lineLimit:font:foregroundColor:)`: `text2` by default, with "See more..." in `text`.
- `Tag(_ text:icon:tint:style:)` and `TypeBadge(_:icon:color:style:)`, plus the badge views built on them: plain `text2` text with an optional SF Symbol. `tint`, `color` and `style` are ignored. Over cover art, use the overlay badges instead.

**People**
- `ProfileAvatar(url:name:userId:size:framed:)`, 80pt by default: a circle. Without a picture, the web's initials (first and last word, else the first two letters, else the end of the id) in `text` on `surface`. `framed` is ignored.
- `ProfileAbout(profile:)` and `ProfileShowcases(profile:)` (`ProfileDetailsViews.swift`).

**States**
- `CabinetLoadingView(_ message:, layout: .rows | .filteredRows | .grid | .covers | .totals | .journal | .game(signedIn:) | .dlc(signedIn:) | .product(signedIn:) | .profile | .shelves | .home(shelves:) | .leaderboard(hasSubtitles:) | .activity | .platinum | .trophies(ticks:) | .dlcTrophies(ticks:))`: the pulsing skeleton (bones in `tertiarySystemFill`, because `surface` is invisible on `bg`). Its text bones are sized by hidden text in the real font. It respects Reduce Motion.
- `EmptyStateView(icon:title:subtitle:actionTitle:action:)`: a 32pt SF Symbol in `text3`, the title in `text`, the subtitle in `text2`, and a secondary button. `icon` is an `EmptyStateView.Icon`, named after the Lucide icon the web shows for the same state; the copy matches the web's `EmptyState`. It sits at the exact middle of the screen (`centeredOnScreen()`); in a scroll view under a header, give the content room with `fillsScrollView(when:)`.
- `ErrorStateView(_ message:, retryAction:)`: the same, titled "Something went wrong", with a secondary "Try again".
- `CabinetEmptyState(title:message:)`: title and message only, for the collection-style tabs.
- `LoadingStateView(_:)` and `AsyncContentView`.
- `SignInPrompt(icon:message:onSignIn:)`: the tab's `EmptyStateView` with a primary "Sign in" under it, centered the same way.

## State patterns

- **Loading:** a `CabinetLoadingView` shaped like the real layout, with room for its totals, headings and filter pills, so nothing moves when the content lands. Add a layout there when none fits.
- **Error:** `ErrorStateView` with the error message and a retry. Never an inline red `Text("Error: …")`.
- **Empty:** `EmptyStateView` or `CabinetEmptyState`, with one next step if there is one. Hide a section that would only have a heading.
- **A section inside a fuller screen** that's empty or failed gets one line instead: `.subheadline` in `text3`, ending in a period, with a `.ghost` "Try again" (44pt tall) when it can retry. The big state views are for a whole screen.
- **Signed out:** screens still render, the nav bar shows "Sign in", and trophy rows have no tick.
- **Your own rows** on leaderboards add "(you)" after the name in `text3`, with no background highlight.

## Trophy rules

- Icons are 40pt, 3pt corners, inside a 2pt gap and a 1pt tier-color ring with 4pt corners.
- Unearned trophies get `.saturation(0).colorMultiply(Color(white: 0.65))`, the web's `grayscale brightness-[0.65]` (SwiftUI's `.brightness` adds, the web's multiplies). Their title goes to `text2`.
- Tier names use `TierBadge`. Tier color is never the only signal: the name or a VoiceOver label always says the tier.
- The Platinum stays out of every count and every bar (`withoutPlatinum`). Its status shows only in the Platinum frame.
- Descriptions start hidden behind the eye toggle.
- The tick is a 24pt circle in `text2`. Ticked, it's filled `text` with a `bg` checkmark. It keeps a 44pt hit area. The Platinum never gets one.

## Copy rules

- Sentence case for labels, buttons and titles: "Edit profile", "Account settings", "Sign in".
- No em dashes in UI copy.
- No dots (·) or other marks between facts. A line of facts is `Facts(facts: […])` (`FlowLayout.swift`), which sets them apart with a gap. Plain strings (menus, picker rows, VoiceOver labels) use commas.
- Apostrophes are curly (’) in every string people see. Developer-only asserts and `fatalError` text can stay plain.
- Error and confirmation messages are one or two short sentences, each ending in a period. A failure starts with "Couldn’t" and adds a next step when there is one: "Couldn’t search. Try again in a moment." Never "Failed to", "Unable to", "Please try again", "successfully" or an exclamation mark. Alert and screen titles ("Something went wrong") take no period. Messages from the API already follow the same rule.
- No filler: no tags, no subtitle under a heading, no small label above a heading.
- Show each number once per screen and keep the fullest version.
- Status, priority, type, region and condition are `text2` text with an SF Symbol where it helps. Never color them, not even high priority, fair condition or "no game" (the owner ruled on 2026-12-11). Every `*Color` and `badgeColor` property returns `text2`.
- Use an icon instead of a text badge when the icon says the same thing.

## Banned

- gradients in our own content, except a scrim that fades an image into the screen
- glass or blur in our own content, toasts aside
- shadows, colored left stripes, bento grids, rows of three feature cards, emoji headings
- animations that move or scale on press, and anything animating in, toasts aside. Our own animations change color or opacity over about 150ms. System push, sheet and menu transitions stay
- colored categories, new accent colors, new fonts, new dependencies, and icons other than SF Symbols
- uppercase headings
- a custom tab bar, hand-drawn nav bars, or rebuilt system sheets, menus and alerts
- looking like the PlayStation or Xbox app, or tied to one platform
- cabinet leftovers: wood, brass, crimson, Anton, Yellowtail, offset text shadows, silhouette trophies, plaques and shelf edges
- any change to the logo or `TrophyRoomsIcon.icon`

## Accessibility

- Dynamic Type everywhere: Apple text styles, `Theme.display(_:relativeTo:)`, and `@ScaledMetric` for fixed sizes. Check new screens at Settings > Accessibility > Larger Text, at maximum: things wrap or truncate, never overlap. `FlowLayout` wraps rows of stats or tags.
- VoiceOver: keep existing labels, and add one wherever color or punctuation carried the meaning (status chips, "!!!" priority, "CIB").
- Hit targets are at least 44pt.
- Reduce Motion: the skeleton pulse already respects it. Use `Motion.animate` and `cabinetAnimation` for anything new.

## Checking your work

There's no CLI build, and the owner checks every change on their iPhone.

- **Never run `xcodebuild`.** Type-check instead, from the repo root, against the modules from the owner's last Xcode build:

  ```sh
  P=$(ls -td ~/Library/Developer/Xcode/DerivedData/Trophy_Rooms-*/Build/Products/Debug-iphoneos ~/Library/Developer/Xcode/DerivedData/Trophy_Rooms-*/Index.noindex/Build/Products/Debug-iphoneos 2>/dev/null | head -1)
  files=(); while IFS= read -r -d '' f; do files+=("$f"); done < <(find "Trophy Rooms" -name "*.swift" -print0)
  xcrun -sdk iphoneos swiftc -typecheck -target arm64-apple-ios26.0 -swift-version 5 -I "$P" -F "$P/PackageFrameworks" "${files[@]}" 2>&1 | grep "error:"
  ```

  No output means it passed. If it says a module was "built with SDK" older than the installed one, ask the owner to build once in Xcode (Cmd+B).
- **Tests:** to type-check a Swift Testing file too, add it to the same call with its `@testable import Trophy_Rooms` line removed, plus `-F /Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/Library/Frameworks -plugin-path /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift/host/plugins/testing`. Running them needs the owner's Cmd+U.
- **Phone check:** run `open "Trophy Rooms.xcodeproj"`, then ask the owner to build to their iPhone and open the exact screens you changed. Keep each check to a couple of minutes. Hold every commit until they confirm.
- SourceKit errors like "Cannot find 'Theme' in scope" are single-file index noise. The type-check is the real gate.
- New files go in existing folders (`Trophy Rooms/`, `Views/`, `Views/Components/`), so Xcode's synchronized groups pick them up without `project.pbxproj` edits.

## Committing in the shared checkout

Other sessions edit and commit in this same folder.

- Never run `git stash`, and never switch branches.
- Commit only your files, from a private index. `git diff --cached --name-only` must print nothing first. To commit a state that isn't on disk (two commits touching one file), hash a scratch copy of the file instead of the file itself.

```sh
export GIT_INDEX_FILE=<scratch>/idx
old=$(git rev-parse HEAD)
git read-tree HEAD
git update-index --add --cacheinfo 100644,$(git hash-object -w "<file>"),"<file>"   # once per file; --remove for a deleted file
new=$(git commit-tree -p $old -m "<message>" $(git write-tree))
git update-ref refs/heads/main $new $old
unset GIT_INDEX_FILE
git reset -q -- "<files>"
git show --stat $new   # must list only your files
git push origin main
```

Each commit is small and conventional (`style:`, `fix:`, `refactor:`, `feat:`, `chore:`, `docs:`), with no attribution lines.

## Where the code and the spec differ

- `TierProgress` takes `[TierProgress.Tier]`, a small struct, not tuples.
- `CoverShelf` isn't generic, so `CoverShelf.Entry` can be named on its own.
- `InlineTabPicker` stays icon-only in the nav bar, with a circle behind the active icon.
- The profile's stats wrap with `FlowLayout` under one hairline, like the web's, and its tier totals are `TierBadge` plus a count, with no bar.
- `ErrorStateView` has a fixed title, "Something went wrong", like the web's.
- The spec says today's alert categories (high priority, fair condition, "no game", `Cabinet.Tint.alert`) turn `destructive`. The owner overruled that on 2026-12-11: they're `text2` like every category.
- Leaderboard rows always show initials, because `LeaderboardEntry` has no avatar URL.
- Nav bar titles don't scale with Dynamic Type: `UINavigationBarAppearance` takes a fixed `UIFont`, where the spec says "relative to .headline".
- The spec's 6pt rectangular buttons are gone: on 2026-12-14 the owner asked for Apple's Liquid Glass buttons, so `.primary` and `.secondary` are `.glassProminent` (label in `bg`, because the tint is off-white) and `.glass`.
- `SectionLabel`, `themedGroupedList()`, `themedGroupedRows()`, `PlatformHeaderLabel` and `activeUnderline(_:)` were added while building. The spec doesn't name them.
