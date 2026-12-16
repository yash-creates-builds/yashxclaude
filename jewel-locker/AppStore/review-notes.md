# Notes for App Review (paste into "App Review Information → Notes")

Jewel Chief is a private record of a family's jewellery. After the first piece is saved, the app asks the user to **Sign in with Apple** — the account backs up the locker, encrypted, to the user's own iCloud (CloudKit private database) so it can be restored on a new iPhone. No demo account is needed: use any Apple ID. Account deletion: Settings → Your account → Delete account.

How to test:
1. Onboarding: tap Continue twice, then "Open my locker".
2. Tap **+** → "Choose a photo of the bill" and pick the attached sample bill photo (or "Add without a bill" and enter 10 g, 22K).
3. The form fills in from the bill. Tap **Save to locker**.
4. Open the piece → "Check bill" to see the bill check.
5. **Value** tab shows invested vs current worth; **Sell** tab makes a proof PDF.

Permissions:
- Camera — to scan bills and photograph jewellery. Photos stay on the device.
- Face ID — optional app lock (Settings → Lock with Face ID).

Data: nothing is collected or sent anywhere. The only network request downloads published gold/silver rates (no personal data).
Values are clearly labelled as gold-only estimates, not certified valuations. The app does not buy, sell, lend or give financial advice.
