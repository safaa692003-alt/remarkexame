import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Global reactive language manager (Arabic <-> English).
class LocaleService {
  LocaleService._();
  static final LocaleService instance = LocaleService._();

  static const String _prefKey = 'smart_exam_grader_locale';

  final ValueNotifier<Locale> notifier = ValueNotifier<Locale>(
    const Locale('ar'),
  );

  Locale get locale => notifier.value;
  bool get isEnglish => notifier.value.languageCode == 'en';
  bool get isArabic => !isEnglish;

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'en' || saved == 'ar') {
        notifier.value = Locale(saved!);
      }
    } catch (_) {}
  }

  Future<void> setLanguageCode(String code) async {
    final normalized = code.toLowerCase() == 'en' ? 'en' : 'ar';
    if (notifier.value.languageCode == normalized) return;
    notifier.value = Locale(normalized);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, normalized);
    } catch (_) {}
  }

  Future<void> toggle() => setLanguageCode(isEnglish ? 'ar' : 'en');
}

/// Concise bilingual translation helper.
String tr(String ar, String en) => LocaleService.instance.isEnglish ? en : ar;

/// Subscribes the calling widget's [BuildContext] to locale changes so it
/// rebuilds immediately when the user switches between Arabic and English.
Locale watchLocale(BuildContext context) => Localizations.localeOf(context);
