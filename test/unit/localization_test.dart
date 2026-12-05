import 'package:daily_sudoku/app/core/app_translations.dart';
import 'package:daily_sudoku/app/core/enums/difficulty.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all nine languages have complete nonempty translations', () {
    final translations = AppTranslations().keys;
    expect(translations.keys.toSet(), {
      'en',
      'ko',
      'ja',
      'zh_CN',
      'zh_TW',
      'es',
      'fr',
      'de',
      'pt_BR',
    });
    final english = translations['en']!;
    expect(english.keys.where((key) => key.startsWith('surface_')).length, 180);
    for (final entry in translations.entries) {
      expect(entry.value.keys.toSet(), english.keys.toSet());
      expect(
        entry.value.values.every((value) => value.trim().isNotEmpty),
        true,
      );
      if (entry.key != 'en') {
        expect(
          entry.value['surface_academy_title'],
          isNot(english['surface_academy_title']),
        );
      }
    }
  });

  test(
    'language picker uses catalog endonyms and all difficulty keys exist',
    () {
      final translations = AppTranslations().keys;
      expect(AppTranslations.languageNames.keys.toList(), [
        'en',
        'ko',
        'ja',
        'zh_CN',
        'zh_TW',
        'es',
        'fr',
        'de',
        'pt_BR',
      ]);
      for (final entry in translations.entries) {
        expect(
          AppTranslations.languageNames[entry.key],
          entry.value['surface_locale_name'],
        );
        for (final difficulty in Difficulty.values) {
          expect(entry.value[difficulty.translationKey], isNotEmpty);
        }
      }
      expect(AppTranslations.languageNames['ko'], '한국어');
      expect(translations['en']!['easy'], 'Easy');
      expect(translations['ko']!['easy'], '하');
      expect(translations['ja']!['easy'], isNot('하'));
    },
  );

  test('locale resolution handles scripts and regional variants', () {
    expect(
      AppTranslations.resolveLocale([
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ]),
      const Locale('zh', 'TW'),
    );
    expect(
      AppTranslations.resolveLocale([const Locale('zh', 'HK')]),
      const Locale('zh', 'TW'),
    );
    expect(
      AppTranslations.resolveLocale([const Locale('zh', 'MO')]),
      const Locale('zh', 'TW'),
    );
    expect(
      AppTranslations.resolveLocale([const Locale('zh', 'CN')]),
      const Locale('zh', 'CN'),
    );
    expect(
      AppTranslations.resolveLocale([const Locale('pt', 'PT')]),
      const Locale('pt', 'BR'),
    );
    expect(
      AppTranslations.resolveLocale([const Locale('es', 'MX')]),
      const Locale('es'),
    );
    expect(
      AppTranslations.resolveLocale([
        const Locale('ru'),
        const Locale('fr', 'CA'),
      ]),
      const Locale('fr'),
    );
    expect(
      AppTranslations.resolveLocale([const Locale('ru')]),
      const Locale('en'),
    );
    expect(AppTranslations.resolveLocale([]), const Locale('en'));
  });
}
