# Shared toasts: design and plan

**Goal:** Trophy Rooms shows its messages in the same toast as Shiny Radar, from one copy of the code. Approved on 2026-12-26, with the error pop-ups included.

**Architecture:** The toast and the shared-account notice become a Swift package, `SharedAccount`, in the public `shared-account` repo, next to the React package both websites use. Each app passes its colors, and where the notice's two links go.

## Approaches

1. **A Swift package in `shared-account` (picked).** Both websites already share their account screen from there.
2. A repo of its own. One more thing to release, for the same result.
3. A copy in this repo. The two would drift apart. This repo is public too, so it wouldn't keep the code private.

## Constraints

- iOS 26, Swift 5 mode in both apps, main actor by default.
- Shiny Radar looks and behaves as it did.
- The notice uses Shiny Radar's wording. The `seen` keys stay (`sharedAccountNotice_<id>` here, `shared-account-notice:<id>` there), so nobody who closed it sees it again.
- Nothing is committed here until it's been checked on the phone. The package is published after that.

## Package

- `Toast`, `Toaster` and `.toasts(_ edge)`: as they were in Shiny Radar.
- `.errorToast(_ errors: Binding<String?>..., edge: = .bottom)`: a toast for a screen's own error, used like an alert. Closing it clears the error, and clearing the error closes it. With several errors, the first shows and closing clears them all, as the alerts did.
- `.toastNotice { … }`: a card over a page's bottom edge that steps aside while a toast shows.
- `SharedAccountNotice(seenKey:openAccount:openPrivacy:)`
- `ToastColors`, through `\.toastColors`, and `LinkButtonStyle`.

## Tasks

- [x] **Package:** the code above, Shiny Radar's `ToasterTests` moved over, a `swift test` job in CI, the README.
- [x] **Shiny Radar:** depend on it. Delete `Toast.swift`, `ToasterTests.swift` and `LinkButtonStyle`.
- [x] **Trophy Rooms, notice:** delete the strip, float the notice on the five tabs' own pages. The suspension banner stays, since it's true for as long as it shows.
- [x] **Trophy Rooms, errors:** every alert with only an OK button becomes `.errorToast`, `adminAlert` included. Alerts that ask something stay.
- [x] **Design guide:** toasts are the exception to the glass, radius and motion rules.
- [x] **Release:** `shared-account` 1.1.0, then both apps move from the local copy to it.

## What a toast changes that an alert didn't

- It doesn't block, so the old error would stay up during the next try. Each write clears its error first.
- It has no title, so a message that leaned on one ("Couldn’t refresh", "Couldn’t sign in with Xbox") says it itself.
- It can cover a button at the bottom edge. The sync screens and the two journal sheets have theirs there, so their toast is at the top.
