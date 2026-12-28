/// The page attributes: the same names as in C#. Write them on a class, run `dart run attritect_generator`, and the
/// app has a list, a form, search and a menu entry for it. Has no Flutter import, so models stay plain Dart.
library;

/// Search operators.
enum Op { eq, notEq, contains, startsWith, gt, gte, lt, lte, between }

/// Form inputs. `auto` follows the property's type.
enum FieldType { auto, text, textArea, number, date, dateTime, checkbox, select }

/// Makes the class a page: `@CrudPage('customers', group: 'Sales')`.
class CrudPage {
  const CrudPage(this.id, {this.title, this.itemTitle, this.group, this.defaultSort, this.lookupText, this.readOnly = false});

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
