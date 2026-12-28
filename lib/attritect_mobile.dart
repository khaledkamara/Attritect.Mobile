/// Attributes on a Dart class become a mobile list, form, search and menu.
library;

export 'attributes.dart' hide Key; // Flutter has its own Key
export 'src/data/api_source.dart';
export 'src/data/crud_auth.dart';
export 'src/data/crud_cache.dart';
export 'src/data/crud_files.dart';
export 'src/data/crud_source.dart';
export 'src/data/local_source.dart';
export 'src/data/memory_source.dart';
export 'src/format/crud_format.dart' show ToZone, display;
export 'src/format/hijri.dart';
export 'src/schema/page_schema.dart';
export 'src/widgets/crud_app.dart';
export 'src/widgets/crud_form.dart';
export 'src/widgets/crud_page.dart' show CrudPageView;
export 'src/widgets/crud_scope.dart';
