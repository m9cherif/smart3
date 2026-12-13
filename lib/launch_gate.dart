import 'dart:convert';
import 'dart:io'
    show Directory, File, FileMode, Platform, Process, ProcessStartMode, exit;

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'package:smart_student_ai/app_controller.dart';
import 'package:smart_student_ai/app_strings.dart';
import 'package:smart_student_ai/auth_wrapper.dart';
import 'package:smart_student_ai/update/delta.dart';

/// Startup manifest published with the release assets (site_smart/version.json).
const String kVersionManifestUrl = 'https://smart.chrif.net/version.json';

/// Native helpers (MainActivity) for the in-app updater: locating the
/// installed APK, checking the install permission and handing the rebuilt
/// APK to the system package installer.
const MethodChannel _updaterChannel = MethodChannel('smart_student_ai/updater');

/// Branded loading screen shown while the app initializes or while the
/// startup update check is running.
class LaunchLoadingScreen extends StatelessWidget {
  const LaunchLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeSpec = AppScope.of(context).themeSpec;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
        ),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: themeSpec.primary.withValues(alpha: 0.16),
                          blurRadius: 40,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'logo.png',
                      width: 104,
                      height: 104,
                      errorBuilder: (context, error, stackTrace) => Icon(
                        Icons.school_rounded,
                        size: 80,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text(
                    'Smart Student AI',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.5,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    AppStrings.of(context).appTagline,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 30),
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        colorScheme.primary.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateInfo {
  const _UpdateInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.currentBuild,
    required this.notes,
    this.apkUrl,
    this.apkSha256,
    this.patchUrl,
    this.patchFromBuild,
    this.patchUrls = const {},
    this.winUrl,
    this.winSha256,
  });

  final String latestVersion;
  final String currentVersion;
  final int currentBuild;
  final String notes;
  final String? apkUrl;
  final String? apkSha256;
  final String? patchUrl;
  final int? patchFromBuild;

  /// Deltas keyed by the installed build they apply to, so phones that skip
  /// one or more releases can still update with a small patch.
  final Map<int, String> patchUrls;
  final String? winUrl;
  final String? winSha256;

  /// The delta is only valid when it was built from the build we are running.
  String? get usablePatchUrl {
    final mapped = patchUrls[currentBuild];
    if (mapped != null && mapped.isNotEmpty) return mapped;
    if (patchUrl != null &&
        patchUrl!.isNotEmpty &&
        patchFromBuild == currentBuild) {
      return patchUrl;
    }
    return null;
  }

  bool get hasUsablePatch => usablePatchUrl != null;
}

/// Startup gate: on Android and Windows, checks the website for a newer
/// build before continuing; any network problem fails open. When an update is
/// required a blocking dialog (Update only) is shown over the loading screen.
class LaunchGate extends StatefulWidget {
  const LaunchGate({super.key});

  @override
  State<LaunchGate> createState() => _LaunchGateState();
}

class _LaunchGateState extends State<LaunchGate> {
  bool _checking = true;
  _UpdateInfo? _update;

  @override
  void initState() {
    super.initState();
    _checkForUpdate();
  }

  Future<void> _checkForUpdate() async {
    _UpdateInfo? update;
    // The manifest describes the Android APK and the Windows installer.
    if (Platform.isAndroid || Platform.isWindows) {
      try {
        final info = await PackageInfo.fromPlatform();
        final currentBuild = int.tryParse(info.buildNumber) ?? 0;
        final response = await http
            .get(Uri.parse(kVersionManifestUrl))
            .timeout(const Duration(seconds: 5));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data is Map<String, dynamic>) {
            final remoteBuild = int.tryParse('${data['build']}') ?? 0;
            final candidate = _UpdateInfo(
              latestVersion: '${data['version'] ?? ''}',
              currentVersion: info.version,
              currentBuild: currentBuild,
              notes: '${data['notes'] ?? ''}',
              apkUrl: _optionalString(data['apk_url']),
              apkSha256: _optionalString(data['apk_sha256']),
              patchUrl: _optionalString(data['patch_url']),
              patchFromBuild: int.tryParse('${data['patch_from_build']}'),
              patchUrls: _parsePatchUrls(data['patches']),
              winUrl: _optionalString(data['win_url']),
              winSha256: _optionalString(data['win_sha256']),
            );
            final available = Platform.isWindows
                ? candidate.winUrl != null
                // Any installed version may update: use the delta when one was
                // built from this exact build, otherwise fall back to the full
                // APK.
                : (candidate.hasUsablePatch || candidate.apkUrl != null);
            if (remoteBuild > currentBuild && available) {
              update = candidate;
            }
          }
        }
      } catch (_) {
        // Fail open: a network problem must never block the app.
      }
    }
    if (!mounted) return;
    setState(() {
      _update = update;
      _checking = false;
    });
    if (update != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showUpdateDialog(update!),
      );
    }
  }

  void _showUpdateDialog(_UpdateInfo update) {
    if (!mounted) return;
    final strings = AppStrings.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: _UpdateDialog(update: update, strings: strings),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checking || _update != null) {
      // Neutral branded screen behind the (blocking) update dialog.
      return const LaunchLoadingScreen();
    }
    return const AuthWrapper();
  }
}

