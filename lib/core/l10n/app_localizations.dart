import 'package:flutter/material.dart';

import 'app_languages.dart';
import 'translations.dart';

/// Runtime translations for the app.
///
/// English source strings are used as keys. Missing translations fall back to
/// the English key, so new UI text never blocks a release.
class AppLocalizations {
  final Locale locale;

  const AppLocalizations(this.locale);

  /// The active localization. Kept in sync by the delegate and the app shell so
  /// `tr()` can be called from anywhere, including models and helpers that do
  /// not receive a `BuildContext`.
  static AppLocalizations current = const AppLocalizations(Locale('en'));

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        current;
  }

  String t(String key) {
    final language = translations[locale.languageCode];
    return language?[key] ?? key;
  }

  bool get isRtl => languageFor(locale.languageCode).rtl;

  TextDirection get textDirection =>
      isRtl ? TextDirection.rtl : TextDirection.ltr;

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static List<Locale> get supportedLocales =>
      appLanguages.map((language) => Locale(language.code)).toList();
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      appLanguages.any((language) => language.code == locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async => AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

/// Translate an English source string using the active locale.
///
/// Optional `args` are substituted into `{placeholder}` tokens, so translated
/// sentences can keep the correct word order for the target language.
String tr(String key, [Map<String, String>? args]) {
  var value = AppLocalizations.current.t(key);
  if (args == null) return value;
  for (final entry in args.entries) {
    value = value.replaceAll('{${entry.key}}', entry.value);
  }
  return value;
}
