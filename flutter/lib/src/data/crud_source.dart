import '../format/crud_text.dart';
import '../schema/page_schema.dart';
import 'crud_files.dart';

/// Which rows to show: a 1-based page, a size, a sort and filters keyed like the API (`name`, `price.from`).
class CrudQuery {
  const CrudQuery({this.page = 1, this.size = 25, this.sort, this.filters = const {}});

  final int page, size;
  final SortSchema? sort;
  final Map<String, String> filters;
}

class CrudRows {
  const CrudRows(this.items, this.total);

  final List<CrudRow> items;
  final int total;
}

/// What a call gave: a value, or a status with field errors and a message. Sources never throw for a refused call.
class CrudResult<T> {
  const CrudResult.ok(this.value, [this.status = 200])
      : errors = const {},
        message = null;
  const CrudResult.failed(this.status, {this.errors = const {}, this.message}) : value = null;

  final T? value;

  /// The HTTP status, or 0 when the server couldn't be reached.
  final int status;
  final Map<String, List<String>> errors;
  final String? message;

  bool get ok => status >= 200 && status < 300;

  /// The text to show for a failure.
  String get problem => errors.values.expand((e) => e).firstOrNull ?? message ?? 'Error $status';
}

/// Where pages and rows come from. Use `MemorySource`, `ApiSource`, or your own (a database, another API).
abstract class CrudSource {
  /// The classes with `@CrudPage`: pass `crudPages` from the generated file.
  CrudSource({this.pages = const [], this.texts = const {}});

  final List<CrudPageDef<Object?>> pages;

  /// Texts by language, for labels and buttons: `{'ar': {'Customers': 'العملاء'}}`.
  final Map<String, Map<String, String>> texts;

  /// The language to show: set by the app.
  String culture = 'en';

  String text(String key) => crudText(key, culture, texts);

  /// The Dart declaration of a page, or null when only the server has it.
  CrudPageDef<Object?>? find(String page) => pages.where((p) => p.schema.page == page).firstOrNull;

  Future<CrudResult<List<PageInfo>>> menu() async => CrudResult.ok([
        for (final CrudPageDef(schema: s) in pages)
          PageInfo(id: s.page, title: text(s.title), group: s.group == null ? null : text(s.group!), parent: s.parentPage),
      ]);

  Future<CrudResult<PageSchema>> schema(String page) async {
    final found = find(page);
    return found == null ? const CrudResult.failed(404) : CrudResult.ok(found.schema.localized(culture, text));
  }

  Future<CrudResult<CrudRows>> list(String page, CrudQuery query);
  Future<CrudResult<CrudRow>> get(String page, String id);

  /// Adds a row, or changes the one with [id].
  Future<CrudResult<CrudRow>> save(String page, String? id, CrudRow values);
  Future<CrudResult<void>> delete(String page, String id);

  /// Options for a drop-down: matching [search], or the ones in [ids] to label a value already chosen.
  Future<CrudResult<List<LookupItem>>> lookup(String page, {String? search, List<String> ids = const [], int take = 30});

  /// Whether it keeps who changed what.
  bool get history => false;

  /// The files it reads and writes: `xlsx`, `csv`, or none.
  List<String> get fileFormats => const [];

  /// Soft-deleted rows, with the filters and sort of the list.
  Future<CrudResult<CrudRows>> deleted(String page, CrudQuery query) async => const CrudResult.failed(404);

  Future<CrudResult<void>> restoreDeleted(String page, String id) async => const CrudResult.failed(404);

  /// Removes a soft-deleted row for good.
  Future<CrudResult<void>> purge(String page, String id) async => const CrudResult.failed(404);

  /// The changes of one row, newest first, or the rows deleted lately without an [id].
  Future<CrudResult<List<CrudRow>>> changes(String page, [String? id]) async => const CrudResult.failed(404);

  /// Gives a row the values it had after one change.
  Future<CrudResult<void>> restoreChange(String page, String id, Object change) async => const CrudResult.failed(404);

  /// The rows of a list as a file, in one of the [fileFormats].
  Future<CrudResult<CrudFile>> exportFile(String page, String format, CrudQuery query) async => const CrudResult.failed(404);

  /// An empty file with the page's columns. [children] adds a sheet for each child page (Excel only).
  Future<CrudResult<CrudFile>> importTemplate(String page, String format, {bool children = false}) async => const CrudResult.failed(404);

  /// Checks a file ([dryRun]) or adds its rows. [validRows] skips rows with problems; [match] updates rows with the same value.
  Future<CrudResult<CrudRow>> importFile(
    String page,
    CrudFile file, {
    required bool dryRun,
    Map<String, String> fixed = const {},
    bool validRows = false,
    String? match,
  }) async =>
      const CrudResult.failed(404);

  /// Rows as objects, for your own screens and code: `source.items(customersPage)`.
  Future<List<T>> items<T>(CrudPageDef<T> page, [CrudQuery query = const CrudQuery()]) async {
    final result = await list(page.schema.page, query);
    if (!result.ok) throw StateError(result.problem);
    return [for (final row in result.value!.items) page.fromRow(row)];
  }
}
