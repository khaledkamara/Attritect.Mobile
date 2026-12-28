import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:flutter/widgets.dart';

import 'crud_pages.g.dart';
import 'models/customer.dart';
import 'models/order.dart';
import 'models/product.dart';

// flutter run --dart-define=API=http://10.0.2.2:5199 uses a server instead of sample data.
const api = String.fromEnvironment('API');
const login = String.fromEnvironment('LOGIN');

void main() => runApp(CrudApp(
      title: 'Shop',
      languages: const ['en', 'ar-SA'],
      source: api.isEmpty ? sampleData() : ApiSource(api, texts: arabic, auth: CrudAuth(loginUrl: login)),
    ));

MemorySource sampleData() => MemorySource(pages: crudPages, texts: arabic)
  ..add(customersPage, [
    for (var i = 1; i <= 2000; i++)
      Customer()
        ..name = 'Customer ${'$i'.padLeft(4, '0')}'
        ..email = 'c$i@example.com'
        ..active = i % 4 != 0
        ..joined = DateTime(2020).add(Duration(days: i)),
  ])
  ..add(ordersPage, [
    for (var i = 1; i <= 60; i++)
      Order()
        ..customerId = i % 3 + 1
        ..amount = i * 12.5
        ..status = OrderStatus.values[i % 3]
        ..placed = DateTime(2026, 1, 1, 9).add(Duration(days: i)),
  ])
  ..add(categoriesPage, [for (final name in ['Books', 'Games', 'Tools']) Category()..name = name])
  ..add(productsPage, [
    for (var i = 1; i <= 40; i++)
      Product()
        ..name = 'Product $i'
        ..categoryId = i % 3 + 1
        ..price = i * 9.95,
  ]);

const arabic = {
  'ar': {
    'Shop': 'المتجر', 'Sales': 'المبيعات', 'Stock': 'المخزون', //
    'Customers': 'العملاء', 'Customer': 'عميل', 'Orders': 'الطلبات', 'Order': 'طلب',
    'Products': 'المنتجات', 'Product': 'منتج', 'Categories': 'التصنيفات', 'Category': 'التصنيف',
    'Name': 'الاسم', 'Email': 'البريد الإلكتروني', 'Active': 'نشط', 'Joined': 'تاريخ الانضمام',
    'Placed': 'وقت الطلب', 'Amount': 'المبلغ', 'Status': 'الحالة', 'Price': 'السعر', 'Notes': 'ملاحظات',
    'Open': 'مفتوح', 'Paid': 'مدفوع', 'Cancelled': 'ملغى',
  },
};
