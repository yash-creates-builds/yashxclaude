# Jewel Chief (iOS)

Store, check and value all your family's jewellery — in one private, beautiful vault.

Native iOS 17+ app · Swift + SwiftUI · SwiftData · MVVM · English / हिन्दी / ગુજરાતી.

---

## Run it

| Step | Command / action |
|---|---|
| 1. Install XcodeGen (2.38+) | `brew install xcodegen` |
| 2. Generate the project | `cd jewel-locker && xcodegen` |
| 3. (Optional) live gold rates | copy `JewelLocker/Resources/Config.example.plist` → `Config.plist`, add your API key, run `xcodegen` again |
| 4. Open & run | `open JewelLocker.xcodeproj` → pick your Team in *Signing* → Run |

- Needs **Xcode 16 or newer**.
- Without an API key the app still works: users type "My jeweller's rate today".
- Bill scanning + jewellery cut-outs need a **real iPhone** (the Simulator has no document camera and no subject lifting — the app falls back to "choose a photo" and the plain photo).

### Tests

- Logic modules (parser, checker, valuation, rates, gate, backup crypto): `cd Packages/JewelKit && swift test` on a Mac.
- Everything: **Product → Test** in Xcode (scheme `JewelLocker`).

---

## Where things live

```
jewel-locker/
├─ project.yml                 ← XcodeGen spec. APP_DISPLAY_NAME = product name (one place)
├─ Packages/JewelKit/          ← separate, testable modules
│  ├─ JewelCore                Purity, jewellery types, ₹ formatting (₹1,25,000 / ₹1.25L), Brand
│  ├─ BillParser               bill text → weights, purity, rate, making, GST, HUID, total…
│  ├─ BillChecker              6 friendly checks → "Looks fair" / "N things to ask"
│  ├─ ValuationEngine          net wt × purity × 24K rate, resale, breakdowns
│  ├─ GoldRateService          API fetch, cache, "updated 2h ago", manual override, offline
│  ├─ EntitlementService       FeatureGate (isPlus = true in v1)
│  ├─ BillScanner              VisionKit scanner + on-device Vision text recognition
│  ├─ PhotoStudio              Vision subject lifting (cut-out) + image tools
│  ├─ PDFExporter              proof / insurance PDF
│  └─ VaultSecurity            Face ID lock, AES-GCM backup file, file protection
└─ JewelLocker/                ← the app
   ├─ App/            app entry, root (lock + privacy cover), tabs
   ├─ DesignSystem/   colours, fonts, components, studio tile, shimmer, journey strip
   ├─ Models/         SwiftData models, draft, backup archive
   ├─ Features/       Onboarding · Locker · AddItem · BillCheck · NetWorth · Sell · Settings · Lock
   ├─ Services/       rates store, image cache, value history, photo processing
   └─ Resources/      Assets (colours + dark mode, line-art SVGs, icon), fonts, String Catalogs, config
```

---

## How the main flows work

**Add from a bill (goal: under 60 s)**

```
Scan (VisionKit) → read text on-device (Vision) → BillParser → pre-filled form ("from bill" marks) → Save → shimmer + haptic
```

**Bill check (goal: understood in under 10 s)**

| Check | "Ask" when… |
|---|---|
| Maths | weight × rate ≠ gold value, or parts ≠ total (±1% or ₹50) |
| Net weight | gross − stones ≠ net, or net > gross |
| Gold rate | bill rate > market rate + 3% (only for bills ≤ 7 days old) |
| Making | making + wastage above the usual range for that type |
| GST | missing, or not ~3% |
| HUID | missing or not 6 characters |

Each "ask" comes with a polite question to say to the jeweller.

**Valuation**

- Value = net weight × purity factor (24K 0.999 · 22K 0.916 · 18K 0.750 · 14K 0.585) × 24K rate/g
- Resale = value × (1 − deduction %), default 8%, adjustable (range shown ±3%)
- Gold only — stones are stored, never valued.

---

## Money hooks (v1 is free)

- `FeatureGate.isPlus` is **true** (Info.plist `LockerPlusForAll`).
- Plus features already ask the gate: unlimited items (free = 15), unlimited proof PDFs (free = 3), insurance report, iCloud backup, Family Vault, price alerts.
- To test the free tier: set `LockerPlusForAll: false` in `project.yml`.
- Phase 2: add a StoreKit 2 type that conforms to `EntitlementProviding`. No purchase screens are built yet.

---

## Privacy

- No account needed (Sign in with Apple is optional), no analytics, no ads. Text recognition and cut-outs run on the phone.
- iCloud sync (on by default): SwiftData + CloudKit **private** database `iCloud.com.jewelchief.app`. Only the user's Apple ID can read it. Turn off in Settings → iCloud. Value history stays on the phone.
- SwiftData store folder uses iOS Data Protection.
- Optional Face ID / passcode lock; app-switcher cover; "hide values" toggle.
- Backup = one `.jlbackup` file: PBKDF2-SHA256 (310k rounds) → AES-GCM. Lost password = no restore (by design).

---

## Before each App Store release (checklist)

| # | Step | Where |
|---|---|---|
| 1 | **Once, and again whenever the data models change:** run the app from Xcode on a device/simulator signed in to iCloud, with launch argument `-initCloudKitSchema` (Scheme → Run → Arguments). This creates the record types in the CloudKit **Development** environment. | Xcode |
| 2 | CloudKit Console → `iCloud.com.jewelchief.app` → **Deploy Schema Changes** to Production. Without this, sync silently fails for App Store users. | icloud.developer.apple.com |
| 3 | App ID `com.jewelchief.app` has **iCloud (CloudKit)**, **Push Notifications** and **Sign in with Apple** ticked. | developer.apple.com → Identifiers |
| 4 | Privacy & support pages are live at jewelchief.vercel.app (Vercel project, root `jewel-locker/website`). | vercel.com |
| 5 | Bump `MARKETING_VERSION` in `project.yml` for a new App Store version. Build numbers come from CI automatically. | `project.yml` |
| 6 | Test on a **real iPhone** from TestFlight: scan a bill, add a photo, Face ID lock, export PDF, delete a piece, iCloud sync to a second device. | TestFlight |

Notes:
- Changing a model after release needs a new `SchemaV2` + a migration stage in `Models/Schema.swift`. With CloudKit you may only **add** optional/defaulted properties — never rename or delete.
- Sign in with Apple: Apple asks apps to revoke the token when an account is deleted. Jewel Chief keeps no server account (the identifier stays on the phone), so "Delete all my data" signs out locally. If a server is ever added, add token revocation.

---

## Notes & limits

- **Gold rate API:** default format is goldapi.io (`price_gram_24k`…). International spot rates are lower than Indian retail (duty + GST), so the "My jeweller's rate today" override matters. Use `simple` format for your own endpoint.
- **Bill reading is heuristic.** Indian bills have no standard layout; whatever isn't read is left for the user. Text recognition is set to English — Hindi/Gujarati printed text isn't read.
- **Fonts** (all SIL Open Font License, licences in `Resources/Fonts`): Lora, Noto Serif Devanagari, Noto Serif Gujarati.
- **Language:** follows the iPhone; per-app language is in iPhone Settings → Jewel Chief → Language.
- **Rename the app:** change `APP_DISPLAY_NAME` in `project.yml` (and `Brand.fallbackName` used by tests).
