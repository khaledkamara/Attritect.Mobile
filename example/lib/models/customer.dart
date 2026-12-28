import 'package:attritect_mobile/attributes.dart';

@CrudPage('customers', group: 'Sales', defaultSort: 'name')
class Customer {
  int id = 0;

  @Grid(sortable: true) @Search(Op.contains) @Field() @Required() @SafeText(60)
  String name = '';

  @Grid() @Field() @Email() @Unique()
  String? email;

  @Grid() @Search() @Field()
  bool active = true;

  @Grid(sortable: true) @Search(Op.between) @Field(type: FieldType.date) @Required()
  DateTime joined = DateTime.now();
}
