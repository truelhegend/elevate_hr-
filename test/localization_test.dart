import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:elevate_hr/core/l10n/app_languages.dart';
import 'package:elevate_hr/core/l10n/app_localizations.dart';
import 'package:elevate_hr/core/l10n/locale_provider.dart';
import 'package:elevate_hr/core/l10n/translations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AppLocalizations.current = const AppLocalizations(Locale('en'));
  });

  test('every supported language has a catalog entry', () {
    for (final language in appLanguages) {
      expect(
        translations.containsKey(language.code),
        isTrue,
        reason: 'missing translations for ${language.code}',
      );
    }
  });

  test('English falls back to the source string', () {
    AppLocalizations.current = const AppLocalizations(Locale('en'));
    expect(tr('Dashboard'), 'Dashboard');
    expect(tr('This key does not exist'), 'This key does not exist');
  });

  test('translates UI strings for a target language', () {
    AppLocalizations.current = const AppLocalizations(Locale('es'));
    expect(tr('Dashboard'), 'Panel');
    expect(tr('Settings'), 'Ajustes');
    expect(tr('Good Morning'), isNot('Good Morning'));
    expect(tr('Create chat'), isNot('Create chat'));
    expect(tr('No colleagues found'), isNot('No colleagues found'));
  });

  test('substitutes placeholders after translation', () {
    AppLocalizations.current = const AppLocalizations(Locale('es'));
    expect(
      tr('There are {count} pending approvals requiring attention.', {
        'count': '4',
      }),
      contains('4'),
    );
    expect(
      tr('{count} employees', {'count': '12'}),
      '12 empleados',
    );
    expect(
      tr('{count} selected', {'count': '2'}),
      contains('2'),
    );
  });

  test('attachment strings are translated in every language', () {
    const keys = [
      'Add attachment',
      'Photo',
      'Document',
      'Uploading...',
      'That file is too large (max 20 MB).',
      'Attachment not sent',
      'Could not open attachment',
      'Could not open the picker',
    ];

    for (final language in appLanguages) {
      if (language.code == 'en') continue;
      for (final key in keys) {
        final value = translations[language.code]?[key];
        expect(
          value,
          isNotNull,
          reason: '${language.code} is missing "$key"',
        );
        expect(value, isNotEmpty);
      }
    }

    // Curated overrides: Google returned the verb "dokumentieren" and the
    // download wording "téléchargement".
    expect(translations['de']?['Document'], 'Dokument');
    expect(translations['fr']?['Uploading...'], 'Envoi en cours...');
  });

  test('changing language updates the global lookup immediately', () async {
    SharedPreferences.setMockInitialValues({});
    final provider = LocaleProvider();
    await provider.setLanguage('fr');

    // The lookup must be current before listeners rebuild, otherwise child
    // widgets can render one frame in the previous language.
    expect(AppLocalizations.current.locale.languageCode, 'fr');
    expect(tr('Dashboard'), 'Tableau de bord');
  });

  test('marks right-to-left languages', () {
    AppLocalizations.current = const AppLocalizations(Locale('ar'));
    expect(AppLocalizations.current.isRtl, isTrue);
    expect(AppLocalizations.current.textDirection, TextDirection.rtl);

    AppLocalizations.current = const AppLocalizations(Locale('en'));
    expect(AppLocalizations.current.isRtl, isFalse);
    expect(AppLocalizations.current.textDirection, TextDirection.ltr);
  });
}