String? _optionalString(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

/// Parses the manifest's `patches` object: {"28": "https://...delta"}.
Map<int, String> _parsePatchUrls(Object? value) {
  if (value is! Map) return const {};
  final patches = <int, String>{};
  value.forEach((key, url) {
    final build = int.tryParse('$key');
    if (build != null && url is String && url.isNotEmpty) {
      patches[build] = url;
    }
  });
  return patches;
}

enum _UpdatePhase { idle, working, permission, install, failed }

/// Blocking update dialog: downloads (and patches) the update fully inside
/// the app, then hands the APK to the system installer. The network never
/// leaves to a browser. The delta is used when one matches this build, and
/// the full APK is downloaded otherwise.
class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.update, required this.strings});

  final _UpdateInfo update;
  final AppStrings strings;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog>
    with WidgetsBindingObserver {
  _UpdatePhase _phase = _UpdatePhase.idle;
  double? _progress; // 0..1, null while the size is unknown / patching
  String _statusLabel = '';
  bool _busy = false;
  String? _apkPath;
  String? _errorDetail;
  final MethodChannel _channel = _updaterChannel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the "install unknown apps" settings screen: continue.
    if (state == AppLifecycleState.resumed &&
        _phase == _UpdatePhase.permission) {
      _checkPermissionAndInstall();
    }
  }

  Future<void> _start() async {
    if (_busy) return;
    _busy = true;
    final strings = widget.strings;
    setState(() {
      _phase = _UpdatePhase.working;
      _progress = null;
      _errorDetail = null;
      _statusLabel = strings.updateDownloadingLabel;
    });
    try {
      final info = widget.update;
      final tmpDir = await getTemporaryDirectory();
      final updatesDir = Directory('${tmpDir.path}/smart_student_ai_updates');
      await updatesDir.create(recursive: true);
      final target = File('${updatesDir.path}/update.apk');

      if (Platform.isWindows) {
        final winUrl = widget.update.winUrl;
        if (winUrl == null) {
          throw StateError('no update available for this build');
        }
        final setup = File('${updatesDir.path}/update-setup.exe');
        await _downloadAsset(winUrl, setup);
        final expected = widget.update.winSha256;
        if (expected != null) {
          final digest = await sha256.bind(setup.openRead()).first;
          if (digest.toString() != expected) {
            throw StateError('update verification failed');
          }
        }
        if (!mounted) return;
        setState(() {
          _statusLabel = widget.strings.updateReadyText;
          _progress = null;
        });
        // Hand off to Setup and leave. Setup force-closes any still-running
        // copy (see PrepareToInstall in the installer) before replacing files,
        // so the app never keeps its plugin DLLs locked.
        await _launchWindowsSetup(setup);
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        exit(0);
      }

      // Prefer the delta (typically ~1% of the APK); when no patch exists for
      // this installed build, fall back to the full APK so any older version
      // can still reach the latest one.
      final patchUrl = info.usablePatchUrl;
      if (patchUrl != null) {
        final patchFile = File('${updatesDir.path}/update.delta');
        await _downloadAsset(patchUrl, patchFile);
        if (!mounted) return;
        setState(() {
          _statusLabel = strings.updatePreparingLabel;
          _progress = null;
        });
        // Rebuild the new APK from the installed one + delta. Streamed so
        // the ~25 MB APK is never held in memory (which would get the app
        // silently killed on low-memory phones).
        final installedPath = await _channel.invokeMethod<String>(
          'getInstalledApkPath',
        );
        if (installedPath == null) {
          throw StateError('installed APK path unavailable');
        }
        final patchBytes = await patchFile.readAsBytes();
        try {
          await patchFile.delete();
        } catch (_) {
          // Leftover temp file is harmless.
        }
        await applyDeltaToFile(
          oldPath: installedPath,
          patch: patchBytes,
          newPath: target.path,
        );
      } else {
        final apkUrl = info.apkUrl;
        if (apkUrl == null) {
          throw StateError('no update available for this build');
        }
        await _downloadAsset(apkUrl, target);
      }
      // Verify against the manifest hash before installing anything.
      if (info.apkSha256 != null) {
        final digest = await sha256.bind(target.openRead()).first;
        if (digest.toString() != info.apkSha256) {
          throw StateError('update verification failed');
        }
      }

      if (!mounted) return;
      final canInstall =
          await _channel.invokeMethod<bool>('canInstallPackages') ?? true;
      if (!mounted) return;
      if (canInstall) {
        await _install(target.path);
      } else {
        setState(() => _phase = _UpdatePhase.permission);
      }
    } catch (e, stack) {
      _logUpdateError(e, stack);
      if (!mounted) return;
      setState(() {
        _phase = _UpdatePhase.failed;
        _errorDetail = e.toString();
      });
    } finally {
      _busy = false;
    }
  }

  /// Launches the downloaded Setup through the shell. Explorer is the
  /// fallback because some security products refuse a direct CreateProcess of
  /// a freshly downloaded EXE but allow the normal shell hand-off.
  Future<void> _launchWindowsSetup(File setup) async {
    try {
      await Process.start(setup.path, const <String>[
        '/CLOSEAPPLICATIONS',
        '/FORCECLOSEAPPLICATIONS',
        '/NORESTARTAPPLICATIONS',
      ], mode: ProcessStartMode.detached);
      return;
    } catch (_) {
      await Process.start('explorer.exe', <String>[
        setup.path,
      ], mode: ProcessStartMode.detached);
    }
  }

  void _logUpdateError(Object error, StackTrace stack) {
    try {
      final log = File(
        '${Directory.systemTemp.path}/smart_student_ai_update_error.log',
      );
      log.writeAsStringSync(
        '${DateTime.now().toIso8601String()} ${widget.update.latestVersion}\n'
        '$error\n$stack\n\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // Diagnostics are optional; never hide the original failure.
    }
  }

  static const String _mirrorPrefix =
      'https://smart.chrif.net/download.php?url=';

  bool _isReleaseAsset(String url) =>
      url.startsWith('https://github.com/m9cherif/smart3/releases/download/');

  /// GitHub is unreachable on some school networks. Try the smart.chrif.net
  /// relay first, then the original URL, so the update still completes.
  Future<void> _downloadAsset(String url, File into) async {
    if (_isReleaseAsset(url)) {
      try {
        await _download('$_mirrorPrefix${Uri.encodeComponent(url)}', into);
        return;
      } catch (_) {
        // Fall back to GitHub directly.
      }
    }
    await _download(url, into);
  }

  Future<void> _download(String url, File into) async {
    Object? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await _downloadOnce(url, into);
        return;
      } catch (e) {
        lastError = e;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
        }
      }
    }
    throw lastError ?? StateError('download failed');
  }

  Future<void> _downloadOnce(String url, File into) async {
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        throw StateError('download failed (HTTP ${response.statusCode})');
      }
      final total = response.contentLength ?? 0;
      var received = 0;
      final sink = into.openWrite();
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          sink.add(chunk);
          received += chunk.length;
          if (mounted && total > 0) {
            setState(() => _progress = received / total);
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
    } finally {
      client.close();
    }
  }

  Future<void> _install(String path) async {
    _apkPath = path;
    await _channel.invokeMethod<void>('installApk', {'path': path});
    if (!mounted) return;
    setState(() => _phase = _UpdatePhase.install);
  }

  Future<void> _checkPermissionAndInstall() async {
    if (_busy || _apkPath == null) return;
    _busy = true;
    try {
      final can =
          await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
      if (!can || !mounted) return;
      await _install(_apkPath!);
    } catch (_) {
      if (mounted) setState(() => _phase = _UpdatePhase.failed);
    } finally {
      _busy = false;
    }
  }

  Future<void> _openInstallSettings() async {
    try {
      await _channel.invokeMethod<void>('openInstallPermissionSettings');
    } catch (_) {
      if (mounted) setState(() => _phase = _UpdatePhase.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final colorScheme = Theme.of(context).colorScheme;

    final String bodyText;
    final List<Widget> actions;
    switch (_phase) {
      case _UpdatePhase.idle:
        bodyText = strings.updateDialogBody(
          widget.update.latestVersion,
          widget.update.currentVersion,
        );
        actions = [
          ElevatedButton(
            onPressed: _start,
            child: Text(strings.updateNowButton),
          ),
        ];
      case _UpdatePhase.working:
        final pct = _progress == null
            ? ''
            : ' ${(_progress! * 100).toStringAsFixed(0)}%';
        bodyText = '$_statusLabel$pct';
        actions = const [];
      case _UpdatePhase.permission:
        bodyText = strings.updatePermissionText;
        actions = [
          ElevatedButton(
            onPressed: _openInstallSettings,
            child: Text(strings.updatePermissionButton),
          ),
        ];
      case _UpdatePhase.install:
        bodyText = strings.updateReadyText;
        actions = [
          ElevatedButton(
            onPressed: () => _install(_apkPath!),
            child: Text(strings.updateInstallButton),
          ),
        ];
      case _UpdatePhase.failed:
        bodyText = strings.updateFailedText;
        actions = [
          ElevatedButton(
            onPressed: _start,
            child: Text(strings.updateRetryButton),
          ),
        ];
    }

    return AlertDialog(
      title: Text(strings.updateDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(bodyText),
          if (widget.update.notes.isNotEmpty &&
              _phase == _UpdatePhase.idle) ...[
            const SizedBox(height: 12),
            Text(
              widget.update.notes,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
          if (_phase == _UpdatePhase.working) ...[
            const SizedBox(height: 14),
            LinearProgressIndicator(value: _progress),
          ],
          if (_phase == _UpdatePhase.failed && _errorDetail != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorDetail!,
              style: TextStyle(fontSize: 11, color: colorScheme.error),
            ),
          ],
        ],
      ),
      actions: actions,
    );
  }
}
