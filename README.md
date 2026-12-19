# FAIRGO – Integrated Project (Phase 5)

This workspace consolidates the previously generated Phase 1–4 source packages.

## Structure
- `mobile/` – Flutter Android passenger app and GPS tracking module.
- `admin/` – React + Supabase administration dashboard.
- `supabase/schema.sql` – initial database schema.
- `supabase/migrations/` – fare formula, trip tracking and admin master-data migrations.
- `supabase/functions/` – fare calculation and trip calculation Edge Functions.
- `docs/` – Kerala fare review register and source notes.

## Integration status
This is a consolidated development workspace, **not a production-certified or fully end-to-end tested application**.
The Phase 3 `trip_tracker.dart` module is included but is not yet wired into the Phase 1 app screens. The existing main screen still uses its earlier foreground-only GPS implementation. Native Android foreground location service is not implemented. The Admin panel and backend functions are included, but complete cross-component testing remains.

## Setup order

### Supabase
1. Create a Supabase project.
2. Run `supabase/schema.sql`.
3. Apply migrations in this order:
   - `20261217_fare_formula_engine.sql`
   - `20261217_trip_tracking.sql`
   - `20261217_admin_masters.sql`
4. Deploy:
   - `supabase functions deploy calculate-fare`
   - `supabase functions deploy calculate-trip`
5. Configure email OTP and a production SMTP provider.
6. Create your first account; grant admin role only through a secure owner-controlled SQL session.

### Flutter
1. Install Flutter SDK and Android Studio.
2. Add Supabase URL and anon key to `mobile/lib/config.dart`.
3. Run:
   `cd mobile && flutter pub get && flutter run`
4. Do not publish until the trip tracker is wired into the app UI and tested on real devices.

### Admin
1. Create `admin/.env` from `.env.example`.
2. Add Supabase URL and anon key.
3. Run:
   `cd admin && npm install && npm run dev`

## Registration status
The app collects mobile number and email and verifies email using OTP. Mobile number is **not yet SMS-verified**. A supported SMS provider and phone OTP flow are required before claiming both are verified.

## Fare data safety
The Kerala fare register contains historical reference values only. They are not marked current/approved. Check the latest Gazette and amendments before publishing. Bus, bike taxi and lorry need separate service-specific/legal treatment.

## Release blockers
- Wire Phase 3 trip tracker into passenger screens.
- Implement Android native foreground location service and persistent notification.
- Implement SMS phone OTP if both channels must be verified.
- Add route matching / road routing and offline GPS queue.
- Add consent, privacy policy, account deletion, retention/deletion and Play Data Safety disclosures.
- Add admin MFA, audit coverage, security tests and backups.
- Test fare formula variants and effective-date boundaries.
- Set application ID, signing, icons, screenshots and Play listing.
- Build and test release APK/AAB.

Never put Supabase service-role keys in Flutter or React. Use only the anon key client-side.


## Authentication update (2026-12-19)
- Registration/login uses email OTP only (`OtpType.email`).
- Mobile number is collected as an Indian E.164 number and saved to `profiles.phone`; no SMS/WhatsApp OTP is sent.
- After successful email verification, the app upserts the user's own profile and opens the existing GPS trip/fare screen.
- Configure Supabase Auth email template to display `{{ .Token }}` for a numeric OTP.
- Set the real Supabase URL and anon key in `mobile/lib/config.dart` before building. Do not commit service-role keys.
- `profiles` must contain `id`, `email`, and `phone`, with RLS policies allowing authenticated users to insert/update only their own row.

This is a source package, not a signed release APK. Build verification must be run in GitHub Actions after pushing.
