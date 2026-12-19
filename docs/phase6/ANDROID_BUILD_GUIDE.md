# FAIRGO Phase 6 – Android APK build preparation

## What this phase provides
- A GitHub Actions workflow that creates the missing Android platform scaffold when necessary.
- Flutter dependency installation and static analysis.
- A **debug APK** build and downloadable workflow artifact.

This is build automation, not a claim that the app has already compiled or passed device testing. The current workspace does not include a generated Android Gradle project and this environment does not have the Flutter SDK installed.

## Before building
1. Install Flutter stable and Android Studio (including Android SDK and command-line tools).
2. From `mobile/`, run `flutter doctor -v` and resolve Android toolchain issues.
3. Set the real Supabase project URL and anon/publishable key in `mobile/lib/config.dart`. Never use a service-role key in the app.
4. Configure Supabase email OTP and production SMTP.
5. Confirm the backend schema and Edge Functions have been deployed.

## Build locally (Windows PowerShell)
```powershell
cd mobile
flutter create --platforms=android --org com.fairgo .
flutter pub get
flutter analyze
flutter build apk --debug
```
The expected debug output is `mobile/build/app/outputs/flutter-apk/app-debug.apk`.

## Build through GitHub Actions
1. Create a private GitHub repository and upload/push this project.
2. Open **Actions** and select **FAIRGO Android Debug APK**.
3. Choose **Run workflow**.
4. When the run completes, open its summary and download the `fairgo-debug-apk` artifact.
5. Extract the ZIP artifact to obtain `app-debug.apk`.

The workflow is intentionally for a debug APK only. Do not distribute it as a Play Store release.

## Release build is not enabled yet
A production release requires a unique application ID, verified app branding, a protected upload keystore, signing configuration, versioning, privacy policy, Data safety declarations, account deletion flow, and real-device testing. Do not commit keystore files or passwords. Configure signing secrets only in the private repository's protected Actions secrets after the release process is reviewed.

## Known blockers before public release
- The Phase 3 trip tracker is not yet integrated into the app screen.
- Android foreground location service is not implemented. Declared permissions alone do not keep GPS tracking alive when the app is backgrounded or killed.
- Phone number is collected but not SMS-verified.
- No route matching or road-distance service is integrated.
- No offline GPS queue/retry implementation.
- Fare rules require current primary-source verification and admin approval.
- Consent, privacy/retention, account deletion, admin MFA, and security testing are still required.

## Honest status
This repository includes a build workflow and instructions. No APK was compiled in the authoring environment, and no end-to-end or physical-device test has been performed. A successful GitHub workflow will confirm compilation only; it will not certify fare correctness, background GPS, legal compliance, or Play Store readiness.
