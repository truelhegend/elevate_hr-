import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_languages.dart';
import 'app_localizations.dart';

class LocaleProvider extends ChangeNotifier {
  static const String _key = 'app_language';

  Locale _locale = const Locale('en');

  Locale get locale => _locale;

  AppLanguage get language => languageFor(_locale.languageCode);

  LocaleProvider() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_key);
    if (code == null || code.isEmpty) return;
    if (!appLanguages.any((item) => item.code == code)) return;
    _locale = Locale(code);
    // Update the global lookup before notifying listeners. Widgets rebuild in
    // an unspecified order, and children may rebuild before the app root, so
    // relying on the root build to set this leaves some text in the old
    // language for a frame (or until the next rebuild).
    AppLocalizations.current = AppLocalizations(_locale);
    notifyListeners();
  }

  Future<void> setLanguage(String code) async {
    if (!appLanguages.any((item) => item.code == code)) return;
    if (_locale.languageCode == code) return;
    _locale = Locale(code);
    AppLocalizations.current = AppLocalizations(_locale);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, code);
    notifyListeners();
  }

  Future<void> setLocale(Locale locale) => setLanguage(locale.languageCode);
}

final localeProvider = ChangeNotifierProvider<LocaleProvider>(
  (ref) => LocaleProvider(),
);

/// Kept for existing imports.
final localeProviderOverride = localeProvider;
