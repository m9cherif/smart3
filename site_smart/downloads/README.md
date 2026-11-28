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

Point `site_smart/version.json` at the release asset to enable the in-app
update dialog and the website download button:

```json
{
  "version": "1.0.1",
  "build": 2,
  "apk_url": "https://github.com/m9cherif/smart3/releases/download/v1.0.1%2B2/smart_student_ai-1.0.1%2B2.apk",
  "notes": "Short release notes shown in the update dialog."
}
```

`build` must be **greater** than the build installed on users' devices
(current: `1`). Then run the deploy cron so `version.json` reaches
`public_html` (see `tool/server_deploy.php`).

## Manual (site-hosted APK)

Alternatively, commit an APK into this folder, add its filename to
`$apkFiles` in `tool/server_deploy.php`, and set `apk_url` to
`https://smart.chrif.net/downloads/<file>.apk`.

The app checks `https://smart.chrif.net/version.json` on startup (Android
only) and shows a blocking update dialog when `build` is newer than the
installed build. The website reveals the download button when `apk_url`
is set.
