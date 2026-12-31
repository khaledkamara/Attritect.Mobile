/// The description a page is drawn from. It comes from the attributes: written by `attritect_generator` for Dart classes,
/// or sent by an Attritect API (`GET api/crud/{page}/schema`) for pages declared on the server.
library;

typedef Json = Map<String, dynamic>;

/// One row: property names and JSON values.
typedef CrudRow = Map<String, dynamic>;

List<T> _list<T>(Object? json, T Function(Json) read) => [for (final item in json as List? ?? const []) read(item as Json)];

List<LookupItem>? _choices(Object? json) => json == null ? null : _list(json, LookupItem.fromJson);

/// One option of a drop-down. [value] is kept as text; [FieldSchema.toJson] turns numbers back when saving.
class LookupItem {
  const LookupItem(this.value, this.text);
  LookupItem.fromJson(Json json) : this('${json['value']}', '${json['text']}');

  final String value, text;
}

class PermissionsSchema {
  const PermissionsSchema({this.create = true, this.update = true, this.delete = true, this.restore = false, this.purge = false});
  const PermissionsSchema.readOnly() : this(create: false, update: false, delete: false);
  PermissionsSchema.fromJson(Json json)
      : this(
          create: json['create'] == true,
          update: json['update'] == true,
          delete: json['delete'] == true,
          restore: json['restore'] == true,
          purge: json['purge'] == true,
        );

  final bool create, update, delete;

  /// Bringing soft-deleted rows back, and removing them for good. Sources on the phone keep deleted rows when [restore] is true.
  final bool restore, purge;
}

class ColumnSchema {
  const ColumnSchema({required this.name, required this.title, this.type = 'string', this.sortable = false, this.format, this.choices});
  ColumnSchema.fromJson(Json json)
      : this(
          name: json['name'],
          title: json['title'],
          type: json['type'],
          sortable: json['sortable'] == true,
          format: json['format'],
          choices: _choices(json['choices']),
        );

  final String name, title, type;
  final bool sortable;
  final String? format;
  final List<LookupItem>? choices;
}

/// A form field with its rules. Search inputs use it too: see [SearchSchema.inputs].
class FieldSchema {
  const FieldSchema({
    required this.name,
    required this.label,
    this.input = 'text',
    this.type = 'string',
    this.required = false,
    this.readOnly = false,
    this.unique = false,
    this.minLength,
    this.maxLength,
    this.min,
    this.max,
    this.pattern,
    this.placeholder,
    this.lookupPage,
    this.choices,
    this.initial,
  });

  factory FieldSchema.fromJson(Json json) {
    final lookup = json['lookup'] as Json?;
    return FieldSchema(
      name: json['name'],
      label: json['label'],
      input: json['input'],
      type: json['type'],
      required: json['required'] == true,
      readOnly: json['readOnly'] == true,
      unique: json['unique'] == true,
      maxLength: json['maxLength'],
      placeholder: json['placeholder'],
      // The server's pattern is a .NET one, which Dart may read differently: the server checks it.
      lookupPage: lookup?['page'],
      choices: _choices(json['choices'] ?? lookup?['options']), // a preloaded lookup works like an enum
      initial: json['default'],
    );
  }

  final String name, label, input, type;
  final bool required, readOnly, unique;
  final int? minLength, maxLength;
  final num? min, max;
  final String? pattern, placeholder, lookupPage;
  final List<LookupItem>? choices;

  /// The value a new row starts with, when the server gives one.
  final Object? initial;

  bool get isDate => input == 'date' || input == 'dateTime';
  bool get withTime => input == 'dateTime';

  /// A row value as the text an input holds.
  String toInput(Object? value) {
    if (value == null) return '';
    final text = '$value';
    final length = input == 'date' ? 10 : input == 'dateTime' ? 16 : 0;
    if (length == 0) return text;
    return text.length >= length ? text.substring(0, length) : '';
  }

