import 'package:flutter/material.dart';

import '../data/crud_source.dart';
import '../data/local_source.dart';
import '../format/crud_format.dart';
import '../schema/page_schema.dart';
import 'crud_confirm.dart';
import 'crud_message.dart';
import 'crud_scope.dart';

/// Who changed a row, when and what, with a button to bring an earlier version back. Without an [id]: the rows deleted
/// lately. Closes with true when something was brought back.
class CrudHistory extends StatefulWidget {
  const CrudHistory({super.key, required this.schema, this.id});

  final PageSchema schema;
  final String? id;

  @override
  State<CrudHistory> createState() => _CrudHistoryState();
}

class _CrudHistoryState extends State<CrudHistory> {
  CrudResult<List<CrudRow>>? _entries;
  final _names = <String, Map<String, String>>{}; // the text of each looked-up value, by field

  CrudSource get _source => CrudScope.of(context).source;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entries == null) _load();
  }

  Future<void> _load() async {
    final api = _source, page = widget.schema.page;
    final result = await api.changes(page, widget.id);
    await Future.wait([
      for (final field in widget.schema.fields.where((f) => f.lookupPage != null))
        () async {
          final ids = {
            for (final entry in result.value ?? const <CrudRow>[]) ...[
              asText((entry['values'] as Map?)?[field.name]),
              for (final change in _changes(entry).where((c) => c['field'] == field.name)) ...[asText(change['old']), asText(change['new'])],
            ],
          }..remove('');
          if (ids.isEmpty) return;
          final found = await api.lookup(field.lookupPage!, ids: ids.toList(), take: ids.length);
          _names[field.name] = {for (final item in found.value ?? const <LookupItem>[]) item.value: item.text};
        }(),
    ]);
    if (mounted) setState(() => _entries = result);
  }

  static List<CrudRow> _changes(CrudRow entry) => (entry['changes'] as List? ?? const []).cast<CrudRow>();

  FieldSchema? _field(String name) => widget.schema.fields.where((f) => f.name == name).firstOrNull;

  String _show(String name, Object? value) {
    if (value == null) return '—';
    if (_names[name]?[asText(value)] case final text?) return text;
    if (value == false) return '✗';
    final field = _field(name);
    final column = ColumnSchema(name: name, title: '', type: field?.type ?? 'string', choices: field?.choices);
    return display(value, column, widget.schema, toZone: CrudScope.of(context).toZone);
  }

  /// From old to new in the reading direction. The invisible marks keep a value in the other direction from turning it around.
  String _change(String old, String now) => widget.schema.rtl ? '\u2068$old\u2069 ← \u2068$now\u2069' : '$old → $now';

  Future<void> _restore(CrudRow entry) async {
    final t = _source.text;
    if (!await confirm(context, t('Restore?'), yes: t('Restore'), no: t('Cancel'))) return;
    final result = await _source.restoreChange(widget.schema.page, asText(entry['rowId']), entry['id'] as Object);
    if (!mounted) return;
    result.ok ? Navigator.pop(context, true) : showProblem(context, result.problem);
  }

  @override
  Widget build(BuildContext context) {
    final t = _source.text, entries = _entries;
    return Scaffold(
      appBar: AppBar(title: Text('${t(widget.id == null ? 'Deleted items' : 'History')} · ${widget.schema.title}')),
      body: switch (entries) {
        null => const Center(child: CircularProgressIndicator()),
        CrudResult(ok: false) => CrudMessage.failure(entries, _source, _load),
        CrudResult(value: []) => CrudMessage(t('No history yet.')),
        _ => ListView.separated(
            itemCount: entries.value!.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) => _entry(entries.value![index], index),
          ),
      },
    );
  }

  Widget _entry(CrudRow entry, int index) {
    final t = _source.text, schema = widget.schema, action = asText(entry['action']);
    final who = [asText(entry['userName']), asText(entry['userId']), if (_source is! LocalSource) t('System')].where((text) => text.isNotEmpty).firstOrNull;
    final when = display(entry['at'], const ColumnSchema(name: 'at', title: '', type: 'dateTime'), schema, toZone: CrudScope.of(context).toZone);
    final current = widget.id != null && index == 0 && action != 'delete';
    final allowed = widget.id == null ? action == 'delete' && schema.permissions.create : action != 'delete' && schema.permissions.update;
    final lines = action == 'update'
        ? [for (final c in _changes(entry)) (c['field'] as String, _change(_show(c['field'], c['old']), _show(c['field'], c['new'])))]
        : [for (final e in (entry['values'] as CrudRow? ?? const {}).entries) (e.key, _show(e.key, e.value))];
    return ListTile(
      title: Text(who == null ? t(action) : '${t(action)} · $who'),
      subtitle: Text([when, for (final (name, text) in lines) '${_field(name)?.label ?? name}: $text'].join('\n')),
      trailing: current
          ? Text(t('Current'))
          : allowed
              ? IconButton(icon: const Icon(Icons.restore), tooltip: t('Restore'), onPressed: () => _restore(entry))
              : null,
    );
  }
}
