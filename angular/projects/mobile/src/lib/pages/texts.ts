import { CrudUiOptions, crudText } from '@attritect/pro-ui-angular';

/** The few texts that the web admin has no use for. */
const TEXTS: Record<string, Record<string, string>> = {
  en: { Filter: 'Filter', 'Sort by': 'Sort by', Direction: 'Direction', Ascending: 'Ascending', Descending: 'Descending', More: 'More', Choose: 'Choose…', None: 'None', 'Nothing found.': 'Nothing found.', 'Nothing here yet.': 'Nothing here yet.', Add: 'Add' },
  ar: { Filter: 'تصفية', 'Sort by': 'الترتيب حسب', Direction: 'الاتجاه', Ascending: 'تصاعدي', Descending: 'تنازلي', More: 'المزيد', Choose: 'اختر…', None: 'بدون', 'Nothing found.': 'لا توجد نتائج.', 'Nothing here yet.': 'لا يوجد شيء بعد.', Add: 'إضافة' },
};

/** A text of the screens: `CrudUiOptions.texts` first, then the web admin's own, then the ones above. */
export function mobileText(key: string, culture?: string | null, options?: Pick<CrudUiOptions, 'texts'> | null): string {
  const found = crudText(key, culture, options);
  return found !== key ? found : TEXTS[(culture ?? 'en').split('-')[0].toLowerCase()]?.[key] ?? TEXTS['en'][key] ?? key;
}
