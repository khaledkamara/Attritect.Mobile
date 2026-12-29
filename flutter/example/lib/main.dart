import 'package:attritect_mobile/attritect_mobile.dart';
import 'package:attritect_mobile_device/attritect_mobile_device.dart';
import 'package:attritect_mobile_sqlite/attritect_mobile_sqlite.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import 'crud_pages.g.dart';
import 'models/customer.dart';
import 'models/order.dart';
import 'models/product.dart';

// flutter run --dart-define=API=http://10.0.2.2:5199 uses an Attritect API instead of sample data.
const api = String.fromEnvironment('API');
// flutter run --dart-define=STORE=sqlite keeps rows on the phone (not in a browser).
const store = String.fromEnvironment('STORE');

void main() => runApp(CrudApp(
      title: 'Shop',
      languages: const ['en', 'ar-SA'],
      files: const DeviceFiles(),
      actions: const {'orders.pay': pay},
      source: api.isNotEmpty
          ? ApiSource(
              api,
              texts: arabic,
              auth: CrudAuth.server(api, store: const SecureTokenStore()),
              cache: kIsWeb ? null : DeviceCache(),
              headers: () => const {'X-Tenant': '1'},
              history: true,
              importExport: true,
            )
          : store == 'sqlite'
              ? SqliteSource(pages: crudPages, texts: arabic, history: true)
              : sampleData(),
    ));

/// The button `@RowAction('pay')` of an order. True shows the row again.
Future<bool> pay(BuildContext context, CrudRow row) async {
  final result = await CrudScope.of(context).source.save('orders', '${row['id']}', {...row, 'status': OrderStatus.paid.index});
  return result.ok;
}

MemorySource sampleData() {
  final source = MemorySource(pages: crudPages, texts: arabic, history: true);
  addSamples(source);
  return source;
}

Future<void> addSamples(LocalSource source) async {
  await source.add(customersPage, [
    for (var i = 1; i <= 2000; i++)
      Customer()
        ..name = 'Customer ${'$i'.padLeft(4, '0')}'
        ..email = 'c$i@example.com'
        ..active = i % 4 != 0
        ..joined = DateTime(2020).add(Duration(days: i)),
  ]);
  await source.add(ordersPage, [
    for (var i = 1; i <= 60; i++)
      Order()
        ..customerId = i % 3 + 1
        ..amount = i * 12.5
        ..status = OrderStatus.values[i % 3]
        ..placed = DateTime(2026, 1, 1, 9).add(Duration(days: i)),
  ]);
  await source.add(categoriesPage, [for (final name in ['Books', 'Games', 'Tools']) Category()..name = name]);
  await source.add(productsPage, [
    for (var i = 1; i <= 40; i++)
      Product()
        ..name = 'Product $i'
        ..categoryId = i % 3 + 1
        ..price = i * 9.95,
  ]);
}

const arabic = {
  'ar': {
    'Shop': 'المتجر', 'Sales': 'المبيعات', 'Stock': 'المخزون', //
    'Customers': 'العملاء', 'Customer': 'عميل', 'Orders': 'الطلبات', 'Order': 'طلب',
    'Products': 'المنتجات', 'Product': 'منتج', 'Categories': 'التصنيفات', 'Category': 'التصنيف',
    'Name': 'الاسم', 'Email': 'البريد الإلكتروني', 'Active': 'نشط', 'Joined': 'تاريخ الانضمام',
    'Placed': 'وقت الطلب', 'Amount': 'المبلغ', 'Status': 'الحالة', 'Price': 'السعر', 'Notes': 'ملاحظات',
    'Open': 'مفتوح', 'Paid': 'مدفوع', 'Cancelled': 'ملغى', 'Mark as paid': 'تحديد كمدفوع',
  },
};
