package com.example.smart_student_ai

import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var toneGenerator: ToneGenerator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Short built-in beeps for live dictation feedback (no audio assets).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "smart_student_ai/feedback")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "play" -> {
                        val played = when (call.argument<String>("cue")) {
                            "wrong" -> playTone(ToneGenerator.TONE_PROP_BEEP2, 260)
                            "missed" -> playTone(ToneGenerator.TONE_SUP_ERROR, 320)
                            "added" -> playTone(ToneGenerator.TONE_PROP_BEEP, 140)
                            else -> {
                                result.error("bad_cue", "unknown cue", null)
                                return@setMethodCallHandler
                            }
                        }
                        if (!played) playFallbackTone()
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

    private fun playTone(type: Int, durationMs: Int): Boolean {
        return try {
            val generator = toneGenerator
                ?: ToneGenerator(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                    100
                ).also { toneGenerator = it }
            generator.startTone(type, durationMs)
        } catch (_: Exception) {
            false
        }
    }

    // Some devices mute the tone generator while the microphone is open, so
    // fall back to the notification stream, which has its own volume.
    private fun playFallbackTone() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
            RingtoneManager.getRingtone(applicationContext, uri)?.play()
        } catch (_: Exception) {
            // Feedback stays best-effort.
        }
    }

    override fun onDestroy() {
        toneGenerator?.release()
        toneGenerator = null
        super.onDestroy()
    }
}
