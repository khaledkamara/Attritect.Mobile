import 'package:attritect_mobile/attributes.dart';

import 'customer.dart';

enum OrderStatus { open, paid, cancelled }

@CrudPage('orders', defaultSort: 'placed desc')
@RowAction('pay', label: 'Mark as paid', enabledBy: 'canPay')
class Order {
  int id = 0;

  @Parent(Customer)
  int customerId = 0;

  @Grid(sortable: true) @Search(Op.between) @Field()
  DateTime placed = DateTime.now();

  @Grid(format: 'N2') @Field() @Required() @Range(0.01, 100000)
  double amount = 0;

  @Grid() @Search() @Field()
  OrderStatus status = OrderStatus.open;

  bool get canPay => status == OrderStatus.open;
}
