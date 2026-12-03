import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'package:smart_student_ai/google_ocr_service.dart' as ocr_service;
import 'speech_service.dart';

enum AppLanguage { english, french, arabic }

enum AppBrightnessMode { light, dark }

enum AppThemeOption { ocean, sunrise, forest, custom }

enum AppGrade { primary7, primary8, primary9 }

class AppThemeSpec {
  const AppThemeSpec({
    required this.option,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.surface,
    required this.darkSurface,
    required this.heroForeground,
    required this.darkHeroForeground,
    required this.pageGradient,
    required this.darkPageGradient,
    required this.heroGradient,
    required this.darkHeroGradient,
  });

  final AppThemeOption option;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color surface;
  final Color darkSurface;
  final Color heroForeground;
  final Color darkHeroForeground;
  final List<Color> pageGradient;
  final List<Color> darkPageGradient;
  final List<Color> heroGradient;
  final List<Color> darkHeroGradient;

  Color surfaceFor(AppBrightnessMode mode) {
    return mode == AppBrightnessMode.dark ? darkSurface : surface;
  }

  Color heroForegroundFor(AppBrightnessMode mode) {
    return mode == AppBrightnessMode.dark
        ? darkHeroForeground
        : heroForeground;
  }

  List<Color> pageGradientFor(AppBrightnessMode mode) {
    return mode == AppBrightnessMode.dark ? darkPageGradient : pageGradient;
  }

  List<Color> heroGradientFor(AppBrightnessMode mode) {
    return mode == AppBrightnessMode.dark ? darkHeroGradient : heroGradient;
  }

  static const List<AppThemeSpec> values = <AppThemeSpec>[
    AppThemeSpec(
      option: AppThemeOption.ocean,
      primary: Color(0xFF2456C9),
      secondary: Color(0xFFA85B00),
      tertiary: Color(0xFF177A4C),
      surface: Color(0xFFFFFFFF),
      darkSurface: Color(0xFF17213A),
      heroForeground: Color(0xFFFFFFFF),
      darkHeroForeground: Color(0xFFFFFFFF),
      pageGradient: <Color>[Color(0xFFEAF1FB), Color(0xFFEAF1FB)],
      darkPageGradient: <Color>[Color(0xFF0D1426), Color(0xFF0D1426)],
      heroGradient: <Color>[Color(0xFF14213D), Color(0xFF14213D)],
      darkHeroGradient: <Color>[Color(0xFF22325A), Color(0xFF22325A)],
    ),
    AppThemeSpec(
      option: AppThemeOption.sunrise,
      primary: Color(0xFFB23A2E),
      secondary: Color(0xFF8A5A00),
      tertiary: Color(0xFF7A2E6B),
      surface: Color(0xFFFFFFFF),
      darkSurface: Color(0xFF2A1B1A),
      heroForeground: Color(0xFFFFFFFF),
      darkHeroForeground: Color(0xFFFFFFFF),
      pageGradient: <Color>[Color(0xFFFFF3EC), Color(0xFFFFF3EC)],
      darkPageGradient: <Color>[Color(0xFF170F0E), Color(0xFF170F0E)],
      heroGradient: <Color>[Color(0xFF4A1F1A), Color(0xFF4A1F1A)],
      darkHeroGradient: <Color>[Color(0xFF4F2A24), Color(0xFF4F2A24)],
    ),
    AppThemeSpec(
      option: AppThemeOption.forest,
      primary: Color(0xFF177A4C),
      secondary: Color(0xFF9A5200),
      tertiary: Color(0xFF2456C9),
      surface: Color(0xFFFFFFFF),
      darkSurface: Color(0xFF15261E),
      heroForeground: Color(0xFFFFFFFF),
      darkHeroForeground: Color(0xFFFFFFFF),
      pageGradient: <Color>[Color(0xFFEBF5EF), Color(0xFFEBF5EF)],
      darkPageGradient: <Color>[Color(0xFF0B1610), Color(0xFF0B1610)],
      heroGradient: <Color>[Color(0xFF10362A), Color(0xFF10362A)],
      darkHeroGradient: <Color>[Color(0xFF1D4536), Color(0xFF1D4536)],
    ),
  ];

  static AppThemeSpec fromOption(AppThemeOption option, [Color? customColor]) {
    if (option == AppThemeOption.custom && customColor != null) {
      return fromSeedColor(customColor);
    }
    return values.firstWhere(
      (spec) => spec.option == option,
      orElse: () => values.first,
    );
  }

