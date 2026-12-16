# Notes for App Review (paste into "App Review Information → Notes")

Jewel Chief is a private record of a family's jewellery. **No account is needed** and no demo login is required. Sign in with Apple is optional (Settings → Account). Data is stored on the device and, if the user is signed in to iCloud, synced through the user's own private CloudKit database (Settings → iCloud → Sync with iCloud). Deleting all data: Settings → Delete all my data.

How to test:
1. Onboarding: tap Continue, then "Open my locker".
2. Tap **+** → "Choose a photo of the bill" and pick the attached sample bill photo (or "Add without a bill" and enter 10 g, 22K).
3. The form fills in from the bill. Tap **Save to locker**.
4. Open the piece → "Check bill" to see the bill check.
5. **Value** tab shows invested vs current worth; **Sell** tab makes a proof PDF.

Permissions:
- Camera — to scan bills and photograph jewellery. Photos stay on the device / the user's own iCloud.
- Face ID — optional app lock (Settings → Lock with Face ID).

Data: the developer collects nothing. The only network request made by the app itself downloads an indicative gold/silver market rate (no personal data). Users can enter their own jeweller's rate instead.
Values are clearly labelled as gold-only estimates, not certified valuations. The app does not buy, sell, lend or give financial advice.
