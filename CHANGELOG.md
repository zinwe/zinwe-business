# Changelog

## 0.1.0+1 · 2026-12-05 (A0.3 scaffold) · shared packages core-v0.1.0

- Flutter app `io.zinwe.business` with flavours dev (`io.zinwe.business.dev`, "Zinwe Business Dev") and prod
  (`io.zinwe.business`, "Zinwe Business"); Kotlin DSL Gradle, targetSdk 36, minSdk 24.
- Shared packages `zinwe_api`, `zinwe_core`, `zinwe_ui` from zinwe-member as git dependencies pinned to
  `core-v0.1.0`; `pubspec_overrides.yaml` for local work against `../zinwe-member`.
- Adaptive launcher icon from the Business mark, placeholder sign-in and home screens on the shared router.
- Optional google-services plugin, release signing from `key.properties`, `tools/check.ps1`, `tools/copy-firebase.ps1`.
