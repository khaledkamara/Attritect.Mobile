# Attritect.Pro.Mobile

Attributes on a Dart class become a mobile list, form, search and menu. The attributes have the same names as in C#.

```dart
@CrudPage('products', group: 'Stock')
class Product {
  int id = 0;

  @Grid(sortable: true) @Search(Op.contains) @Field() @Required() @SafeText(80)
  String name = '';

  @Lookup(Category) @Field() @Required()
  int categoryId = 0;

  @Grid(format: 'N2') @Field() @Range(0, 100000)
  double price = 0;
}

void main() => runApp(CrudApp(title: 'Shop', source: MemorySource(pages: crudPages)));
```

After changing a model, write `lib/crud_pages.g.dart` (add `--watch` to do it on every save):

```
dart run attritect_generator
```

## Where rows come from

| Source | Use |
|---|---|
| `MemorySource(pages: crudPages)` | Demos and tests. Rows are lost when the app closes. |
| `SqliteSource(pages: crudPages)` | Rows stay on the phone, without a server. Package `attritect_mobile_sqlite` (folder `sqlite`). Not for browsers. |
| `ApiSource('https://...', auth: CrudAuth(loginUrl: '...'))` | An Attritect API. Pages declared in C# appear without any Dart. |
| Your class extending `CrudSource` (or `LocalSource`, which checks the rules for you) | Anything else. |

`MemorySource` and `SqliteSource` check the same rules and pass the same tests, so one can replace the other.

`SqliteSource` makes its tables from the classes. A new property adds its column when the app starts, and old rows get the value the class starts with (dates stay empty). Renaming a property makes a new, empty column; the old values stay in the file. Letter case is ignored in searches for English letters only. Rows are not encrypted.

## Attributes

- Class: `@CrudPage(id, title, itemTitle, group, defaultSort, lookupText, readOnly)`
- Show: `@Grid(title, sortable, format)`, `@Field(label, type, placeholder)`, `@Search(Op)`
- Link: `@Lookup(Page)`, `@Parent(Page)`
- Rules: `@Required()`, `@MinLength(n)`, `@MaxLength(n)`, `@SafeText(n)`, `@Range(min, max)`, `@Pattern(regex)`, `@Email()`, `@Unique()`

Property types: `String`, `int`, `double`, `num`, `bool`, `DateTime` and enums. Give each a starting value or make it nullable.

## Change one thing

- One input: `CrudApp(fields: {'products.color': (context, field, value, onChanged) => ...})`
- One page's rows: `CrudApp(rows: {'products': (context, schema, row) => ...})`
- Languages: `CrudApp(languages: ['en', 'ar-SA'])` and `texts: {'ar': {'Products': 'المنتجات'}}` on the source
- Rows as objects in your own code: `await source.items(productsPage)`
- Staying signed in: give `CrudAuth` a `TokenStore` over your secure storage package

## Folders

`lib/src/data` sources and rules, `format` numbers, dates and Hijri, `schema` the page description, `widgets` the screens, `generator` the command, `sqlite` storage on the phone, `example` a full app, `tool` scripts for generated tables and texts.

## Not here yet

Deleted rows, history, import and export, saving page descriptions on the phone, offline editing.