  /// Generates a complete theme spec from a single seed color.
  static AppThemeSpec fromSeedColor(Color seed) {
    final hsl = HSLColor.fromColor(seed);
    final h = hsl.hue;
    final s = hsl.saturation;
    final l = hsl.lightness;

    // Primary: the seed itself, clamped to a pleasant saturation/lightness
    final primary = HSLColor.fromAHSL(1, h, s.clamp(0.35, 0.85), l.clamp(0.25, 0.45)).toColor();

    // Secondary: complementary hue shift (+40°), warmer
    final secondary = HSLColor.fromAHSL(1, (h + 40) % 360, (s * 0.9).clamp(0.4, 0.85), 0.55).toColor();

    // Tertiary: analogous hue shift (-50°)
    final tertiary = HSLColor.fromAHSL(1, (h + 310) % 360, (s * 0.8).clamp(0.3, 0.7), 0.35).toColor();

    // Surfaces
    final surface = HSLColor.fromAHSL(1, h, (s * 0.15).clamp(0.05, 0.2), 0.97).toColor();
    final darkSurface = HSLColor.fromAHSL(1, h, (s * 0.2).clamp(0.05, 0.25), 0.08).toColor();

    // Hero foreground (light tinted white)
    final heroFg = HSLColor.fromAHSL(1, h, (s * 0.3).clamp(0.1, 0.4), 0.93).toColor();
    final darkHeroFg = HSLColor.fromAHSL(1, h, (s * 0.3).clamp(0.1, 0.4), 0.94).toColor();

    // Page gradients
    final pg1 = HSLColor.fromAHSL(1, h, (s * 0.18).clamp(0.05, 0.25), 0.95).toColor();
    final dpg1 = HSLColor.fromAHSL(1, h, (s * 0.2).clamp(0.05, 0.25), 0.05).toColor();

    // Hero gradients
    final hg2 = HSLColor.fromAHSL(1, h, (s * 0.9).clamp(0.3, 0.8), (l * 0.7).clamp(0.18, 0.35)).toColor();
    final dhg1 = HSLColor.fromAHSL(1, h, (s * 0.85).clamp(0.3, 0.75), (l * 0.6).clamp(0.15, 0.3)).toColor();

    return AppThemeSpec(
      option: AppThemeOption.custom,
      primary: primary,
      secondary: secondary,
      tertiary: tertiary,
      surface: surface,
      darkSurface: darkSurface,
      heroForeground: heroFg,
      darkHeroForeground: darkHeroFg,
      pageGradient: <Color>[pg1, pg1],
      darkPageGradient: <Color>[dpg1, dpg1],
      heroGradient: <Color>[hg2, hg2],
      darkHeroGradient: <Color>[dhg1, dhg1],
    );
  }
}

class AppController extends ChangeNotifier {
  /// Last selected app language, readable from services that have no
  /// BuildContext (notifications, tray, ...). Defaults to Arabic.
  static AppLanguage currentLanguage = AppLanguage.arabic;

  static const String _themeKey = 'app_theme_option';
  static const String _brightnessKey = 'app_brightness_mode';
  static const String _languageKey = 'app_language';
  static const String _gradeKey = 'app_grade';
  static const String _gradeSelectedKey = 'grade_selected';
  static const String _customColorKey = 'app_custom_color';

  SharedPreferences? _preferences;
  AppThemeOption _themeOption = AppThemeOption.ocean;
  AppBrightnessMode _brightnessMode = AppBrightnessMode.light;
  AppLanguage _language = AppLanguage.arabic;
  AppGrade _grade = AppGrade.primary7;
  bool _gradeSelected = false;
  Color _customColor = const Color(0xFF6750A4); // default custom color (purple)

  AppThemeOption get themeOption => _themeOption;
  AppBrightnessMode get brightnessMode => _brightnessMode;
  AppLanguage get language => _language;
  AppGrade get grade => _grade;
  bool get gradeSelected => _gradeSelected;
  Color get customColor => _customColor;
  AppThemeSpec get themeSpec => AppThemeSpec.fromOption(_themeOption, _customColor);
  Locale get locale => switch (_language) {
    AppLanguage.english => const Locale('en'),
    AppLanguage.french => const Locale('fr'),
    AppLanguage.arabic => const Locale('ar'),
  };

