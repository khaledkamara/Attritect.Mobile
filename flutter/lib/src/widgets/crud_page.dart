import 'package:flutter/material.dart';

import '../data/api_source.dart';
import '../data/crud_source.dart';
import '../schema/page_schema.dart';
import 'crud_confirm.dart';
import 'crud_deleted.dart';
import 'crud_form.dart';
import 'crud_history.dart';
import 'crud_import.dart';
import 'crud_list_controller.dart';
import 'crud_message.dart';
import 'crud_permissions.dart';
import 'crud_row_tile.dart';
import 'crud_scope.dart';
import 'crud_search_sheet.dart';

/// One page: its rows, with search, sort, add, edit, delete and child pages. Needs a `CrudScope` above it.
class CrudPageView extends StatefulWidget {
  const CrudPageView(this.page, {super.key, this.title, this.fixed = const {}, this.filters = const {}});

  /// The page id: the first argument of `@CrudPage`.
  final String page;

  /// Shown until the page's own title is loaded.
  final String? title;

  /// Filters that can't be changed, which new rows get too: the parent of a child page.
  final Map<String, String> fixed;

  /// The search it opens with, which people can change.
  final Map<String, String> filters;

  @override
  State<CrudPageView> createState() => _CrudPageViewState();
}

class _CrudPageViewState extends State<CrudPageView> {
  CrudListController? _list;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = CrudScope.of(context);
    if (_list?.source == scope.source) return;
    _list?.dispose();
    _list = CrudListController(scope.source, widget.page, fixed: widget.fixed, pageSize: scope.pageSize)
      ..filters = {...widget.filters}
      ..open();
  }

  @override
  void dispose() {
    _list?.dispose();
    super.dispose();
  }

  Future<void> _edit(String? id) async {
    final list = _list!;
    final saved = await Navigator.of(context).push(MaterialPageRoute<bool>(
      fullscreenDialog: true,
      builder: (_) => CrudForm(schema: list.schema!, id: id, fixed: widget.fixed),
    ));
    if (saved == true) await (id == null ? list.refresh() : list.reloadRow(id));
  }

  Future<bool> _confirmDelete(String id) async {
    final t = _list!.source.text;
    if (!await confirm(context, t('Delete row?'), yes: t('Delete'), no: t('Cancel'))) return false;
    final result = await _list!.delete(id);
    if (!result.ok && mounted) showProblem(context, result.problem);
    return result.ok;
  }

  /// Opens a screen that answers true when rows changed.
  Future<void> _open(Widget screen) async {
    final changed = await Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => screen));
    if (changed == true && mounted) await _list!.refresh();
  }

  Future<void> _export(CrudSource source, String format) async {
    final files = CrudScope.of(context).files!;
    final result = await source.exportFile(widget.page, format, _list!.query);
    if (result.ok) {
      if (mounted) await fileScreen(context, source, () => files.save(result.value!));
    } else if (mounted) {
      showProblem(context, result.problem);
    }
  }

  /// What a source offers next to the rows: deleted rows, history and files.
  List<PopupMenuEntry<VoidCallback>> _more(CrudSource source, PageSchema schema) {
    final t = source.text, allowed = schema.permissions;
    PopupMenuItem<VoidCallback> item(String text, VoidCallback run) => PopupMenuItem(value: run, child: Text(text));
    return [
      if (allowed.restore || allowed.purge)
        item(t('Deleted items'), () => _open(CrudDeleted(schema: schema, fixed: widget.fixed)))
      else if (source.history && allowed.create)
        item(t('Deleted items'), () => _open(CrudHistory(schema: schema))),
      if (source.fileFormats.isNotEmpty && CrudScope.of(context).files != null) ...[
        for (final format in source.fileFormats) item('${t('Export')}: ${t(format == 'csv' ? 'CSV' : 'Excel')}', () => _export(source, format)),
        if (allowed.create) item(t('Import'), () => _open(CrudImport(schema: schema, fixed: widget.fixed))),
      ],
    ];
  }

  Future<void> _search() async {
    final list = _list!;
    final values = await showCrudSearch(context, list.schema!, list.filters, hidden: widget.fixed.keys.toSet());
    if (values != null) await list.search(values);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _list!, builder: (context, _) => _page(context, _list!));

  Widget _page(BuildContext context, CrudListController list) {
    final schema = list.schema;
    final t = list.source.text;
    final sortable = schema?.columns.where((c) => c.sortable).toList() ?? const [];
    final more = schema != null ? _more(list.source, schema) : const <PopupMenuEntry<VoidCallback>>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(schema?.title ?? widget.title ?? ''),
        actions: [
          if (schema != null && schema.search.any((s) => !widget.fixed.containsKey(s.name)))
            IconButton(
              tooltip: t('Search'),
              onPressed: _search,
              icon: Badge(isLabelVisible: list.filters.isNotEmpty, label: Text('${list.filters.length}'), child: const Icon(Icons.search)),
            ),
          if (sortable.isNotEmpty)
            PopupMenuButton<ColumnSchema>(
              icon: const Icon(Icons.sort),
              tooltip: t('Sort'),
              // Choosing the same column again turns the order around.
              onSelected: (c) => list.sortBy(SortSchema(c.name, descending: list.sort?.name == c.name && !list.sort!.descending)),
              itemBuilder: (_) => [
                for (final column in sortable)
                  PopupMenuItem(
                    value: column,
                    child: Row(
                      spacing: 8,
                      children: [
                        Text(column.title),
                        if (list.sort?.name == column.name) Icon(list.sort!.descending ? Icons.arrow_downward : Icons.arrow_upward, size: 18),
                      ],
                    ),
                  ),
              ],
            ),
          if (more.isNotEmpty) PopupMenuButton<VoidCallback>(tooltip: t('More'), onSelected: (run) => run(), itemBuilder: (_) => more),
        ],
      ),
      floatingActionButton: schema != null && schema.permissions.create
          ? FloatingActionButton(tooltip: '${t('New')} ${schema.itemTitle}', onPressed: () => _edit(null), child: const Icon(Icons.add))
          : null,
      body: _body(context, list),
    );
  }

  Widget _body(BuildContext context, CrudListController list) {
    final failure = list.failure;
    if (list.rows.isEmpty) {
      if (failure != null) return CrudMessage.failure(failure, list.source, list.retry);
      if (list.schema == null || list.loading) return const Center(child: CircularProgressIndicator());
      return CrudMessage(
        list.source.text('Nothing here'),
        action: list.filters.isEmpty ? null : list.source.text('Clear'),
        onAction: () => list.search(const {}),
      );
    }
    return RefreshIndicator(
      onRefresh: list.refresh,
      // Only the rows on screen are built, however long the list is.
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 88), // the add button doesn't cover the last row
        itemCount: list.rows.length + 1,
        itemBuilder: (context, index) {
          if (index < list.rows.length) return _row(context, list, list.rows[index]);
          return _end(context, list);
        },
      ),
    );
  }

  /// Below the last row: asks for more rows when it comes into view, or says what went wrong.
  Widget _end(BuildContext context, CrudListController list) {
    if (list.failure case final failure?) {
      return ListTile(
        title: Text(failure.problem, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        trailing: TextButton(onPressed: list.retry, child: Text(list.source.text('Try again'))),
      );
    }
    if (!list.hasMore) return const SizedBox.shrink();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) list.loadMore();
    });
    return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
  }

  /// The page's own `@RowAction`s. One without a handler or a link that can open isn't shown.
  List<(String, VoidCallback)> _actions(CrudListController list, CrudRow row) {
    final schema = list.schema!, scope = CrudScope.of(context), id = list.idOf(row);
    final result = <(String, VoidCallback)>[];
    for (final action in schema.rowActions.where((a) => a.isCustom && a.enabledFor(row, list.source.find(schema.page)))) {
      final label = action.label ?? action.id;
      if (list.source is ApiSource && schema.page == 'crud-roles' && action.id == 'permissions') {
        result.add((label, () => _open(CrudPermissions(role: id, title: '${row['name'] ?? id}'))));
      } else if (scope.actions['${schema.page}.${action.id}'] case final run?) {
        result.add((label, () async {
          if (await run(context, {...row}) && mounted) await list.reloadRow(id);
        }));
      } else if (action.link(row) case final link?) {
        final path = link.pathSegments.where((s) => s.isNotEmpty).toList();
        if (!link.hasScheme && !link.hasAuthority && path.length == 1) {
          final filters = {for (final e in link.queryParameters.entries) if (e.key.startsWith('f.')) e.key.substring(2): e.value};
          result.add((label, () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CrudPageView(path.single, title: label, filters: filters)))));
        } else if (scope.onLink case final open?) {
          result.add((label, () => open(context, link)));
        }
      }
    }
    return result;
  }

  Widget _row(BuildContext context, CrudListController list, CrudRow row) {
    final schema = list.schema!;
    final id = list.idOf(row);
    bool can(String action, bool allowed) => allowed && schema.rowActions.any((a) => a.id == action && a.enabledFor(row, list.source.find(schema.page)));
    final canDelete = can('delete', schema.permissions.delete);
    final tile = CrudRowTile(
      schema: schema,
      row: row,
      onEdit: can('edit', schema.permissions.update) ? () => _edit(id) : null,
      onDelete: canDelete ? () => _confirmDelete(id) : null,
      more: [
        ..._actions(list, row),
        if (list.source.history) (list.source.text('History'), () => _open(CrudHistory(schema: schema, id: id))),
      ],
      onChild: (child) => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => CrudPageView(child.page, title: child.title, fixed: {child.field: id}),
      )),
    );
    if (!canDelete) return KeyedSubtree(key: ValueKey(id), child: tile);
    return Dismissible(
      key: ValueKey(id),
      direction: DismissDirection.endToStart,
      // The controller takes the row out itself, so the swipe always springs back.
      confirmDismiss: (_) async {
        await _confirmDelete(id);
        return false;
      },
      background: ColoredBox(
        color: Theme.of(context).colorScheme.errorContainer,
        child: const Align(alignment: AlignmentDirectional.centerEnd, child: Padding(padding: EdgeInsets.all(24), child: Icon(Icons.delete_outline))),
      ),
      child: tile,
    );
  }
}
