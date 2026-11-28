# APK downloads

Publish an Android release here:

1. Build the APK (`flutter build apk --release`).
2. Copy it into this folder, e.g. `smart_student_ai-1.0.1+2.apk`.
3. Update `../version.json`:
   - `version` — the human-readable version (e.g. `1.0.1`)
   - `build` — the build number; must be **greater** than the build
     already installed on users' devices (current: `1`)
   - `apk_url` — `https://smart.chrif.net/downloads/<file>.apk`
   - `notes` — optional short release notes shown in the update dialog
4. Add the APK filename to `$apkFiles` in `tool/server_deploy.php`, then
   run the deploy cron so the file is copied to `public_html/downloads/`.

The app checks `https://smart.chrif.net/version.json` on startup (Android
only) and shows a blocking update dialog when `build` is newer than the
installed build. The website reveals the download button when `apk_url`
is set.
