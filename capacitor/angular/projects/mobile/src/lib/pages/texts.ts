import { CrudUiOptions, crudText } from '@attritect/pro-ui-angular';

/** The few texts that the web admin has no use for. */
const TEXTS: Record<string, Record<string, string>> = {
  en: { Call: 'Call', Filter: 'Filter', 'Sort by': 'Sort by', Direction: 'Direction', Ascending: 'Ascending', Descending: 'Descending', More: 'More', Choose: 'Choose…', None: 'None', 'Nothing found.': 'Nothing found.', 'Nothing here yet.': 'Nothing here yet.', Add: 'Add', 'No connection.': 'No connection.', 'Last saved': 'This list was saved', Kept: 'Rows saved', 'Try again': 'Try again' },
  ar: { Call: 'اتصال', Filter: 'تصفية', 'Sort by': 'الترتيب حسب', Direction: 'الاتجاه', Ascending: 'تصاعدي', Descending: 'تنازلي', More: 'المزيد', Choose: 'اختر…', None: 'بدون', 'Nothing found.': 'لا توجد نتائج.', 'Nothing here yet.': 'لا يوجد شيء بعد.', Add: 'إضافة', 'No connection.': 'لا يوجد اتصال.', 'Last saved': 'هذه آخر نسخة محفوظة', Kept: 'الصفوف المحفوظة', 'Try again': 'حاول مرة أخرى' },
};

/** A text of the screens: `CrudUiOptions.texts` first, then the web admin's own, then the ones above. */
export function mobileText(key: string, culture?: string | null, options?: Pick<CrudUiOptions, 'texts'> | null): string {
  const found = crudText(key, culture, options);
  return found !== key ? found : TEXTS[(culture ?? 'en').split('-')[0].toLowerCase()]?.[key] ?? TEXTS['en'][key] ?? key;
}
