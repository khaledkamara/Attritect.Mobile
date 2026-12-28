import 'package:flutter/material.dart';

import '../format/crud_format.dart';
import '../schema/page_schema.dart';
import 'crud_scope.dart';

/// One row: the first column as its title, the others as `label: value` below it.
class CrudRowTile extends StatelessWidget {
  const CrudRowTile({super.key, required this.schema, required this.row, required this.onChild, this.onEdit, this.onDelete, this.more = const {}});

  final PageSchema schema;
  final CrudRow row;
  final VoidCallback? onEdit, onDelete;
  final ValueChanged<ChildSchema> onChild;

  /// More menu items: a text's key and what it does.
  final Map<String, VoidCallback> more;

  @override
  Widget build(BuildContext context) {
    final scope = CrudScope.of(context);
    final t = scope.source.text;
    final custom = scope.rows[schema.page];
    String show(ColumnSchema column) => display(row[column.name], column, schema, toZone: scope.toZone);

    final details = [
      for (final column in schema.columns.skip(1))
        if (show(column) case final text when text.isNotEmpty) '${column.title}: $text',
    ];
    final menu = <PopupMenuEntry<VoidCallback>>[
      for (final child in schema.children) PopupMenuItem(value: () => onChild(child), child: Text(child.title)),
      if (onEdit != null) PopupMenuItem(value: onEdit, child: Text(t('Edit'))),
      for (final item in more.entries) PopupMenuItem(value: item.value, child: Text(t(item.key))),
      if (onDelete != null) PopupMenuItem(value: onDelete, child: Text(t('Delete'))),
    ];
    return ListTile(
      title: custom?.call(context, schema, row) ?? Text(schema.columns.isEmpty ? '${row[schema.key]}' : show(schema.columns.first)),
      subtitle: custom != null || details.isEmpty ? null : Text(details.join('\n')),
      onTap: onEdit,
      trailing: menu.isEmpty ? null : PopupMenuButton<VoidCallback>(tooltip: t('More'), onSelected: (run) => run(), itemBuilder: (_) => menu),
    );
  }
}
