import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/crud_source.dart';
import '../../schema/page_schema.dart';
import '../crud_message.dart';
import '../crud_scope.dart';
import 'crud_input.dart';

/// A row of another page. Loads one label for the current value and 30 matches while searching, never the whole table.
class LookupInput extends StatefulWidget {
  const LookupInput(this.input, {super.key});

  final CrudInput input;

  @override
  State<LookupInput> createState() => _LookupInputState();
}

class _LookupInputState extends State<LookupInput> {
  LookupItem? _chosen;

  String get _value => widget.input.value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _label();
  }

  @override
  void didUpdateWidget(LookupInput old) {
    super.didUpdateWidget(old);
    if (_value != old.input.value) _label();
  }

  Future<void> _label() async {
    if (_value.isEmpty || _chosen?.value == _value) return;
    final asked = _value;
    final result = await CrudScope.of(context).source.lookup(widget.input.field.lookupPage!, ids: [asked], take: 1);
    if (mounted && asked == _value) setState(() => _chosen = result.value?.firstOrNull);
  }

  Future<void> _choose() async {
    final item = await showModalBottomSheet<LookupItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: _LookupList(source: CrudScope.of(context).source, page: widget.input.field.lookupPage!),
      ),
    );
    if (item == null || !mounted) return;
    setState(() => _chosen = item);
    widget.input.onChanged(item.value);
  }

  @override
  Widget build(BuildContext context) {
    final input = widget.input;
    final clearable = _value.isNotEmpty && !input.field.required && input.enabled;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: input.enabled ? _choose : null,
        child: InputDecorator(
          isEmpty: _value.isEmpty,
          decoration: input.decoration.copyWith(
            suffixIcon: clearable
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
                    onPressed: () => input.onChanged(''),
                  )
                : const Icon(Icons.arrow_drop_down),
          ),
          child: Text(_value.isEmpty ? '' : (_chosen?.value == _value ? _chosen!.text : _value)),
        ),
      ),
    );
  }
}

class _LookupList extends StatefulWidget {
  const _LookupList({required this.source, required this.page});

  final CrudSource source;
  final String page;

  @override
  State<_LookupList> createState() => _LookupListState();
}

class _LookupListState extends State<_LookupList> {
  CrudResult<List<LookupItem>>? _result;
  Timer? _typing;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final asked = _search;
    final result = await widget.source.lookup(widget.page, search: asked);
    if (mounted && asked == _search) setState(() => _result = result);
  }

  void _typed(String text) {
    _search = text;
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 300), _load);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              autofocus: true,
              onChanged: _typed,
              decoration: InputDecoration(labelText: widget.source.text('Search'), prefixIcon: const Icon(Icons.search)),
            ),
          ),
          Expanded(
            child: switch (result) {
              null => const Center(child: CircularProgressIndicator()),
              CrudResult(ok: false) => CrudMessage.failure(result, widget.source, _load),
              CrudResult(value: []) => CrudMessage(widget.source.text('Nothing here')),
              _ => ListView.builder(
                  itemCount: result.value!.length,
                  itemBuilder: (context, i) => ListTile(title: Text(result.value![i].text), onTap: () => Navigator.pop(context, result.value![i])),
                ),
            },
          ),
        ],
      ),
    );
  }
}
