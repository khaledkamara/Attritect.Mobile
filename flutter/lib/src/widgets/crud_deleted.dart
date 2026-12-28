import 'package:flutter/material.dart';

import '../data/api_source.dart';
import '../data/crud_source.dart';
import '../format/crud_format.dart';
import '../schema/page_schema.dart';
import 'crud_confirm.dart';
import 'crud_list_controller.dart';
import 'crud_message.dart';
import 'crud_scope.dart';

/// Soft-deleted rows of a page: bring them back, or delete them for good. Closes with true when something changed.
class CrudDeleted extends StatefulWidget {
  const CrudDeleted({super.key, required this.schema, this.fixed = const {}});

  final PageSchema schema;
  final Map<String, String> fixed;

  @override
  State<CrudDeleted> createState() => _CrudDeletedState();
}

class _CrudDeletedState extends State<CrudDeleted> {
  CrudListController? _list;
  bool _changed = false;

  ApiSource get _api => CrudScope.of(context).source as ApiSource;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final api = _api;
    _list ??= CrudListController(api, widget.schema.page, fixed: widget.fixed, fetch: api.deleted, remove: api.purge)..open();
  }

  @override
  void dispose() {
    _list?.dispose();
    super.dispose();
  }

  Future<void> _run(String id, String question, String yes, Future<CrudResult<void>> Function() action) async {
    final t = _api.text;
    if (!await confirm(context, t(question), yes: t(yes), no: t('Cancel'))) return;
    final result = await action();
    if (result.ok) _changed = true;
    if (!result.ok && mounted) showProblem(context, result.problem);
  }

  @override
  Widget build(BuildContext context) {
    final t = _api.text, schema = widget.schema, allowed = schema.permissions;
    final toZone = CrudScope.of(context).toZone;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('${t('Deleted items')} · ${schema.title}')),
        body: ListenableBuilder(
          listenable: _list!,
          builder: (context, _) {
            final list = _list!;
            if (list.rows.isEmpty) {
              if (list.failure case final failure?) return CrudMessage.failure(failure, _api, list.open);
              return list.schema == null || list.loading
                  ? const Center(child: CircularProgressIndicator())
                  : CrudMessage(t('No deleted items.'));
            }
            return ListView.builder(
              itemCount: list.rows.length + 1,
              itemBuilder: (context, index) {
                if (index == list.rows.length) {
                  return list.hasMore ? TextButton(onPressed: list.loadMore, child: Text(t('Load more'))) : const SizedBox.shrink();
                }
                final row = list.rows[index], id = list.idOf(row);
                final texts = [
                  for (final c in schema.columns)
                    if (display(row[c.name], c, schema, toZone: toZone) case final text when text.isNotEmpty) text,
                ];
                return ListTile(
                  title: Text(texts.firstOrNull ?? id),
                  subtitle: texts.length < 2 ? null : Text(texts.skip(1).join(' · ')),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (allowed.restore)
                        IconButton(
                          icon: const Icon(Icons.restore),
                          tooltip: t('Restore'),
                          onPressed: () => _run(id, 'Restore row?', 'Restore', () => list.take(id, _api.restoreDeleted)),
                        ),
                      if (allowed.purge)
                        IconButton(
                          icon: const Icon(Icons.delete_forever),
                          tooltip: t('Delete permanently'),
                          onPressed: () => _run(id, 'Delete permanently?', 'Delete permanently', () => list.delete(id)),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
