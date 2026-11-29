# Getting RateWise into the App Store

Written for someone who has never shipped an app before, because that is the situation.

---

## 0. What has to be true before you start

| Item | Why | Cost |
|---|---|---|
| Mac with Xcode 15.4+ | Nothing else can build or upload | — |
| Apple Developer Program | App Store Connect access, signing certificates | $99/year |
| Paid Applications agreement signed | Without it the paid tier cannot be sold | free, in App Store Connect ▸ Agreements |
| Banking + tax info | Apple cannot pay you without it | free, same place |
| A public URL for the privacy policy | Required field; the app has one on the Legal screen but the store needs a web page | free (GitHub Pages works) |
| A support URL | Required field; a mailto page is enough | free |

The privacy policy URL can be the web prototype's `#/legal` page, published anywhere public. The text is
already written and translated into ten languages.

---

## 1. Three identifiers, changed together

| File | Field | Example |
|---|---|---|
| `project.yml` | `PRODUCT_BUNDLE_IDENTIFIER` | `com.acanxp.ratewise`（已注册，Team B339N2M6D4） |
| `project.yml` | `DEVELOPMENT_TEAM` | `A1B2C3D4E5` |
| `RateWise/App/AppStore.swift` | `AppConfig.bundleId` | `com.yourname.ratewise` |
| `RateWise/App/AppStore.swift` | `AppConfig.proProductId` | `com.yourname.ratewise.pro` |
| `RateWise/Resources/Products.storekit` | `productID` | `com.yourname.ratewise.pro` |

The bundle identifier is permanent once the app is live. Pick the final one now.

---

## 2. Create the app record

1. <https://appstoreconnect.apple.com> ▸ **My Apps** ▸ **+** ▸ **New App**.
2. Platform: **iOS**. (Tick macOS as a second platform later, on the same record — one app, one purchase,
   both platforms, which is what the multiplatform target gives you.)
3. Name: see below. Primary language: **English (U.S.)**.
4. Bundle ID: the one from step 1. SKU: anything unique, e.g. `ratewise-001`.

**The name is the first thing that can block you.** "RateWise" is likely taken. Fallbacks that keep the
search terms: `RateWise: PG&E Plan Compare`, `RateWise Electricity`, `RateWise — TOU Compare`.
30 characters maximum, and it must differ from every existing app by more than punctuation.

Then add the macOS platform on the same record so the two builds share one listing.

---

## 3. Create the in-app purchase

**Monetization ▸ In-App Purchases ▸ +**