  ThemeData get themeData => buildAppTheme(themeSpec, _brightnessMode);

  Future<void> load() async {
    final preferences = await _ensurePreferences();
    final nextTheme = _themeFromName(preferences.getString(_themeKey));
    final nextBrightness = _brightnessFromName(
      preferences.getString(_brightnessKey),
    );
    final nextLanguage = _languageFromName(preferences.getString(_languageKey));
    final nextGrade = _gradeFromName(preferences.getString(_gradeKey));
    final nextGradeSelected = preferences.getBool(_gradeSelectedKey) ?? false;
    final savedColorValue = preferences.getInt(_customColorKey);
    final nextCustomColor = savedColorValue != null
        ? Color(savedColorValue)
        : const Color(0xFF6750A4);

    // Initialize API services with saved configuration
    debugPrint('AppController: Initializing services...');
    final ocrService = ocr_service.GoogleOCRService();
    final speechService = SpeechService();
    
    debugPrint('AppController: APIConfig.initializeServices start');
    await APIConfig.initializeServices(ocrService, speechService);
    debugPrint('AppController: APIConfig.initializeServices done');

    _themeOption = nextTheme;
    _brightnessMode = nextBrightness;
    _language = nextLanguage;
    currentLanguage = nextLanguage;
    _grade = nextGrade;
    _gradeSelected = nextGradeSelected;
    _customColor = nextCustomColor;
    debugPrint('AppController: Load complete');
    notifyListeners();
  }

  Future<void> updateTheme(AppThemeOption value) async {
    if (_themeOption == value) {
      return;
    }

    _themeOption = value;
    notifyListeners();
    final preferences = await _ensurePreferences();
    await preferences.setString(_themeKey, value.name);
  }

  Future<void> updateCustomColor(Color value) async {
    if (_customColor == value) {
      return;
    }

    _customColor = value;
    // When picking a custom color, automatically switch to custom theme
    _themeOption = AppThemeOption.custom;
    notifyListeners();
    final preferences = await _ensurePreferences();
    await preferences.setInt(_customColorKey, value.toARGB32());
    await preferences.setString(_themeKey, AppThemeOption.custom.name);
  }

  Future<void> updateBrightnessMode(AppBrightnessMode value) async {
    if (_brightnessMode == value) {
      return;
    }

    _brightnessMode = value;
    notifyListeners();
    final preferences = await _ensurePreferences();
    await preferences.setString(_brightnessKey, value.name);
  }

  Future<void> updateLanguage(AppLanguage value) async {
    if (_language == value) {
      return;
    }

    _language = value;
    currentLanguage = value;
    notifyListeners();
    final preferences = await _ensurePreferences();
    await preferences.setString(_languageKey, value.name);
  }

  Future<void> updateGrade(AppGrade value) async {
    if (_grade == value) {
      return;
    }

    _grade = value;
    _gradeSelected = true;
    notifyListeners();
    final preferences = await _ensurePreferences();
    await preferences.setString(_gradeKey, value.name);
    await preferences.setBool(_gradeSelectedKey, true);
  }


  Future<SharedPreferences> _ensurePreferences() async {
    return _preferences ??= await SharedPreferences.getInstance();
  }

  AppThemeOption _themeFromName(String? value) {
    return AppThemeOption.values.firstWhere(
      (option) => option.name == value,
      orElse: () => AppThemeOption.ocean,
    );
  }

  AppBrightnessMode _brightnessFromName(String? value) {
    return AppBrightnessMode.values.firstWhere(
      (mode) => mode.name == value,
      orElse: () => AppBrightnessMode.light,
    );
  }

  AppLanguage _languageFromName(String? value) {
    return AppLanguage.values.firstWhere(
      (language) => language.name == value,
      orElse: () => AppLanguage.arabic,
    );
  }

  AppGrade _gradeFromName(String? value) {
    return AppGrade.values.firstWhere(
      (grade) => grade.name == value,
      orElse: () => AppGrade.primary7,
    );
  }
}

class TaskEvents extends ChangeNotifier {
  static final TaskEvents instance = TaskEvents._();
  TaskEvents._();

  void refresh() {
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing from the widget tree.');
    return scope!.notifier!;
  }
}

