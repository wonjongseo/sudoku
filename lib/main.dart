import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import 'app/core/app_themes.dart';
import 'app/core/app_translations.dart';
import 'app/services/ads/ad_service.dart';
import 'app/services/purchases/support_service.dart';
import 'app/services/storage/local_store.dart';
import 'app/ui/app_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Get.put(LocalStore(), permanent: true);
  Get.put(SupportService(), permanent: true);
  Get.put(AdService(), permanent: true);
  runApp(const SudokuApp());
}

class SudokuApp extends StatefulWidget {
  const SudokuApp({super.key});
  @override
  State<SudokuApp> createState() => _SudokuAppState();
}

class _SudokuAppState extends State<SudokuApp> {
  ThemeMode themeMode = ThemeMode.system;
  String localeCode = 'system';
  @override
  Widget build(BuildContext context) => GetMaterialApp(
    title: 'Sudoku',
    debugShowCheckedModeBanner: false,
    themeMode: themeMode,
    theme: AppThemes.light,
    darkTheme: AppThemes.dark,
    locale: localeCode == 'system' ? Get.deviceLocale : appLocale(localeCode),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [
      Locale('en'),
      Locale('ko'),
      Locale('ja'),
      Locale('zh', 'CN'),
      Locale('zh', 'TW'),
      Locale('es'),
      Locale('fr'),
      Locale('de'),
      Locale('pt', 'BR'),
    ],
    fallbackLocale: const Locale('en'),
    translations: AppTranslations(),
    home: AppShell(
      onTheme: (v) => setState(() => themeMode = v),
      onLocale: (v) => setState(() => localeCode = v),
    ),
  );
}
