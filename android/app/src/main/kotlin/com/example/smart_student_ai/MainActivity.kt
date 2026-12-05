package com.example.smart_student_ai

import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var soundPool: SoundPool? = null
    private val cueSounds = HashMap<String, Int>()
    private val loadedCues = HashSet<Int>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Bundled beeps for live dictation feedback.
        initCueSounds()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "smart_student_ai/feedback")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "play" -> {
                        val cue = call.argument<String>("cue")
                        if (cue == null || !cueSounds.containsKey(cue)) {
                            result.error("bad_cue", "unknown cue", null)
                            return@setMethodCallHandler
                        }
                        if (!playCue(cue)) playFallbackTone()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "smart_student_ai/updater")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Where the currently installed APK lives: the delta is
                    // applied against these bytes to rebuild the new APK.
                    "getInstalledApkPath" -> result.success(applicationInfo.sourceDir)

                    // INSTALL_PACKAGES gate (Android 8+).
                    "canInstallPackages" -> result.success(
                        Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()
                    )

                    "openInstallPermissionSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("settings_failed", e.message, null)
                        }
                    }

                    // Hands the rebuilt APK to the system installer (one tap).
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path == null || !File(path).exists()) {
                            result.error("bad_args", "apk path missing", null)
                        } else {
                            try {
                                val uri = FileProvider.getUriForFile(
                                    this,
                                    "$packageName.fileprovider",
                                    File(path)
                                )
                                val intent = Intent(Intent.ACTION_VIEW).apply {
                                    setDataAndType(uri, "application/vnd.android.package-archive")
                                    addFlags(
                                        Intent.FLAG_ACTIVITY_NEW_TASK or
                                            Intent.FLAG_GRANT_READ_URI_PERMISSION
                                    )
                                }
                                startActivity(intent)
                                result.success(null)
                            } catch (e: Exception) {
                                result.error("install_failed", e.message, null)
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun initCueSounds() {
        try {
            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val pool = SoundPool.Builder()
                .setMaxStreams(3)
                .setAudioAttributes(attributes)
                .build()
            pool.setOnLoadCompleteListener { _, sampleId, status ->
                if (status == 0) loadedCues.add(sampleId)
            }
            cueSounds["start"] = pool.load(this, R.raw.cue_start, 1)
            cueSounds["wrong"] = pool.load(this, R.raw.cue_wrong, 1)
            cueSounds["missed"] = pool.load(this, R.raw.cue_missed, 1)
            cueSounds["added"] = pool.load(this, R.raw.cue_added, 1)
            soundPool = pool
        } catch (_: Exception) {
            soundPool = null
        }
    }

    private fun playCue(cue: String): Boolean {
        val pool = soundPool ?: return false
        val id = cueSounds[cue] ?: return false
        if (!loadedCues.contains(id)) return false
        return pool.play(id, 1f, 1f, 1, 0, 1f) != 0
    }

    // Last resort when the sound pool is unavailable or still loading.
    private fun playFallbackTone() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            RingtoneManager.getRingtone(applicationContext, uri)?.play()
        } catch (_: Exception) {
            // Feedback stays best-effort.
        }
    }

    override fun onDestroy() {
        soundPool?.release()
        soundPool = null
        cueSounds.clear()
        loadedCues.clear()
        super.onDestroy()
    }
}
