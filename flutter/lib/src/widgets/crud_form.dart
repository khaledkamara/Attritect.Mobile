import 'package:flutter/material.dart';

import '../data/crud_source.dart';
import '../data/validation.dart';
import '../schema/page_schema.dart';
import 'crud_confirm.dart';
import 'crud_message.dart';
import 'crud_scope.dart';
import 'fields/crud_input.dart';

/// Adds or changes one row. Closes with true when something was saved.
class CrudForm extends StatefulWidget {
  const CrudForm({super.key, required this.schema, this.id, this.fixed = const {}});

  final PageSchema schema;

  /// The row to change, or null to add one.
  final String? id;

  /// Values that can't be changed here, such as the parent.
  final Map<String, String> fixed;

  @override
  State<CrudForm> createState() => _CrudFormState();
}

class _CrudFormState extends State<CrudForm> {
  final _values = <String, String>{};
  final _errors = <String, String>{};
  final _keys = <String, GlobalKey>{};
  CrudRow? _newRow;
  CrudResult<Object?>? _failure;
  String? _message;
  bool _loading = true, _saving = false, _changed = false;

  CrudSource get _source => CrudScope.of(context).source;
  List<FieldSchema> get _fields => widget.schema.fields;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    CrudRow row = {for (final f in _fields) f.name: f.initial ?? _start(f)};
    if (widget.id case final id?) {
      final result = await _source.get(widget.schema.page, id);
      if (!mounted) return;
      if (!result.ok) return setState(() => _failure = result);
      row = result.value!;
    }
    setState(() {
      for (final field in _fields) {
        _values[field.name] = widget.fixed[field.name] ?? field.toInput(row[field.name]);
      }
      _loading = false;
      _failure = null;
    });
  }

  Object? _start(FieldSchema field) => startValue(field, _newRow ??= _source.find(widget.schema.page)?.newRow?.call() ?? const {});

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final body = {for (final f in _fields) if (!f.readOnly) f.name: f.toJson(_values[f.name] ?? '')};
    final broken = validateRow(widget.schema, body);
    if (broken.isNotEmpty) return _show(broken, null);

    setState(() => _saving = true);
    final result = await _source.save(widget.schema.page, widget.id, body);
    if (!mounted) return;
    if (result.ok) return Navigator.pop(context, true);
    _show(result.errors, result.message);
  }

  /// Puts each message under its field, the rest on top, and scrolls to the first.
  void _show(Map<String, List<String>> errors, String? message) {
    final names = {for (final f in _fields) f.name.toLowerCase(): f.name};
    final other = <String>[];
    setState(() {
      _saving = false;
      _errors.clear();
      errors.forEach((name, messages) {
        final field = names[name.toLowerCase()];
        field == null ? other.addAll(messages) : _errors[field] = messages.join('\n');
      });
      _message = other.isNotEmpty ? other.join('\n') : (errors.isEmpty ? message ?? _source.text('Problem') : null);
    });
    final first = _fields.where((f) => _errors.containsKey(f.name)).firstOrNull;
    final target = first == null ? null : _keys[first.name]?.currentContext;
    if (target != null) Scrollable.ensureVisible(target, alignment: 0.1, duration: const Duration(milliseconds: 200));
  }

  Future<void> _confirmClose() async {
    if (_saving) return; // the answer closes the form, so the list shows what was saved
    final t = _source.text;
    if (await confirm(context, t('Unsaved changes'), yes: t('Discard'), no: t('Keep editing')) && mounted) Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) {
    final t = _source.text;
    return PopScope<bool>(
      canPop: !_changed && !_saving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _confirmClose();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('${t(widget.id == null ? 'New' : 'Edit')}: ${widget.schema.itemTitle}'),
          bottom: _saving ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator()) : null,
          actions: [
            if (!_loading)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: TextButton(onPressed: _saving ? null : _save, child: Text(t('Save'))),
              ),
          ],
        ),
        body: _failure != null
            ? CrudMessage.failure(_failure!, _source, _load)
            : _loading
                ? const Center(child: CircularProgressIndicator())
                : _form(context),
      ),
    );
  }

  Widget _form(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (_message != null)
              Semantics(liveRegion: true, child: Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
            for (final field in _fields)
              CrudInput(
                key: _keys[field.name] ??= GlobalKey(),
                schema: widget.schema,
                field: field,
                value: _values[field.name] ?? '',
                error: _errors[field.name],
                enabled: !field.readOnly && !widget.fixed.containsKey(field.name),
                onChanged: (value) => setState(() {
                  _values[field.name] = value;
                  _errors.remove(field.name);
                  _changed = true;
                }),
              ),
          ],
        ),
      );
}
