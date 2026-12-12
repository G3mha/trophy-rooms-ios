# App Store assets

Everything needed to rebuild the App Store listing from scratch. The images
themselves are **not** committed - they are build output, and the PNGs run to
~110 MB per release. What lives here is the source that reproduces them.

Regenerating from the same screenshots produces byte-identical cards, so the
generator is the archive.

```
AppStore/
├── listing.md          copy for the product page (verified under Apple's limits)
├── review-notes.md     what goes in App Review Information
└── generator/
    ├── generate.py     builds the 11 promo cards, then the upload-sized set
    ├── out/            (ignored) full-size cards + the HTML each was rendered from
    └── upload/         (ignored) resized to the exact dimensions ASC accepts
shots/                  (ignored) raw simulator screenshots - the only manual input
```

## Rebuilding

**1. Retake the screenshots.** Run the app in the simulator and capture the
twelve shots below into `AppStore/shots/`. Names matter - `generate.py` looks
them up by filename.

| iPhone (6.9", e.g. 16 Pro Max) | iPad (13", e.g. Pro M4) |
| --- | --- |
| `ip-home.png` | `ipad-home.png` |
| `ip-library.png` | `ipad-library.png` |
| `ip-collection.png` | `ipad-collection.png` |
| `ip-trophies.png` | `ipad-trophies.png` |
| `ip-journal.png` | `ipad-detail.png` |
| `ip-logplay.png` | |
| `ip-detail.png` | |

Production has no data until launch day, so the current shots (2026-12-12) came
from the catalog-model Debug build running against a local API, signed in as
the App Review demo account. That account was seeded with
`seed-demo-account.catalog.ts`, the catalog model's version of the backend's
`scripts/seed-demo-account.ts`. It isn't committed yet; a copy sits next to the
shots. Re-run the seed right before you retake them: the play streak decays,
and a screenshot showing a 0-day streak undersells the feature.

**2. Build the cards.**

```bash
python3 AppStore/generator/generate.py
```

Needs Google Chrome at the standard `/Applications` path; it renders each card
headless at an exact pixel canvas, and loads Hanken Grotesk from Google Fonts,
so it needs a network connection. Takes about 20 seconds. No Python packages
are required.

**3. Upload** with fastlane, from the repo root:

```bash
fastlane cards version:"2.0.0"
```

That replaces the screenshots on a version that isn't live yet and creates the
version if needed. Apple won't change a live version's screenshots. It touches
nothing else. At release, `fastlane store` uploads the same cards along with
the release notes.

## Why two sizes

The cards render at the native 6.9" and 13" canvas (1320×2868 and 2064×2752),
then downsample to 1284×2778 and 2048×2732. Those are the 6.5" iPhone and 12.9"
iPad slots, and App Store Connect rejects anything that is not an exact listed
size - uploading the native sizes fails. `generate.py` does this in its last
step; use `upload/`, not `out/`.

## Design

The cards use the app's "let the art do it" look, from
`.claude/skills/trophy-rooms-design/SKILL.md`. The ground is the app's
near-black (`#0b0b0c`), and the screenshots bring all the color. Each card has
a sentence-case headline in Archivo Expanded, loaded from the app's own
`Trophy Rooms/ArchivoExpandedDisplay.ttf`, and one plain line under it in
Hanken Grotesk. The device is a plain dark bezel with a hairline ring and no
shadow.

The copy comes from `listing.md`. Keep it plain: no em dashes, no hype, and no
number that a screenshot contradicts. The Home shot shows the local catalog's
game count, which isn't the listing's "more than 28,000", so the Home card
quotes no number.

The logo isn't on the cards. Its trophies carry other companies' platform
marks, and the store already shows the app icon next to the screenshots.

Each card composes the device at a different angle, offset and scale so the set
reads as a series rather than one template repeated. Keep that variety if you
add cards.
