/// Languages the app can display.
///
/// These are the most widely used world languages. Each entry drives both the
/// language picker in Settings and the locales Flutter will accept.
class AppLanguage {
  final String code;
  final String englishName;
  final String nativeName;
  final bool rtl;

  const AppLanguage({
    required this.code,
    required this.englishName,
    required this.nativeName,
    this.rtl = false,
  });
}

const List<AppLanguage> appLanguages = [
  AppLanguage(code: 'en', englishName: 'English', nativeName: 'English'),
  AppLanguage(code: 'es', englishName: 'Spanish', nativeName: 'Español'),
  AppLanguage(code: 'fr', englishName: 'French', nativeName: 'Français'),
  AppLanguage(code: 'de', englishName: 'German', nativeName: 'Deutsch'),
  AppLanguage(code: 'pt', englishName: 'Portuguese', nativeName: 'Português'),
  AppLanguage(code: 'it', englishName: 'Italian', nativeName: 'Italiano'),
  AppLanguage(code: 'nl', englishName: 'Dutch', nativeName: 'Nederlands'),
  AppLanguage(code: 'ru', englishName: 'Russian', nativeName: 'Русский'),
  AppLanguage(code: 'ar', englishName: 'Arabic', nativeName: 'العربية', rtl: true),
  AppLanguage(code: 'hi', englishName: 'Hindi', nativeName: 'हिन्दी'),
  AppLanguage(code: 'bn', englishName: 'Bengali', nativeName: 'বাংলা'),
  AppLanguage(code: 'zh', englishName: 'Chinese', nativeName: '中文'),
  AppLanguage(code: 'ja', englishName: 'Japanese', nativeName: '日本語'),
  AppLanguage(code: 'ko', englishName: 'Korean', nativeName: '한국어'),
  AppLanguage(code: 'tr', englishName: 'Turkish', nativeName: 'Türkçe'),
  AppLanguage(code: 'id', englishName: 'Indonesian', nativeName: 'Bahasa Indonesia'),
  AppLanguage(code: 'ms', englishName: 'Malay', nativeName: 'Bahasa Melayu'),
  AppLanguage(code: 'sw', englishName: 'Swahili', nativeName: 'Kiswahili'),
  AppLanguage(code: 'pl', englishName: 'Polish', nativeName: 'Polski'),
  AppLanguage(code: 'uk', englishName: 'Ukrainian', nativeName: 'Українська'),
  AppLanguage(code: 'vi', englishName: 'Vietnamese', nativeName: 'Tiếng Việt'),
  AppLanguage(code: 'th', englishName: 'Thai', nativeName: 'ไทย'),
  AppLanguage(code: 'fa', englishName: 'Persian', nativeName: 'فارسی', rtl: true),
  AppLanguage(code: 'ur', englishName: 'Urdu', nativeName: 'اردو', rtl: true),
  AppLanguage(code: 'he', englishName: 'Hebrew', nativeName: 'עברית', rtl: true),
  AppLanguage(code: 'el', englishName: 'Greek', nativeName: 'Ελληνικά'),
];

AppLanguage languageFor(String code) => appLanguages.firstWhere(
  (language) => language.code == code,
  orElse: () => appLanguages.first,
);
