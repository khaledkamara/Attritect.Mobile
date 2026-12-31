import 'package:flutter/foundation.dart';

import '../data/crud_source.dart';
import '../schema/page_schema.dart';

/// The state of one list, without any widget, so it can be tested on its own.
class CrudListController extends ChangeNotifier {
  CrudListController(
    this.source,
    this.page, {
    this.fixed = const {},
    this.pageSize = 25,
    Future<CrudResult<CrudRows>> Function(String page, CrudQuery query)? fetch,
    Future<CrudResult<void>> Function(String page, String id)? remove,
  })  : _source = fetch ?? source.list,
        _remove = remove ?? source.delete;

  final Future<CrudResult<CrudRows>> Function(String page, CrudQuery query) _source;
  final Future<CrudResult<void>> Function(String page, String id) _remove;

  final CrudSource source;
  final String page;

  /// Filters that can't be cleared: the parent of a child page.
  final Map<String, String> fixed;
  final int pageSize;

  PageSchema? schema;
  List<CrudRow> rows = [];
  int total = 0;
  SortSchema? sort;
  Map<String, String> filters = {};

  /// The last call's failure, or null. With rows on screen it is shown below them.
  CrudResult<Object?>? failure;
  bool loading = false;

  int _loadedPages = 0, _wanted = 1;
  int _run = 0; // a newer search makes the answers of older ones irrelevant
  bool _disposed = false;

  bool get hasMore => rows.length < total;
  String idOf(CrudRow row) => '${row[schema!.key]}';

  Future<void> open() async {
    final result = await source.schema(page);
    if (_disposed) return;
    if (!result.ok) return _set(() => failure = result);
    schema = result.value;
    sort = schema!.sort;
    await refresh();
  }

  /// Loads the first rows again. The current ones stay visible until the answer is here.
  Future<void> refresh() => _load(1);

  Future<void> loadMore() async {
    if (!loading && hasMore) await _load(_loadedPages + 1);
  }

  /// Asks again for what the last [failure] was about.
  Future<void> retry() => schema == null ? open() : _load(_wanted);

  Future<void> search(Map<String, String> values) {
    filters = {for (final e in values.entries) if (e.value.trim().isNotEmpty) e.key: e.value};
    return refresh();
  }

  Future<void> sortBy(SortSchema value) {
    sort = value;
    return refresh();
  }

  Future<CrudResult<void>> delete(String id) => take(id, _remove);

  /// Runs something after which the row isn't in this list anymore.
  Future<CrudResult<void>> take(String id, Future<CrudResult<void>> Function(String page, String id) action) async {
    final result = await action(page, id);
    if (result.ok && !_disposed) {
      _set(() {
        rows = [for (final row in rows) if (idOf(row) != id) row];
        total--;
        // The rows after it moved up by one, so the last page is asked for again (known rows are skipped).
        _loadedPages = rows.length ~/ pageSize;
      });
    }
    return result;
  }

  /// After a change to one row: loads only the page it is on, so the list doesn't jump.
  Future<void> reloadRow(String id) async {
    final index = rows.indexWhere((row) => idOf(row) == id);
    if (index < 0) return refresh();
    final run = _run;
    final number = index ~/ pageSize + 1;
    final result = await _fetch(number);
    if (_disposed || run != _run) return;
    if (!result.ok) {
      _wanted = 1;
      return _set(() => failure = result);
    }
    final start = (number - 1) * pageSize;
    final fresh = result.value!.items;
    final ids = fresh.map(idOf).toSet();
    _set(() {
      total = result.value!.total;
      bool other(CrudRow row) => !ids.contains(idOf(row)) && idOf(row) != id;
      rows = [...rows.take(start).where(other), ...fresh, ...rows.skip(start + pageSize).where(other)];
    });
  }

  Future<void> _load(int number) async {
    final run = ++_run;
    _wanted = number;
    _set(() => loading = true);
    final result = await _fetch(number);
    if (_disposed || run != _run) return;
    _set(() {
      loading = false;
      failure = result.ok ? null : result;
      if (!result.ok) return;
      _loadedPages = number;
      total = result.value!.total;
      if (number == 1) {
        rows = result.value!.items;
      } else {
        final known = rows.map(idOf).toSet();
        rows = [...rows, for (final row in result.value!.items) if (!known.contains(idOf(row))) row];
        if (result.value!.items.isEmpty) total = rows.length; // rows were deleted meanwhile
      }
    });
  }

  /// What the list shows now, from the first row.
  CrudQuery get query => CrudQuery(size: pageSize, sort: sort, filters: {...filters, ...fixed});

  Future<CrudResult<CrudRows>> _fetch(int number) =>
      _source(page, CrudQuery(page: number, size: pageSize, sort: sort, filters: {...filters, ...fixed}));

  void _set(VoidCallback change) {
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
