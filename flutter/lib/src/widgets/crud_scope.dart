import 'package:flutter/widgets.dart';

import '../data/crud_files.dart';
import '../data/crud_source.dart';
import '../format/crud_format.dart';
import '../schema/page_schema.dart';

/// Replaces one input: `{'customers.color': (context, field, value, onChanged) => ColorInput(...)}`.
typedef FieldBuilder = Widget Function(BuildContext context, FieldSchema field, String value, ValueChanged<String> onChanged);

/// Replaces what a page's row shows: `{'customers': (context, schema, row) => CustomerTile(row)}`.
typedef RowBuilder = Widget Function(BuildContext context, PageSchema schema, CrudRow row);

/// What every page reads: where rows come from and how they look. `CrudApp` adds one; add your own to use
/// `CrudPageView` inside an existing app.
class CrudScope extends InheritedWidget {
  const CrudScope({
    super.key,
    required this.source,
    this.pageSize = 25,
    this.fields = const {},
    this.rows = const {},
    this.toZone,
    this.files,
    required super.child,
  });

  final CrudSource source;
  final int pageSize;

  /// Your own inputs, by `page.field`.
  final Map<String, FieldBuilder> fields;

  /// Your own rows, by page.
  final Map<String, RowBuilder> rows;

  /// The zone to show UTC times in. Default: the phone's.
  final ToZone? toZone;

  /// Chooses and saves files, for import and export.
  final CrudFiles? files;

  static CrudScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CrudScope>()!;

  @override
  bool updateShouldNotify(CrudScope old) => source != old.source || rows != old.rows || fields != old.fields || toZone != old.toZone;
}
