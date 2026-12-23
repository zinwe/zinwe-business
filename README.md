# zinwe-business

**Zinwe Business** (`io.zinwe.business`): the Android app for owners and managers.

Shared code (API client, session, router, design) is **not** in this repo. It lives in
[zinwe-member](https://github.com/zinwe/zinwe-member) under `packages/` and comes in as git dependencies pinned to a
`core-vX.Y.Z` tag. This repo holds only the Business app's own screens and navigation.

```
zinwe-business/
├─ pubspec.yaml                zinwe_api / zinwe_core / zinwe_ui pinned to core-v0.3.0
├─ pubspec_overrides.yaml      LOCAL ONLY, gitignored: use ../zinwe-member/packages/* instead of the tag
├─ lib/main.dart, lib/src/     app.dart (gates: app lock, Terms), router.dart (5-tab shell), routes.dart
│                              owner/ (sign-in, account, sign-out, push settings, live subject), lock/,
│                              platform/ (fingerprint, links, web-view wipe), shell/, screens/, ui/parts.dart
├─ assets/brand/               zinwe-business-mark.jpg (launcher icon + sign-in mark)
├─ android/                    Kotlin DSL Gradle, flavours dev/prod
└─ tools/                      check.ps1, copy-firebase.ps1
```

## Requirements

Same toolchain as zinwe-member: Flutter **3.50.1**, Android SDK (platform 36, build-tools 36, NDK 28.2.13676358),
`ANDROID_HOME` set, JDK 17+. For local work, check out zinwe-member next to this repo:

```
D:\Programming\zinwe\zinwe-member
D:\Programming\zinwe\zinwe-business
```

## Run and build

```powershell
flutter pub get
flutter run --flavor dev              # "Zinwe Business Dev", io.zinwe.business.dev, dev backend
flutter run --flavor prod             # "Zinwe Business",     io.zinwe.business,     prod backend
flutter build apk --debug --flavor dev
```

| Flavour | Application ID | Label | API |
|---|---|---|---|
| `dev` | `io.zinwe.business.dev` | Zinwe Business Dev | `https://dev.backend.zinwe.io` |
| `prod` | `io.zinwe.business` | Zinwe Business | `https://prod.backend.zinwe.io` |

Local backend (dev only): `flutter run --flavor dev --dart-define=ZINWE_API_BASE_URL=http://10.0.2.2:8000`.

Checks: `.\tools\check.ps1` (format, analyze with fatal infos, test), `-Build` adds both debug APKs.

## Shared packages and `pubspec_overrides.yaml`

`pubspec.yaml` pins the shared packages to a tag of zinwe-member:

```yaml
zinwe_core:
  git:
    url: https://github.com/zinwe/zinwe-member.git
    path: packages/zinwe_core
    ref: core-v0.3.0
```

A clean checkout builds exactly that tag, and the committed `pubspec.lock` is resolved against it (L75(2), L78(5)).

For work on shared code before it is tagged, create `pubspec_overrides.yaml` here (it is **gitignored**, never
committed) to use the sibling checkout:

```yaml
dependency_overrides:
  zinwe_api:
    path: ../zinwe-member/packages/zinwe_api
  zinwe_core:
    path: ../zinwe-member/packages/zinwe_core
  zinwe_ui:
    path: ../zinwe-member/packages/zinwe_ui
```

While it exists, the `ref:` in `pubspec.yaml` is not what you build against, and `flutter pub get` rewrites
`pubspec.lock` with path entries: do not commit that lock (`git checkout pubspec.lock` after local work).

The same three packages are pinned again under `dependency_overrides` at the same tag. This is needed: `zinwe_core`
depends on `zinwe_api` by a path inside zinwe-member, which pub resolves as "git at <commit>" and would otherwise
clash with the direct "git at core-vX.Y.Z" (checked on 2026-12-05 against the local tag). The overrides force every
shared package, direct or transitive, onto the one tag.

To move to a new shared version: release `core-vX.Y.Z` in zinwe-member (see its README), then change **all six**
`ref:` lines (dependencies and dependency_overrides) to that tag and run `flutter pub get`.

### Release builds

CI and release builds must build exactly the pinned tag, so they make sure no local override is there:

```powershell
Remove-Item pubspec_overrides.yaml
flutter pub get            # now resolves zinwe_* from git at the pinned core-vX.Y.Z tag
flutter build appbundle --release --flavor prod
```

Never release with the override in place, and never copy shared code into this repo. `tools\check.ps1 -Pinned`
(also part of `-Release`) does this check for you on a clean clone of the committed HEAD: pub get on the pinned tag
must leave `pubspec.lock` unchanged and `flutter analyze --fatal-infos` must pass there.

## Firebase

`google-services.json` is never committed (gitignored). The google-services Gradle plugin is applied only when
`android/app/src/<flavour>/google-services.json` exists, so builds work without it. Copy the files from the vault
(`..\.claude\vault\firebase\`, next to this repo):

```powershell
.\tools\copy-firebase.ps1                     # defaults: google-services-io.zinwe.business.dev.json / .json
.\tools\copy-firebase.ps1 -DevFile <name>.json -ProdFile <name>.json
```

The script checks the package ID inside each file and that the destination is gitignored; it never prints contents.

Push (MB6) comes from zinwe_core: without the file the app runs with push "unavailable". With it, the owner's
break / log-out asks arrive data-only and are drawn by zinwe_core's Android plugin with Approve / Decline; Android
asks to unlock the phone before an action runs (`setAuthenticationRequired`), then a background isolate sends the
answer with the stored owner token (`only_if_pending`; 409 → "Already answered").

## Signing

The upload key lives in `.claude\vault\`. Create `android/key.properties` (gitignored) with `storeFile`,
`storePassword`, `keyAlias`, `keyPassword` to sign release builds. Without it a release build **fails**; for a
local-only release build ask for the debug key on purpose (`$env:ZINWE_ALLOW_DEBUG_SIGNING='true'` for `flutter build`, or
`-PallowDebugSigning=true`). The build log says which key signed it. `tools\check.ps1 -Release` builds a prod release
APK that way and checks its permissions with aapt2.

Backups: `allowBackup="false"`, `fullBackupContent="false"` and `dataExtractionRules` that exclude everything from
cloud backup and device-to-device transfer (Android 12+); the owner signs in again on a new phone.

## Status

A3 part 1 (MB3, MB23, MB30, L84(2)):

- **Sign in** (SignIn board): email + password over `/api/auth/login/`, or a one-time code over
  `/api/auth/login/otp/request/` + `/verify/`. "Forgot password?" opens the website's `/forgot-password`.
- **Terms re-accept**: when `me.terms.needs_acceptance`, a full-screen step over the app ("Accept and continue" =
  `POST /api/auth/terms/accept/`, or Sign out), as the web dashboard's `UpdatedTermsDialog`.
- **App lock**: Settings "Unlock with fingerprint" (local_auth, BiometricPrompt; `MainActivity` is a
  `FlutterFragmentActivity` for it). On a cold start, and after 30 s in the background, the app is covered until
  the phone's fingerprint or screen lock passes. The setting is forgotten on sign-out.
- **Shell**: Home · Team · Chat · Tasks · More; the bell opens Requests, the orange + opens Assign a task (New chat
  on the Chat tab). Tab content, Requests, Assign a task and New chat are placeholders for MB24–MB28.
- **Settings**: notification switches (`/api/push/settings/`, "Requests are urgent" = `quiet.ring` of V10), quiet
  hours, message text, the fingerprint lock, web links, Sign out (`DELETE /api/push/device/`, token forgotten, web
  view cleared; never `/api/auth/logout/`) and Sign out everywhere (`POST /api/auth/logout/`, then the same).
- **Push subject** (L84(2)): the live channel's `ready` frame names the owner (`o<id>`); it is kept for push, so a
  data-only push for anyone else is drawn hidden. Until a ready frame has come, the token-only check stays.

More's web rows, Day board and Notes (MB29), Team today (MB24), Requests (MB25), chat (MB26), tasks (MB27) and a
member's day (MB28) come next.
