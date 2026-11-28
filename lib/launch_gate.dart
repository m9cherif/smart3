import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:smart_student_ai/app_controller.dart';
import 'package:smart_student_ai/app_strings.dart';
import 'package:smart_student_ai/auth_wrapper.dart';

/// Startup manifest published with the Android APK (site_smart/version.json).
const String kVersionManifestUrl = 'https://smart.chrif.net/version.json';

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
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: themeSpec.pageGradient,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -120,
              right: -80,
              child: _LaunchGlow(
                color: themeSpec.primary.withValues(alpha: 0.18),
                size: 340,
              ),
            ),
            Positioned(
              bottom: -140,
              left: -100,
              child: _LaunchGlow(
                color: themeSpec.secondary.withValues(alpha: 0.14),
                size: 380,
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(34),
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
                      color: themeSpec.primary,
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

class _LaunchGlow extends StatelessWidget {
  const _LaunchGlow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ),
      ),
    );
  }
}

class _UpdateInfo {
  const _UpdateInfo({
    required this.latestVersion,
    required this.currentVersion,
    required this.notes,
    required this.apkUrl,
  });

  final String latestVersion;
  final String currentVersion;
  final String notes;
  final String apkUrl;
}

/// Startup gate: on Android, checks the website for a newer APK before
/// continuing; any network problem fails open. When an update is required a
/// blocking dialog (Update only) is shown over the loading screen.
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
    // The manifest describes the Android APK, so only Android checks it.
    if (Platform.isAndroid) {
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
            final apkUrl = data['apk_url'];
            if (remoteBuild > currentBuild &&
                apkUrl is String &&
                apkUrl.isNotEmpty) {
              update = _UpdateInfo(
                latestVersion: '${data['version'] ?? ''}',
                currentVersion: info.version,
                notes: '${data['notes'] ?? ''}',
                apkUrl: apkUrl,
              );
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
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _showUpdateDialog(update!));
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
        child: AlertDialog(
          title: Text(strings.updateDialogTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.updateDialogBody(
                  update.latestVersion,
                  update.currentVersion,
                ),
              ),
              if (update.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  update.notes,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(dialogContext)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.7),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () => _openDownload(update.apkUrl),
              child: Text(strings.updateNowButton),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDownload(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Keep the blocking dialog up so the user can retry.
    }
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
