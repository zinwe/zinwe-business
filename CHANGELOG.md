# Changelog

## Unreleased · 2026-12-23 · review wave 16 fixes (A3 part 1)

- App lock fails closed: a lock setting that cannot be read (an error, or no answer within 3 s) locks a cold start,
  with Unlock and Sign out; a fresh sign-in stays open. After an unlock that followed a failed read the setting is
  read again. The 30 s relock is timed on a monotonic clock as well as the wall clock: either one past 30 s, or a
  wall clock that went backwards, locks the app (setting the phone's clock back no longer skips the lock).
- With the lock on, the screens are covered whenever the app is not in front (inactive, hidden, paused), so the
  app switcher's picture shows no team, chat or requests. No `FLAG_SECURE` (screenshots stay allowed).
- The gates keep one widget shape: deep links (`router.go`), tapped pushes and Back act on the router under a gate
  and stay offstage until the lock or the Terms step is passed (tests pin this).
- Terms step remembered: `zinwe.zinwe_business.terms_due` (`first` / `update`) keeps the last answer's
  `needs_acceptance` until the accept succeeds, so a cold start offline or with `me` failing still shows the step;
  the app stays covered until it is read (3 s at most). Forgotten on sign-out.
- Sign out everywhere: the pause on the live channel is lifted only while the app is in front (`LiveLifecycle`
  resumes it otherwise); the session end counts as the owner's own (`ownSignOutProvider`), so a 401 on another call
  or a revoked live ticket during `/api/auth/logout/` shows no "signed out by the server" line; a failure after the
  server already ended the session is not reported as a failure. Settings, the lock screen and the Terms step reset
  their busy flag in `finally`.
- Web-view wipe: `zinwe.zinwe_business.web_wipe` is written before every wipe and removed after it worked, so an app
  killed mid-wipe clears at the next start.
- Android: `LaunchTheme` / `NormalTheme` (day and night) inherit `Theme.AppCompat.*.NoActionBar`, with
  `androidx.appcompat:appcompat:1.6.1`, as local_auth needs for BiometricPrompt on Android 8.1 and below;
  `tools\check.ps1` fails on any other parent.
- Tests: 79 (21 new in `test/gates_test.dart`).

## Unreleased · 2026-12-23 · A3 part 1: sign-in, shell, settings

- MB3: owner sign-in from the SignIn board: password (`/api/auth/login/`; 400 `non_field_errors` = the board's
  "That email or password isn’t right" line with a red password field; 403 shows the server's line) and emailed
  code (`/api/auth/login/otp/request/` + `/verify/`, "Send again in m:ss" from `resend_in`, "Use my password").
  "Forgot password?" and "Team member?" open outside the app. Terms re-accept step when `me.terms.needs_acceptance`
  (`POST /api/auth/terms/accept/`). App lock (local_auth 3.0.4; `MainActivity` → `FlutterFragmentActivity`):
  locked on a cold start and after 30 s away, Unlock / Sign out on the lock screen.
- V15: Sign out = `DELETE /api/push/device/` + token forgotten + web view storage and cookies cleared
  (webview_flutter 4.14.1); a clear that fails is marked (`zinwe.zinwe_business.web_wipe`) and done at the next
  start. Sign out everywhere = `POST /api/auth/logout/` first (offline: nothing changes, one line), then the same.
  The web view is cleared whatever ends the session (a 401, a revoked live ticket).
- MB23: the five-tab shell (StatefulShellRoute) with the boards' top bar (mark, title, bell → `/approvals`, orange
  + → `/new-task`, on Chat → `/new-chat`) and bottom bar. Home shows the date and "Good morning, <name>"; other tab
  content and the three pages are placeholders. A tapped approval push opens `/approvals`.
- MB30: Settings from the board: profile card, notification switches with optimistic changes sent in order (a
  refused or offline change moves back with one line), "Requests are urgent" as `quiet.ring` (V10; a server that
  drops `ring` is detected and the switch goes back), quiet hours, message text, fingerprint lock (turned on only
  after a passing check), web links (url_launcher 6.3.3), both sign-outs with confirm sheets, version line.
- L84(2): the live channel now runs in Business (`LiveLifecycle`); the subject of its `ready` frame (`o<id>`) is
  kept as the push subject, so data-only pushes for anyone else are drawn hidden; token-only until then.
- Tests: 58 (sign-in, code step, Terms, app lock incl. relock, shell, settings, both sign-outs, push subject).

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