  /// The text of an input as the JSON value to save.
  Object? toJson(String text) {
    if (text.isEmpty) return type == 'string' ? text : null;
    return switch (type) {
      'integer' || 'enum' => int.tryParse(text) ?? text,
      'number' => switch (num.tryParse(text)) { final n? when n.isFinite => n, _ => text },
      'boolean' => text == 'true',
      _ => text,
    };
  }
}

class SearchSchema {
  const SearchSchema({required this.name, required this.label, this.op = 'eq', this.input = 'text', this.type = 'string', this.choices});
  SearchSchema.fromJson(Json json)
      : this(
          name: json['name'],
          label: json['label'],
          op: json['op'],
          input: json['input'],
          type: json['type'],
          choices: _choices(json['choices']),
        );

  final String name, label, op, input, type;
  final List<LookupItem>? choices;

  /// The inputs to show: one, or from and to for a range. True/false becomes a choice, because "any" is an answer too.
  List<FieldSchema> get inputs =>
      op == 'between' ? [_input('$name.from', '$label ≥'), _input('$name.to', '$label ≤')] : [_input(name, label)];

  FieldSchema _input(String key, String text) => FieldSchema(
        name: key,
        label: text,
        input: input == 'checkbox' ? 'select' : input,
        type: type,
        choices: type == 'boolean' ? const [LookupItem('true', '✓'), LookupItem('false', '✗')] : choices,
      );
}

class RowActionSchema {
  const RowActionSchema(this.id, {this.label, this.navigate, this.enabledBy});
  RowActionSchema.fromJson(Json json) : this(json['id'], label: json['label'], navigate: json['navigate'], enabledBy: json['enabledBy']);

  final String id;
  final String? label, navigate, enabledBy;

  /// Edit, delete and child pages have their own place in the menu.
  bool get isCustom => id != 'edit' && id != 'delete' && !id.startsWith('child:');

  /// [page] works out a getter of the Dart class, which isn't in the row.
  bool enabledFor(CrudRow row, [CrudPageDef<Object?>? page]) {
    final name = enabledBy;
    if (name == null) return true;
    return row.containsKey(name) ? row[name] == true : page?.flag(name, row) ?? true;
  }

  /// [navigate] with the row's values filled in.
  Uri? link(CrudRow row) => navigate == null
      ? null
      : Uri.tryParse(navigate!.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => Uri.encodeComponent('${row[m[1]] ?? ''}')));
}

class SortSchema {
  const SortSchema(this.name, {this.descending = false});
  SortSchema.fromJson(Json json) : this(json['name'], descending: json['dir'] == 'desc');

  final String name;
  final bool descending;
}

class ChildSchema {
  const ChildSchema({required this.page, required this.title, required this.field});
  ChildSchema.fromJson(Json json) : this(page: json['page'], title: json['title'], field: json['field']);

  final String page, title, field;
}

class PageSchema {
  const PageSchema({
    required this.page,
    required this.title,
    required this.itemTitle,
    this.group,
    this.key = 'id',
    this.culture = 'en',
    this.rtl = false,
    this.hijri = false,
    this.permissions = const PermissionsSchema(),
    this.columns = const [],
    this.search = const [],
    this.fields = const [],
    this.rowActions = const [RowActionSchema('edit'), RowActionSchema('delete')],
    this.sort,
    this.parentPage,
    this.parentField,
    this.lookupText,
    this.children = const [],
  });

  factory PageSchema.fromJson(Json json) {
    final parent = json['parent'] as Json?;
    return PageSchema(
      page: json['page'],
      title: json['title'],
      itemTitle: json['itemTitle'],
      group: json['group'],
      key: json['key'],
      culture: json['culture'] ?? 'en',
      rtl: json['direction'] == 'rtl',
      hijri: json['calendar'] == 'umAlQura',
      permissions: PermissionsSchema.fromJson(json['permissions']),
      columns: _list(json['columns'], ColumnSchema.fromJson),
      search: _list(json['search'], SearchSchema.fromJson),
      fields: _list(json['fields'], FieldSchema.fromJson),
      rowActions: _list(json['rowActions'], RowActionSchema.fromJson),
      sort: _list(json['defaultSort'], SortSchema.fromJson).firstOrNull,
      parentPage: parent?['page'],
      parentField: parent?['field'],
      children: _list(json['children'], ChildSchema.fromJson),
    );
  }

