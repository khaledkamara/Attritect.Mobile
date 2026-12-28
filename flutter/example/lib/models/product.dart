import 'package:attritect_mobile/attributes.dart';

@CrudPage('categories', group: 'Stock')
class Category {
  int id = 0;

  @Grid() @Search(Op.contains) @Field() @Required() @Unique() @SafeText(40)
  String name = '';
}

@CrudPage('products', group: 'Stock', defaultSort: 'name')
class Product {
  int id = 0;

  @Grid(sortable: true) @Search(Op.contains) @Field() @Required() @SafeText(80)
  String name = '';

  @Lookup(Category) @Field() @Required()
  int categoryId = 0;

  @Grid(format: 'N2', sortable: true) @Search(Op.between) @Field() @Range(0, 100000)
  double price = 0;

  @Field(type: FieldType.textArea) @MaxLength(500)
  String? notes;
}
