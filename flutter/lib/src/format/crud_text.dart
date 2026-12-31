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
    'No answer to a save': 'The server gave no answer. It may have been saved: check the list before you save again.',
    'Bad answer': "The server's answer couldn't be read.",
    'Busy': 'The server is busy or has a problem. Try again in a moment.',
    'Storage': "The phone couldn't read or save this. Check its free space.",
    'File problem': "The file couldn't be opened or saved.",
    'Several match': 'more than one row has this name.',
    'Nothing here': 'Nothing here yet.',
    'Sort': 'Sort',
    'Menu': 'Menu',
    'Language': 'Language',
    'Delete row?': 'Delete this row?',
    'Restore row?': 'Restore this row?',
    'More': 'More',
    'Sign-in code': 'Code from your authenticator app',
    'Restore the parent first': 'The row it belongs to is deleted. Restore that one first.',
    'Already there': 'A row with this ID is already there.',
    'CSV only': 'Choose a CSV file. In Excel: Save as, CSV UTF-8.',
    'No matching columns': "None of the columns match this page's fields. Download the template to see them.",
  },
  'ar': {
    'Offline': 'تعذر الاتصال بالخادم. تحقق من الاتصال.',
    'Try again': 'إعادة المحاولة',
    'No answer to a save': 'لم يرد الخادم. ربما تم الحفظ: راجع القائمة قبل الحفظ مرة أخرى.',
    'Bad answer': 'تعذرت قراءة رد الخادم.',
    'Busy': 'الخادم مشغول أو به مشكلة. أعد المحاولة بعد قليل.',
    'Storage': 'تعذر على الهاتف القراءة أو الحفظ. تحقق من المساحة المتوفرة.',
    'File problem': 'تعذر فتح الملف أو حفظه.',
    'Several match': 'يوجد أكثر من صف بهذا الاسم.',
    'Nothing here': 'لا يوجد شيء هنا بعد.',
    'Sort': 'ترتيب',
    'Menu': 'القائمة',
    'Language': 'اللغة',
    'Delete row?': 'حذف هذا الصف؟',
    'Restore row?': 'استعادة هذا الصف؟',
    'More': 'المزيد',
    'Sign-in code': 'الرمز من تطبيق المصادقة',
    'Restore the parent first': 'الصف الذي ينتمي إليه محذوف. استعد ذلك الصف أولًا.',
    'Already there': 'يوجد صف بهذا المعرف بالفعل.',
    'CSV only': 'اختر ملف CSV. في Excel: حفظ باسم، CSV UTF-8.',
    'No matching columns': 'لا يوجد عمود يطابق حقول هذه الصفحة. نزّل القالب لرؤيتها.',
  },
};
