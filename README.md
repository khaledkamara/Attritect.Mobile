# Attritect.Mobile

Mobile libraries for [Attritect](https://github.com/khaledkamara/Attritect): attributes on a class become a mobile list, form, search and menu.
They work on their own, or with an Attritect API. MIT license.

| Folder | For | State |
|---|---|---|
| [flutter](flutter) | Flutter (Dart) | Early version (0.1) |
| [capacitor](capacitor) | Angular apps in Capacitor, with a .NET server | Early version (0.7). Its own license, not MIT: see the LICENSE.txt files in it |

```dart
@CrudPage('products', group: 'Stock')
class Product {
  int id = 0;

  @Grid(sortable: true) @Search(Op.contains) @Field() @Required() @SafeText(80)
  String name = '';
}
```

Install steps and the full guide: [flutter/README.md](flutter/README.md).