  final String page, title, itemTitle, key, culture;
  final String? group;
  final bool rtl, hijri;
  final PermissionsSchema permissions;
  final List<ColumnSchema> columns;
  final List<SearchSchema> search;
  final List<FieldSchema> fields;
  final List<RowActionSchema> rowActions;
  final SortSchema? sort;

  /// On a child page: the parent page, and the field holding the parent's id.
  final String? parentPage, parentField;

  /// The column shown when other pages look this one up (pages declared in Dart).
  final String? lookupText;
  final List<ChildSchema> children;

  /// This page in another language: every title and label goes through [text]. Arabic also turns it right to left, and
  /// `ar-SA` shows Hijri dates, as on the server.
  PageSchema localized(String culture, String Function(String) text, {PermissionsSchema? permissions}) {
    List<LookupItem>? choices(List<LookupItem>? items) => items == null ? null : [for (final i in items) LookupItem(i.value, text(i.text))];
    return PageSchema(
      page: page,
      title: text(title),
      itemTitle: text(itemTitle),
      group: group == null ? null : text(group!),
      key: key,
      culture: culture,
      rtl: culture.startsWith('ar'),
      hijri: culture == 'ar-SA',
      permissions: permissions ?? this.permissions,
      columns: [
        for (final c in columns)
          ColumnSchema(name: c.name, title: text(c.title), type: c.type, sortable: c.sortable, format: c.format, choices: choices(c.choices)),
      ],
      search: [
        for (final s in search)
          SearchSchema(name: s.name, label: text(s.label), op: s.op, input: s.input, type: s.type, choices: choices(s.choices)),
      ],
      fields: [
        for (final f in fields)
          FieldSchema(
            name: f.name, label: text(f.label), input: f.input, type: f.type, required: f.required, readOnly: f.readOnly, unique: f.unique, //
            minLength: f.minLength, maxLength: f.maxLength, min: f.min, max: f.max, pattern: f.pattern, lookupPage: f.lookupPage, //
            placeholder: f.placeholder == null ? null : text(f.placeholder!), choices: choices(f.choices), initial: f.initial,
          ),
      ],
      rowActions: [
        for (final a in rowActions)
          RowActionSchema(a.id, label: a.label == null ? null : text(a.label!), navigate: a.navigate, enabledBy: a.enabledBy),
      ],
      sort: sort,
      parentPage: parentPage,
      parentField: parentField,
      lookupText: lookupText,
      children: [for (final c in children) ChildSchema(page: c.page, title: text(c.title), field: c.field)],
    );
  }
}

/// A class with `@CrudPage`, as the generator writes it: its description, and how to turn rows into objects and back.
class CrudPageDef<T> {
  const CrudPageDef({required this.schema, required this.fromRow, required this.toRow, this.newRow, this.flags = const {}});

  final PageSchema schema;
  final T Function(CrudRow row) fromRow;
  final CrudRow Function(T item) toRow;

  /// What a new object starts with, made again for each form (so `DateTime.now()` is now).
  final CrudRow Function()? newRow;

  /// The `bool`s that switch row actions on and off, by name.
  final Map<String, bool Function(T item)> flags;

  bool? flag(String name, CrudRow row) => flags[name]?.call(fromRow(row));
}

/// One entry of the menu.
class PageInfo {
  const PageInfo({required this.id, required this.title, this.group, this.parent});
  PageInfo.fromJson(Json json) : this(id: json['id'], title: json['title'], group: json['group'], parent: json['parent']);

  final String id, title;
  final String? group, parent;
}
