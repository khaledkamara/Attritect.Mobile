import 'crud_text_data.g.dart';

/// The app's own texts (buttons, prompts) by culture, then language. [extra] adds or overrides any language.
String crudText(String key, String? culture, [Map<String, Map<String, String>> extra = const {}]) {
  final name = culture ?? 'en';
  final language = name.split('-').first.toLowerCase();
  for (final source in [extra, builtInTexts, _mobileTexts]) {
    final text = source[name]?[key] ?? source[language]?[key];
    if (text != null) return text;
  }
  return key;
}

bool isArabic(String? culture) => (culture ?? '').toLowerCase().startsWith('ar');

/// Turns Arabic and Persian digits into 0-9, so people can type numbers and dates with their own keyboard.
String latinDigits(String text) => text.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
      final code = m[0]!.codeUnitAt(0);
      return '${code - (code < 0x06f0 ? 0x0660 : 0x06f0)}';
    });

/// Texts only the phone needs, kept apart from the ones shared with the web UIs.
const _mobileTexts = {
  'en': {
    'Offline': "Can't reach the server. Check your connection.",
    'Try again': 'Try again',
    'Nothing here': 'Nothing here yet.',
    'Sort': 'Sort',
    'Menu': 'Menu',
    'Language': 'Language',
    'Delete row?': 'Delete this row?',
    'Restore row?': 'Restore this row?',
    'More': 'More',
    'Sign-in code': 'Code from your authenticator app',
  },
  'ar': {
    'Offline': 'تعذر الاتصال بالخادم. تحقق من الاتصال.',
    'Try again': 'إعادة المحاولة',
    'Nothing here': 'لا يوجد شيء هنا بعد.',
    'Sort': 'ترتيب',
    'Menu': 'القائمة',
    'Language': 'اللغة',
    'Delete row?': 'حذف هذا الصف؟',
    'Restore row?': 'استعادة هذا الصف؟',
    'More': 'المزيد',
    'Sign-in code': 'الرمز من تطبيق المصادقة',
  },
};
