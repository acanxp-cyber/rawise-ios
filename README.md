# RateWise for iPhone, iPad and Mac

A SwiftUI rewrite of the web prototype in `../ratewise`, with the same tariff engine, the same ten
languages and the same numbers.

## Read this first

**This project has never been compiled.** It was written on Windows, where no Swift toolchain and no
Xcode exist. The code is complete and the logic was ported line by line from a version whose numbers are
covered by tests, but the first build will probably surface a handful of compiler errors — usually a
renamed modifier or a type inference that needs an explicit annotation. Expect to spend fifteen minutes
on them, not hours.

What *is* verified, because it can be checked without a compiler:

- All 177 string keys referenced by the Swift code exist in the generated table (`npm run check:keys`).
- The ten dictionaries are generated from the web app's own dictionary, so nothing can drift (289 keys ×
  10 languages, checked by `npm run check:i18n` in the web project).
- The tariff tables, seasonal windows, baseline allowances and the sample generator are byte-for-byte the
  same values as the TypeScript engine, which is covered by 37 parser assertions and 4 household runs.

## What you need

- A Mac with **Xcode 15.4 or newer** (the code uses `@Observable`, Swift Charts and StoreKit 2).
- **XcodeGen** (`brew install xcodegen`) — or create the project by hand, see below.
- An Apple Developer Program membership for the App Store parts.

**No Mac?** `.github/workflows/build-check.yml` compiles both platforms on a GitHub-hosted Mac with
signing switched off — no Apple account needed. Push this repository and the errors arrive as an
Actions log. `.github/workflows/upload.yml` archives and uploads once five secrets are set. Both are
explained in `docs/upload-without-a-mac.md`.


## Build and run

```bash
cd ratewise-ios
xcodegen generate          # writes RateWise.xcodeproj from project.yml
open RateWise.xcodeproj
```

Pick the **RateWise** scheme and any iPhone simulator, then Run.

To test the purchase flow without App Store Connect, the scheme already points at
`RateWise/Resources/Products.storekit`, a local StoreKit configuration that sells "RateWise Pro" for
$19.99 with no real money involved. If Xcode complains about that file, delete it and use
**File ▸ New ▸ File ▸ StoreKit Configuration File**, then add the non-consumable `com.example.ratewise.pro`
at $19.99 and re-select it in **Product ▸ Scheme ▸ Edit Scheme ▸ Run ▸ Options**.

### Without XcodeGen

1. **File ▸ New ▸ Project ▸ iOS ▸ App**, name it `RateWise`, interface SwiftUI, language Swift.
2. Delete the generated `ContentView.swift` and `RateWiseApp.swift`.
3. Drag the folders `RateWise/App`, `RateWise/Model`, `RateWise/Generated`, `RateWise/Store`,
   `RateWise/Views` into the project (Create groups, not folder references).
4. Drag `RateWise/Resources/Assets.xcassets` in as well.
5. Set the deployment target to iOS 17.0 / macOS 14.0, add `Info.plist` under
   **Build Settings ▸ Info.plist File**, and add `PrivacyInfo.xcprivacy` to **Copy Bundle Resources**.

## Before submitting: three identifiers

Change these together or the purchase will fail at runtime with a product-not-found error.

| Where | What |
|---|---|
| `project.yml` | `PRODUCT_BUNDLE_IDENTIFIER` and `DEVELOPMENT_TEAM` |
| `RateWise/App/AppStore.swift` | `AppConfig.bundleId`, `AppConfig.proProductId` |
| `RateWise/Resources/Products.storekit` | `productID` |

`docs/app-store-submission.md` walks through the rest: the app record, the in-app purchase, the metadata
in ten languages, the review notes that explain the file import, and the two rejection risks worth
pre-empting.

## Layout

```
RateWise/
  App/
    RateWiseApp.swift     entry point, tab bar on iPhone, sidebar on iPad and Mac
    AppStore.swift        observable app state, the ten-language switch, JSON persistence
  Model/
    Types.swift           plans, seasons, homes, data sources
    Calendar365.swift     the 365-day × 96-slot model year
    Plans.swift           PG&E's six residential tariffs, official prices as of 2026-06-01
    Tariff.swift          what each plan costs for a given usage series
    Usage.swift           the sample home, EV extraction, overnight shifting, bill entry
    GreenButton.swift     CSV and ESPI XML readers
    BuildModel.swift      costs for every plan, the best one, the alerts
    Format.swift          money, month names, 12-hour labels via Foundation
    L10n.swift            runtime language lookup
  Generated/
    Strings.swift         289 keys × 10 languages, generated from the web dictionary
    Languages.swift       the picker's list, generated
  Views/                  nine screens plus the paywall
  Resources/              Info.plist, privacy manifest, StoreKit config, assets, ten .lproj folders
```

## Regenerating the strings

Whenever the web dictionary changes:

```bash
cd ../ratewise
npx tsx scripts/sync-ios.ts      # rewrites Strings.swift, Languages.swift and every .lproj
cd ../ratewise-ios
npm run check:keys               # every key the Swift code asks for still exists
```

## What is not here yet

- **No widgets, no Live Activities, no Shortcuts.** They are the reason to rewrite in SwiftUI rather than
  wrap the web app, and they are the next slice of work, not this one.
- **No iCloud sync.** Homes live in the app's container; a second device starts empty.
- **No OCR.** A bill photo is kept next to the entry grid so you can read the figures off it, nothing more.
  Reading the numbers off a photo is a separate project with a real accuracy cost.
- **Only PG&E.** The engine is written for one utility's tariffs; SCE, SDG&E and the rest need their own
  tariff tables and their own territory baselines.
