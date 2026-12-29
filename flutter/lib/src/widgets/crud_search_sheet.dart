import 'package:flutter/material.dart';

import '../schema/page_schema.dart';
import 'crud_scope.dart';
import 'fields/crud_input.dart';

/// The search inputs in a bottom sheet. Gives the filters to use, an empty map to clear, or null when closed.
Future<Map<String, String>?> showCrudSearch(BuildContext context, PageSchema schema, Map<String, String> filters, {Set<String> hidden = const {}}) =>
    showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SearchSheet(schema, {...filters}, hidden),
    );

class _SearchSheet extends StatefulWidget {
  const _SearchSheet(this.schema, this.values, this.hidden);

  final PageSchema schema;
  final Map<String, String> values;
  final Set<String> hidden;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  /// A link to another page is searched with the form's own list of rows, not by typing a number.
  FieldSchema? _linked(SearchSchema search) {
    final field = widget.schema.fields.where((f) => f.name == search.name && f.lookupPage != null).firstOrNull;
    return field == null || search.op != 'eq'
        ? null
        : FieldSchema(name: search.name, label: search.label, type: search.type, lookupPage: field.lookupPage, choices: field.choices);
  }

  @override
  Widget build(BuildContext context) {
    final t = CrudScope.of(context).source.text;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          for (final search in widget.schema.search.where((s) => !widget.hidden.contains(s.name)))
            for (final input in search.inputs)
              CrudInput(
                schema: widget.schema,
                field: _linked(search) ?? input,
                value: widget.values[input.name] ?? '',
                onChanged: (value) => setState(() => widget.values[input.name] = value),
              ),
          Row(
            spacing: 12,
            children: [
              Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context, <String, String>{}), child: Text(t('Clear')))),
              Expanded(child: FilledButton(onPressed: () => Navigator.pop(context, widget.values), child: Text(t('Search')))),
            ],
          ),
        ],
      ),
    );
  }
}