ThemeData buildAppTheme(AppThemeSpec spec, AppBrightnessMode mode) {
  final isDark = mode == AppBrightnessMode.dark;
  final brightness = isDark ? Brightness.dark : Brightness.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: spec.primary,
      brightness: brightness,
    ),
  );
  
  final surface = spec.surfaceFor(mode);
  const ink = Color(0xFF14213D);
  final onSurface = isDark ? const Color(0xFFF1F5FF) : ink;
  // Dark mode needs lighter accents to stay readable on dark paper.
  Color accent(Color c) => isDark ? Color.lerp(c, Colors.white, 0.45)! : c;
  Color textOn(Color c) =>
      ThemeData.estimateBrightnessForColor(c) == Brightness.dark ? Colors.white : ink;
  final primary = accent(spec.primary);
  final onPrimary = textOn(primary);
  // The strong "pen line" drawn around cards, fields and buttons.
  final line = isDark ? const Color(0xFF5A6B94) : ink;

  final colorScheme = base.colorScheme.copyWith(
    primary: primary,
    secondary: accent(spec.secondary),
    tertiary: accent(spec.tertiary),
    surface: surface,
    onSurface: onSurface,
    onPrimary: onPrimary,
    onSecondary: textOn(accent(spec.secondary)),
    onTertiary: textOn(accent(spec.tertiary)),
    outline: line,
    onError: textOn(base.colorScheme.error),
  );

  return base.copyWith(
    colorScheme: colorScheme,
    scaffoldBackgroundColor: spec.pageGradientFor(mode).last,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      foregroundColor: onSurface,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: line, width: 1.5),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: ZoomPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: ZoomPageTransitionsBuilder(),
      },
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: line, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: line, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colorScheme.primary, width: 2.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      labelStyle: TextStyle(color: onSurface.withValues(alpha: 0.7)),
      hintStyle: TextStyle(color: onSurface.withValues(alpha: 0.5)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: colorScheme.primary,
        foregroundColor: onPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: colorScheme.primary,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: line, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? colorScheme.surfaceContainerHighest : colorScheme.inverseSurface,
      contentTextStyle: TextStyle(color: isDark ? onSurface : colorScheme.onInverseSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: colorScheme.primary,
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: onSurface.withValues(alpha: 0.8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: line, width: 1.5),
      ),
      titleTextStyle: TextStyle(
        color: onSurface,
        fontWeight: FontWeight.w800,
        fontSize: 20,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      elevation: 0,
      backgroundColor: surface,
      indicatorColor: colorScheme.primary.withValues(alpha: isDark ? 0.28 : 0.14),
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: onSurface),
      ),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 23,
          color: selected ? colorScheme.primary : onSurface.withValues(alpha: 0.55),
        );
      }),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: surface,
      indicatorColor: colorScheme.primary.withValues(alpha: isDark ? 0.28 : 0.14),
      selectedIconTheme: IconThemeData(color: colorScheme.primary, size: 24),
      unselectedIconTheme:
          IconThemeData(color: onSurface.withValues(alpha: 0.55), size: 23),
      selectedLabelTextStyle:
          TextStyle(color: colorScheme.primary, fontWeight: FontWeight.w700),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colorScheme.primary.withValues(alpha: isDark ? 0.18 : 0.08),
      selectedColor: colorScheme.primary.withValues(alpha: isDark ? 0.34 : 0.18),
      side: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.4)),
      labelStyle: TextStyle(fontWeight: FontWeight.w600, color: onSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    listTileTheme: ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      iconColor: colorScheme.primary,
      titleTextStyle: TextStyle(
        color: onSurface,
        fontWeight: FontWeight.w600,
        fontSize: 15,
      ),
      subtitleTextStyle: TextStyle(
        color: onSurface.withValues(alpha: 0.62),
        fontSize: 13,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
      thickness: 1,
      space: 1,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
    ),
    textTheme: base.textTheme
        .apply(bodyColor: onSurface, displayColor: onSurface)
        .copyWith(
          headlineLarge: TextStyle(
            color: onSurface,
            fontWeight: FontWeight.w900,
            letterSpacing: -1.4,
            height: 1.0,
          ),
          headlineMedium: TextStyle(
            color: onSurface,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
          headlineSmall: TextStyle(
            color: onSurface,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
          ),
          titleLarge: TextStyle(color: onSurface, fontWeight: FontWeight.w700),
          titleMedium: TextStyle(color: onSurface, fontWeight: FontWeight.w700),
          bodyLarge: TextStyle(color: onSurface, height: 1.5),
          bodyMedium: TextStyle(color: onSurface, height: 1.45),
        ),
  );
}