- Type: **Non-Consumable**
- Reference name: `RateWise Pro`
- Product ID: `com.yourname.ratewise.pro` (must match `AppConfig.proProductId` exactly)
- Price: **$19.99** (Apple's tiers; $19.99 is Tier 20 in the US)
- Display name: `RateWise Pro` (max 30 characters)
- Description: `Every home you pay for, kept apart. One purchase, no subscription.`
- Screenshot for review: any screenshot showing the paywall. A simulator screenshot is fine.
- **Submit it with the first app version**, or it will sit in "Missing Metadata" and the purchase will
  fail with product-not-found during review.

---

## 4. Metadata

### Subtitle (30 characters)
```
Compare PG&E rate plans
```

### Promotional text (170 characters, editable any time)
```
Upload your PG&E export and see what each rate plan would have cost. Six plans, twelve months, one
number: what you could save. No account, no server.
```

### Description
```
RateWise answers one question: is this the cheapest electricity plan for this house?

Upload the "Download My Data" file from your PG&E account, or type twelve monthly bills. RateWise prices
your actual usage on every residential plan PG&E offers — E-1, E-TOU-C, E-TOU-D, E-ELEC, EV2-A and EV-B —
and shows what each would have cost over the year, month by month.

WHAT YOU GET
• Every plan side by side, against what you pay today
• The cheapest plan for your house, and how much it saves a year
• What changes if the car charges after midnight instead of at 6 PM
• Alerts on the two things that usually cost money: charging at peak, heating at peak
• Hour by hour: when your house actually draws power

BUILT FOR MORE THAN ONE HOUSE
A rental, a second home, a parent's place. Each keeps its own usage file and its own current plan, and
the summary adds them up. One purchase, not a subscription — there is no server here to keep paying for.

PRIVATE BY CONSTRUCTION
Your usage file is read on the device and stays there. No account, no upload, no analytics. The app works
with no signal.

TEN LANGUAGES
English, Español, 简体中文, 繁體中文, Tiếng Việt, 한국어, Tagalog, 日本語, हिन्दी, Português.

WHAT IT IS NOT
RateWise is not affiliated with PG&E and does not switch your plan — that is a phone call or a form on
their site. Every figure is an estimate calculated from published tariff sheets (in effect 1 June 2026)
and your own meter data, not a bill. Daily service charges, CARE/FERA discounts, holidays and community
choice aggregation are not modelled.
```

### Keywords (100 characters, comma-separated, no spaces after commas)
```
PG&E,electricity,tariff,time of use,TOU,EV charging,rate plan,solar,Green Button,bill,energy,utility
```

### Category
Primary: **Utilities**. Secondary: **Finance** (allowed, and where the "save money" intent is searched).

### URLs
- Support: a page with your email
- Privacy policy: the published Legal page
- Marketing (optional)

### Age rating
4+. No user content, no ads, no purchases of virtual currency, no data collection.

---

## 5. Screenshots

Apple requires at least one set; more is better. The sizes that are actually mandatory in 2026:

| Device | Pixels | How to capture |
|---|---|---|
| iPhone 6.9" (16 Pro Max) | 1320 × 2868 | Simulator ▸ File ▸ New Screenshot |
| iPad 13" | 2064 × 2752 | Same, on the iPad simulator |
| Mac | 1280 × 800 minimum | `⇧⌘4` on the running app |

Five shots, in this order, each with a one-line caption you add in App Store Connect:

1. Overview — "What you pay, and what you could pay"
2. Plans — "Every PG&E plan, priced on your own usage"
3. Data — "Upload the file PG&E already gives you"
4. Homes — "Every house you pay for, kept apart"
5. Usage — "See when the money goes out"

The app adapts to all three form factors, so all three sets are real screenshots, not mockups.

---

## 6. App Privacy (the questionnaire)

Answer exactly this; it matches the code.

- **Do you collect data from this app?** No.
- **Tracking?** No.
- Everything else then disappears.

`PrivacyInfo.xcprivacy` in the bundle declares the same thing for the manifest requirement: no tracking,
no collected data types, and the UserDefaults API reason `CA92.1` (the app reads only its own preferences).

---

## 7. Review notes — paste this into App Review Information

```
RateWise compares electricity rate plans using data the user already has.

WHY A FILE IMPORT
PG&E's "Download My Data" (Green Button) export is the only way to obtain 15-minute interval usage for a
household. There is no public API, and the file belongs to the account holder. The app reads that file
locally with a CSV/XML parser; nothing is uploaded. A twelve-month manual entry form is provided for
anyone who cannot get the file.

NO ACCOUNT, NO SERVER
There is no sign-in, no backend and no network code in the app. All calculation happens on device with
Swift. Uninstalling removes every trace.

THE PAID TIER
RateWise Pro is a non-consumable ($19.99) that removes the one-home limit of the free tier. It is not a
subscription because there is no recurring cost to cover.

NOT AFFILIATED
The app is not affiliated with PG&E. Tariff names (E-1, EV2-A) are used only to identify the plans being
compared, and the Legal screen states this in the app's ten languages. Figures are estimates from
published tariff sheets, which the disclaimer says plainly.
```

No demo account is needed, because there is nothing to log in to.

---

## 8. Upload

```bash
cd ratewise-ios
export TEAM_ID=A1B2C3D4E5
export API_KEY=ABC123DEFG          # App Store Connect ▸ Users ▸ Integrations ▸ App Store Connect API
export API_ISSUER=12345678-1234-1234-1234-123456789abc
./scripts/upload.sh ios --validate
./scripts/upload.sh macos
```

The API key's `.p8` file must be at `~/.appstoreconnect/private_keys/AuthKey_$API_KEY.p8`.

If the script fails at signing, the cause is almost always a missing paid-apps agreement or a Team ID that
does not match the certificate. **Xcode ▸ Product ▸ Archive ▸ Distribute App** does the same thing with a
UI and clearer errors, and is a fine fallback.

After upload: App Store Connect ▸ the app ▸ **TestFlight** shows the build once processing finishes
(5–30 minutes). Answer the export-compliance question once — the app declares `ITSAppUsesNonExemptEncryption
= false`, so it is a single click.

---

## 9. Two rejection risks, and what to do about them

**4.2 Minimum Functionality.** Apple rejects apps that are thin wrappers around a website. RateWise is not
one — the tariff engine, the parser, the multi-home store and the StoreKit purchase are all native, and the
review notes say so. The risk is low but not zero: if it comes back under 4.2, the answer is to add the
widget, which is the next thing worth building anyway.

**2.1 App Completeness / placeholder content.** The sample home is real, deterministic and clearly labelled
"Sample data" in the app. Do not ship with any screen showing an empty state that looks broken.

**Not a risk, but worth knowing:** the store listing must not mention that the same content is free on a
website. Nothing in the app or the metadata does.

---

## 10. After it is live

- The $19.99 is what the customer pays. Apple's commission (15% under the Small Business Program, 30%
  otherwise) comes out of it — enrol in the Small Business Program before launch, it takes a form and
  cuts the commission in half below $1M a year.
- A purchase is tied to the Apple Account. "Restore a purchase" is in the paywall for the second device.
- Prices in other storefronts are set automatically from the US price; check the tiers in
  **Pricing and Availability** before release.
