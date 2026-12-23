# Changelog

## Unreleased · 2026-12-23 · shared packages core-v0.3.0

- L84(1): the six shared-package refs (dependencies + dependency_overrides) move to `core-v0.3.0` (zinwe-member
  f045784, which holds MB6 push, MB9a chat and MB10a tasks). `pubspec.lock` is resolved against the tag and
  committed; the local `pubspec_overrides.yaml` was moved aside to `pubspec_overrides.yaml.off` (gitignored, rename
  it back for local core work). `tools\check.ps1 -Pinned` is green: the MB6 push code no longer needs the override.

## Unreleased · 2026-12-22 · shared packages core-v0.2.0

- L75(2) / L78(5): the shared packages are pinned to `core-v0.2.0` (all six refs) and `pubspec.lock` is resolved
  against that tag. `pubspec_overrides.yaml` is no longer committed: it is gitignored and stays a local dev file
  (README "Shared packages").
- MB6 (BE-04, BIZ-04): push wired. `main.dart` overrides `pushMessagingProvider` with `FirebasePushMessaging()` (no
  Firebase config → push "unavailable", the app still runs); `PushHost` above the router registers this phone's
  token with `app: "zinwe_business"`, makes the five Business channels, draws data-only approvals with Approve /
  Decline (unlock required, answered in zinwe_core's background isolate) and opens a tapped push's screen
  (`lib/src/routes.dart` `pushLocation`: Team today for every target until A3). Sign-out sends `DELETE
  /api/push/device/` for this phone only and deletes the FCM token; never `/api/auth/logout/` (L54, V15).
  **Needs `core-v0.3.0`** (MB6 is after `core-v0.2.0`): until the lead tags it and bumps the six refs, this code
  builds only with the local `pubspec_overrides.yaml`.
- Review a1c (2026-12-23): `tools\check.ps1 -Pinned` (also run by `-Release`) clones the committed HEAD into a temp
  folder without the override and runs pub get + analyze on the pinned tag, and fails if pub get changes the
  committed lock. It is red until `core-v0.3.0` is tagged and the six refs + lock are bumped (#1, #11). Push tests:
  approvals carry `subject` (core §5.5); a data-only approval for another account, or on a signed-out phone, is
  drawn as "Sign in to see this" with no names or actions (#13). `test/app_test.dart` uses an in-memory key store
  (sign-out now writes a push clean-up marker, #14).

## 0.1.0+1 · 2026-12-05 (A0.3 scaffold) · shared packages core-v0.1.0

- Flutter app `io.zinwe.business` with flavours dev (`io.zinwe.business.dev`, "Zinwe Business Dev") and prod
  (`io.zinwe.business`, "Zinwe Business"); Kotlin DSL Gradle, targetSdk 36, minSdk 24.
- Shared packages `zinwe_api`, `zinwe_core`, `zinwe_ui` from zinwe-member as git dependencies pinned to
  `core-v0.1.0`; `pubspec_overrides.yaml` for local work against `../zinwe-member`.
- Adaptive launcher icon from the Business mark, placeholder sign-in and home screens on the shared router.
- Optional google-services plugin, release signing from `key.properties`, `tools/check.ps1`, `tools/copy-firebase.ps1`.
