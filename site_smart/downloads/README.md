# APK downloads

## Automatic (preferred)

Every green push to `master` runs CI (`.github/workflows/build.yml`), which
publishes a **GitHub Release** for the version in `pubspec.yaml`:

- tag/name: `v<version>` (e.g. `v1.0.0+1`)
- notes: auto-generated from the changes since the previous release
- assets:
  - `smart_student_ai-<version>.apk` (Android arm64)
  - `smart_student_ai-<version>-linux-x64.zip`
  - `smart_student_ai-<version>-windows-x64.zip`

To ship a new version: bump `version:` in `pubspec.yaml` (e.g. `1.0.1+2`),
push, and the release appears automatically once CI is green.

`site_smart/version.json` enables the in-app update dialog and the website
download button. **CI keeps it in sync automatically**: the release job
rewrites it after every green master push with the version, build, APK hash
and delta URL of the fresh release (deploy with the cron, see
`tool/server_deploy.php`). Shape:

```json
{
  "apk_sha256": "<sha256 of the release APK>",
  "apk_url": "https://github.com/m9cherif/smart3/releases/download/v1.0.1%2B2/smart_student_ai-1.0.1%2B2.apk",
  "build": 2,
  "notes": "First line of the release notes shown in the update dialog.",
  "patch_from_build": 1,
  "patch_url": "https://github.com/m9cherif/smart3/releases/download/v1.0.1%2B2/smart_student_ai-1.0.1%2B2-update.delta",
  "version": "1.0.1"
}
```

`build` must be **greater** than the build installed on users' devices.
On startup the app updates **only when a delta exists for the exact
installed build** (`patch_from_build` == installed build): it downloads
`patch_url` (a delta, typically ~1% of the APK), rebuilds and verifies the
new APK entirely inside the app, then launches Android's installer — one
tap on "Update", no browser, and the full APK is never downloaded. The
delta asset is produced by `tool/make_delta.dart` in CI, always from the
previous release, so each new build carries an update patch for the build
before it.

## Manual (site-hosted APK)

Alternatively, commit an APK into this folder, add its filename to
`$apkFiles` in `tool/server_deploy.php`, and set `apk_url` to
`https://smart.chrif.net/downloads/<file>.apk`.

The app checks `https://smart.chrif.net/version.json` on startup (Android
only) and shows a blocking update dialog when `build` is newer than the
installed build. The website reveals the download button when `apk_url`
is set.
