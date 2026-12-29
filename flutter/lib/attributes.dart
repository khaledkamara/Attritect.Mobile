/// The page attributes: the same names as in C#. Write them on a class, run `dart run attritect_generator`, and the
/// app has a list, a form, search and a menu entry for it. Has no Flutter import, so models stay plain Dart.
library;

/// Search operators.
enum Op { eq, notEq, contains, startsWith, gt, gte, lt, lte, between }

/// Form inputs. `auto` follows the property's type.
enum FieldType { auto, text, textArea, number, date, dateTime, checkbox, select }

/// What deleting a row does. `soft` keeps it under "Deleted items", where it can be restored or deleted for good.
enum DeleteMode { hard, soft }

/// Makes the class a page: `@CrudPage('customers', group: 'Sales')`.
class CrudPage {
  const CrudPage(this.id, {this.title, this.itemTitle, this.group, this.defaultSort, this.lookupText, this.readOnly = false, this.delete = DeleteMode.hard});

  /// Page id: the name in the menu, and the API path when the app uses an Attritect API.
  final String id;

  /// Plural and singular titles. Default: from the page id and the class name.
  final String? title, itemTitle;

  /// Menu group.
  final String? group;

  /// Such as `'name'` or `'name desc'`. Default: the key.
  final String? defaultSort;

  /// The property shown when other pages look this one up. Default: `name`, `title`, else the first text column.
  final String? lookupText;

  /// The list is shown, but rows can't be added, changed or deleted.
  final bool readOnly;

  /// Whether deleted rows are kept (sources on the phone; a server decides this itself).
  final DeleteMode delete;
}

/// A button in the menu of each row: `@RowAction('pay', label: 'Mark as paid', enabledBy: 'canPay')`.
///
/// What it does is `CrudApp(actions: {'orders.pay': (context, row) => ...})`, or a link in [navigate].
class RowAction {
  const RowAction(this.id, {this.label, this.navigate, this.enabledBy});

  final String id;

  /// Default: from the id.
  final String? label;

  /// A link with values of the row: `/orders?f.customerId={id}` opens a page of this app. Other links go to `CrudApp(onLink: ...)`.
  final String? navigate;

  /// A `bool` property or getter of the class. The button only shows on rows where it is true.
  final String? enabledBy;
}

/// The key. A property named `id` is the key when nothing is marked.
class Key {
  const Key();
}

/// Shown in the list.
class Grid {
  const Grid({this.title, this.sortable = false, this.format});

  final String? title;
  final bool sortable;

  /// `N2`, `F2`, `P1` or `0.00`.
  final String? format;
}

/// Shown in the form.
class Field {
  const Field({this.label, this.type = FieldType.auto, this.placeholder});

  final String? label, placeholder;
  final FieldType type;
}

/// Shown in the search sheet.
class Search {
  const Search([this.op = Op.eq]);

  final Op op;
}

/// A row chosen from another page: `@Lookup(Category)`.
class Lookup {
  const Lookup(this.page);

  final Type page;
}

/// Makes this a child page, opened from the rows of [page]: `@Parent(Customer)` on `customerId`.
class Parent {
  const Parent(this.page);

  final Type page;
}

/// No two rows may have the same value.
class Unique {
  const Unique();
}

class Required {
  const Required();
}

class MinLength {
  const MinLength(this.length);

  final int length;
}

class MaxLength {
  const MaxLength(this.length);

  final int length;
}

/// Text up to [maxLength] characters without angle brackets.
class SafeText {
  const SafeText(this.maxLength);

  final int maxLength;
}

class Range {
  const Range(this.min, this.max);

  final num min, max;
}

class Pattern {
  const Pattern(this.regex);

  final String regex;
}

class Email {
  const Email();
}
