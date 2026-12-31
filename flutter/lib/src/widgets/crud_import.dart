import 'package:flutter/material.dart';

import '../data/crud_files.dart';
import '../data/crud_source.dart';
import '../schema/page_schema.dart';
import 'crud_confirm.dart';
import 'crud_scope.dart';

/// Adds the rows of an Excel or CSV file: choose it, check it (nothing is kept), then import. Closes with true when rows
/// were imported.
class CrudImport extends StatefulWidget {
  const CrudImport({super.key, required this.schema, this.fixed = const {}});

  final PageSchema schema;
  final Map<String, String> fixed;

  @override
  State<CrudImport> createState() => _CrudImportState();
}

class _CrudImportState extends State<CrudImport> {
  CrudFile? _file;
  CrudRow? _report;
  String _match = '';
  bool _validRows = false, _busy = false, _done = false;

  CrudSource get _source => CrudScope.of(context).source;
  CrudFiles get _files => CrudScope.of(context).files!;
  String _t(String key) => _source.text(key);
  int _number(String name) => (_report?[name] as num?)?.toInt() ?? 0;
  List<Object?> _list(String name) => _report?[name] as List? ?? const [];

  /// Only after a check of this file with these choices, and with something to import.
  bool get _ready => _report?['dryRun'] == true && (_number('failed') == 0 || (_validRows && _number('created') + _number('updated') > 0));

  Future<void> _template(String format, {bool children = false}) async {
    final result = await _source.importTemplate(widget.schema.page, format, children: children);
    if (result.ok) {
      if (mounted) await fileScreen(context, _source, () => _files.save(result.value!));
    } else if (mounted) {
      showProblem(context, result.problem);
    }
  }

  Future<void> _pick() async {
    final file = await fileScreen(context, _source, _files.pick);
    if (file != null && mounted) _choose(() => _file = file);
  }

  /// Any other choice needs a new check.
  void _choose(VoidCallback change) => setState(() {
        change();
        _report = null;
      });

  Future<void> _run({required bool dryRun}) async {
    setState(() => _busy = true);
    final result = await _source.importFile(widget.schema.page, _file!,
        dryRun: dryRun, fixed: widget.fixed, validRows: _validRows, match: _match.isEmpty ? null : _match);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _report = result.value;
      _done = _done || result.value?['imported'] == true;
    });
    if (!result.ok) showProblem(context, result.problem);
  }

  @override
  Widget build(BuildContext context) {
    final schema = widget.schema, excel = _source.fileFormats.contains('xlsx');
    final unique = [
      if (schema.permissions.update) ...[
        for (final f in schema.fields) if (f.unique && !f.readOnly) (f.name, f.label),
        (schema.key, schema.columns.where((c) => c.name == schema.key).firstOrNull?.title ?? _t('ID')),
      ],
    ];
    InputDecoration label(String key) => InputDecoration(labelText: _t(key), border: const OutlineInputBorder());
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) Navigator.pop(context, _done);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${_t('Import')} · ${schema.title}'),
          bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator()) : null,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final widget in [
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(_t('Download template')),
                  if (excel) TextButton(onPressed: () => _template('xlsx'), child: Text(_t('Excel'))),
                  TextButton(onPressed: () => _template('csv'), child: Text(_t('CSV'))),
                  if (excel && schema.children.isNotEmpty && this.widget.fixed.isEmpty)
                    TextButton(onPressed: () => _template('xlsx', children: true), child: Text(_t('Excel with child pages'))),
                ],
              ),
              OutlinedButton.icon(onPressed: _busy ? null : _pick, icon: const Icon(Icons.attach_file), label: Text(_file?.name ?? _t('Choose a file'))),
              if (unique.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: _match,
                  isExpanded: true,
                  decoration: label('Existing rows'),
                  items: [
                    DropdownMenuItem(value: '', child: Text(_t('Add every row as new'))),
                    for (final (name, text) in unique) DropdownMenuItem(value: name, child: Text('${_t('Update rows with the same')} $text')),
                  ],
                  onChanged: _busy ? null : (value) => _choose(() => _match = value ?? ''),
                ),
              DropdownButtonFormField<bool>(
                initialValue: _validRows,
                isExpanded: true,
                decoration: label('If a row has a problem'),
                items: [
                  DropdownMenuItem(value: false, child: Text(_t('Import nothing'))),
                  DropdownMenuItem(value: true, child: Text(_t('Import the other rows'))),
                ],
                onChanged: _busy ? null : (value) => _choose(() => _validRows = value ?? false),
              ),
              if (_report != null) ..._result(context),
              Row(
                spacing: 8,
                children: [
                  FilledButton.tonal(onPressed: _file == null || _busy ? null : () => _run(dryRun: true), child: Text(_t('Check'))),
                  FilledButton(onPressed: _ready && !_busy ? () => _run(dryRun: false) : null, child: Text(_t('Import'))),
                ],
              ),
            ])
              Padding(padding: const EdgeInsets.only(bottom: 16), child: widget),
          ],
        ),
      ),
    );
  }

  List<Widget> _result(BuildContext context) {
    final failed = _number('failed'), imported = _report!['imported'] == true;
    final red = TextStyle(color: Theme.of(context).colorScheme.error);
    final names = {for (final f in widget.schema.fields) f.name: f.label};
    return [
      Semantics(
        liveRegion: true,
        child: Text([
          if (failed == 0) '✓ ${_t(imported ? 'Imported' : 'No problems found.')}',
          '${_t('Rows')}: ${_number('rows')}',
          '${_t('New')}: ${_number('created')}',
          if (_match.isNotEmpty) '${_t('Updated')}: ${_number('updated')}',
          if (failed > 0) '${_t('With problems')}: $failed',
        ].join(' · ')),
      ),
      for (final (key, style) in [('unknownColumns', null), ('ignoredSheets', null), ('missingColumns', red)])
        if (_list(key).isNotEmpty) Text('${_t(_titles[key]!)}: ${_list(key).join(', ')}', style: style),
      for (final error in _list('errors').cast<CrudRow>().take(100))
        Text(
          [
            if (error['sheet'] != null) error['sheet'],
            if (error['row'] case final num row when row > 0) '${_t('Row')} $row',
            if (error['field'] case final String field) names[field] ?? field,
            error['message'],
          ].join(' · '),
          style: red,
        ),
    ];
  }

  static const _titles = {'unknownColumns': 'Ignored columns', 'ignoredSheets': 'Ignored sheets', 'missingColumns': 'Missing columns'};
}
