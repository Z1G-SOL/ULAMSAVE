# UlamSave - Flutter + Firebase (FREE Spark plan, MVC)

No Cloud Functions, no Storage, no billing. Needs Flutter >= 3.24 and Node (only for `firebase deploy`).

## Setup
1. Firebase console: **Authentication -> Sign-in method**: enable **Anonymous** and **Google**. Create **Firestore** (production mode).
2. Add your debug SHA-1 to the Android app (Project settings) and put the new `google-services.json` in `android/app/`.
3. `firebase login` then `firebase use ulamsave` then `firebase deploy --only firestore`
4. **Admin**: sign in once at the Admin portal, copy the UID shown, then in Firestore create `admins/<UID>` with field `ok: true`.
5. `flutter pub get` and `flutter run`. Admin portal -> Places -> "Add sample Davao landmarks" -> Setup.

## Free-plan design
- Reservations run as a Firestore transaction in the app (`OrderService.reserve`).
- Expired reservations (15 min) are cancelled by the app every minute while it is open (`ExpiryController`); servings are returned once.
- Commission payment is computed and submitted by the app; the admin verifies it.
- Images (GCash QR) are compressed and stored inside Firestore as data URLs (max ~400 KB).
- Trade-off: rules are weaker than with Cloud Functions (clients can change stock/orders within the rules), fine for a class project.

## MVC
`models/` data - `views/` screens and widgets - `controllers/` use-cases - `services/` Firebase access - `utils/` helpers.
