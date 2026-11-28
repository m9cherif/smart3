import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'app_controller.dart';
import 'app_strings.dart';
class TrayService extends WindowListener with TrayListener {
  TrayService._();
  static final TrayService instance = TrayService._();

  Future<void> initialize() async {
    if (kIsWeb) {
      return;
    }

    try {
      if (!(Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
        return;
      }

      await windowManager.ensureInitialized();
      windowManager.addListener(this);
      await windowManager.setPreventClose(true);

      trayManager.addListener(this);
      await _initTray();
    } catch (e) {
      debugPrint('TrayService/WindowManager could not initialize: $e');
      // This often happens if the app needs a full rebuild after adding plugins.
    }
  }

  Future<void> _initTray() async {
    try {
      await trayManager.setIcon(_trayIconPath());
    } catch (_) {
      // If icon load fails, try alternate path or continue without icon
    }

    try {
      final strings = AppStrings(AppController.currentLanguage);
      List<MenuItem> items = [
        MenuItem(
          key: 'show_window',
          label: strings.trayShowApp,
        ),
        MenuItem(
          key: 'hide_window',
          label: strings.trayHideApp,
        ),
        MenuItem.separator(),
        MenuItem(
          key: 'exit_app',
          label: strings.trayExit,
        ),
      ];
      await trayManager.setContextMenu(Menu(items: items));
    } catch (_) {}
  }

  /// Resolves the tray icon for both development and packaged (portable) runs.
  ///
  /// Release builds ship `logo.ico` / `logo.png` next to the executable, while
  /// `flutter run` keeps them in the project root (the current directory).
  String _trayIconPath() {
    final name = Platform.isWindows ? 'logo.ico' : 'logo.png';
    try {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final beside = '$exeDir${Platform.pathSeparator}$name';
      if (File(beside).existsSync()) {
        return beside;
      }
    } catch (_) {
      // Fall through to the development path.
    }
    return name;
  }

  @override
  void onTrayIconMouseDown() {
    windowManager.show();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    if (menuItem.key == 'show_window') {
      windowManager.show();
    } else if (menuItem.key == 'hide_window') {
      windowManager.hide();
    } else if (menuItem.key == 'exit_app') {
      windowManager.destroy(); // Entirely close
    }
  }

  @override
  void onWindowClose() async {
    bool isPreventClose = await windowManager.isPreventClose();
    if (isPreventClose) {
      await windowManager.hide();
    }
  }
}
