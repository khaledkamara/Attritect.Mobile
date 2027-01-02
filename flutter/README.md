# Attritect.Mobile for Flutter

Attributes on a Dart class become a mobile list, form, search and menu, for Flutter. The attributes have the same names as in C#'s
[Attritect](https://github.com/khaledkamara/Attritect). It works on its own, or with an Attritect API. MIT license.

> Early version (0.1). Tested on an Android emulator and an iPhone simulator, not yet on a real phone. Not on pub.dev yet.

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

## Install

In `pubspec.yaml` (Flutter 3.44 or newer). Leave out `device` and `sqlite` if you don't need them:

```yaml
dependencies:
  attritect_mobile:
    git: { url: https://github.com/khaledkamara/Attritect.Mobile.git, path: flutter }
  attritect_mobile_device:
    git: { url: https://github.com/khaledkamara/Attritect.Mobile.git, path: flutter/device }
  attritect_mobile_sqlite:
    git: { url: https://github.com/khaledkamara/Attritect.Mobile.git, path: flutter/sqlite }

dev_dependencies:
  attritect_generator:
    git: { url: https://github.com/khaledkamara/Attritect.Mobile.git, path: flutter/generator }

dependency_overrides: # one copy of attritect_mobile for all of them
  attritect_mobile:
    git: { url: https://github.com/khaledkamara/Attritect.Mobile.git, path: flutter }
```

See it first: in `example`, run `flutter run`. It needs no server.

## Where rows come from

| Source | Use |
|---|---|
| `MemorySource(pages: crudPages)` | Demos and tests. Rows are lost when the app closes. |
| `SqliteSource(pages: crudPages)` | Rows stay on the phone, without a server. Package `attritect_mobile_sqlite` (folder `sqlite`). Not for browsers. |
| `ApiSource('https://...')` | An Attritect API. Pages declared in C# appear without any Dart. |
| Your class extending `CrudSource` (or `LocalSource`, which checks the rules for you) | Anything else. |

`MemorySource` and `SqliteSource` check the same rules and pass the same tests, so one can replace the other.

`SqliteSource` makes its tables from the classes. A new property adds its column when the app starts, and old rows get the value the class starts with (dates stay empty). Renaming a property makes a new, empty column; the old values stay in the file. Letter case is ignored in searches for English letters only. Rows are not encrypted.

Both can also keep what was there before:

- `@CrudPage('products', delete: DeleteMode.soft)`: deleted rows go to "Deleted items", with their child rows. People can restore them or delete them for good.
- `SqliteSource(pages: crudPages, history: true)`: every change is kept and can be taken back. The file grows with each change.
- `CrudApp(files: DeviceFiles())`: export to CSV and import from it, with a check first. A name that two rows share, or a date that doesn't exist, is reported and not guessed. Excel files need a server.

In your own code, `source.together(() async { ... })` of `SqliteSource` stores everything or nothing: it undoes all of it when the code throws or returns a failed `CrudResult`. A full phone gives a failed result too, never an exception.

## With a server

```dart
const api = 'https://api.example.com';

void main() => runApp(CrudApp(
      files: DeviceFiles(),
      source: ApiSource(
        api,
        auth: CrudAuth.server(api, store: SecureTokenStore()),
        cache: DeviceCache(),
        history: true,
        importExport: true,
      ),
    ));
```

- **People sign in once.** On the server, add the C# package `Attritect.SignIn` (`AddCrudSignIn`, `MapCrudSignIn`; it comes with the next Attritect release). The app then gets a new access token by itself. No connection never signs anyone out; a new password, a disabled user or a stolen token does. For another endpoint: `CrudAuth(loginUrl, refreshUrl, tokenPath)`.
- Use an `https://` address: Flutter also sends passwords over `http://`, without a warning.
- A call without an answer ends after 30 seconds (files: 5 minutes). After a save, the message says that it may have been saved.
- `cache` keeps the menu and page descriptions, so pages open at once. Changes on the server show at the next opening. Rows are never kept, and signing out empties it.
- `history` needs the Audit packages on the server, `importExport` the ImportExport packages. Deleted rows appear by themselves on soft-delete pages, and "Permissions" on the Roles page.
- `DeviceFiles`, `SecureTokenStore` and `DeviceCache` are in `attritect_mobile_device` (folder `device`). Android: set `android:allowBackup="false"` in the manifest. iPhone: the app needs iOS 14 or newer (`IPHONEOS_DEPLOYMENT_TARGET = 14.0`).

Try it with a real server: `dotnet run --project example/server --urls http://localhost:5199`, then in `example` `flutter run --dart-define=API=http://10.0.2.2:5199` (`10.0.2.2` is your PC, seen from the Android emulator).

## Attributes

- Class: `@CrudPage(id, title, itemTitle, group, defaultSort, lookupText, readOnly, delete)`, `@RowAction(id, label, navigate, enabledBy)`
- Show: `@Grid(title, sortable, format)`, `@Field(label, type, placeholder)`, `@Search(Op)`
- Link: `@Lookup(Page)`, `@Parent(Page)`
- Rules: `@Required()`, `@MinLength(n)`, `@MaxLength(n)`, `@SafeText(n)`, `@Range(min, max)`, `@Pattern(regex)` (the whole value must match, as in C#), `@Email()`, `@Unique()`

Property types: `String`, `int`, `double`, `num`, `bool`, `DateTime` and enums. Give each a starting value or make it nullable.

## Row action buttons

A button in the menu of each row, with the same attribute as in C#:

```dart
@CrudPage('orders')
@RowAction('pay', label: 'Mark as paid', enabledBy: 'canPay')
class Order {
  // ...
  bool get canPay => status == OrderStatus.open; // the button shows on these rows
}

CrudApp(
  actions: {
    'orders.pay': (context, row) async {
      // your code; true shows the row again
      return true;
    },
  },
)
```

- With `navigate: '/products?f.categoryId={id}'` instead of code, it opens that page with that search.
- Other links, such as `https://...`, go to `CrudApp(onLink: (context, link) => ...)`.
- Buttons declared on the server work the same. One with neither code nor a link that can open isn't shown.
- A `bool get canEdit` or `canDelete` on the class switches those buttons per row.

## Change one thing

- One input: `CrudApp(fields: {'products.color': (context, field, value, onChanged) => ...})`
- One page's rows: `CrudApp(rows: {'products': (context, schema, row) => ...})`
- Languages: `CrudApp(languages: ['en', 'ar-SA'])` and `texts: {'ar': {'Products': 'المنتجات'}}` on the source
- Rows as objects in your own code: `await source.items(productsPage)`

## Keeping server answers for offline use

Package `attritect_mobile_offline` (folder `offline`, pure Dart, needs only `http`) keeps chosen JSON answers, each with
one picture, in a folder on the phone, for apps that read live data but let the user keep a few items, such as saved
recipes. `refreshAll` asks the server again with the ETag (a 304 costs nothing), marks copies the server no longer has,
and can be limited to Wi-Fi with `canDownload`. Writes are atomic, so a closed app never leaves half a copy.

```dart
final shelf = OfflineShelf(Directory('${(await getApplicationSupportDirectory()).path}/saved'));
await shelf.save(id: 'koshary.ar', url: 'https://example.org/api/v1/dishes/koshary?lang=ar', title: 'كشري', pictureUrl: thumb);
final copies = await shelf.list(); // works with no internet
await shelf.refreshAll(canDownload: onWifi);
```

## Folders

`lib/src/data` sources and rules, `format` numbers, dates and Hijri, `schema` the page description, `widgets` the screens, `generator` the command, `sqlite` rows on the phone, `device` secure storage and files, `offline` copies of server documents kept for use without internet, `example` a full app, `tool` scripts for generated tables and texts.

## Not here yet

Offline editing of a server's rows. Excel files without a server.
