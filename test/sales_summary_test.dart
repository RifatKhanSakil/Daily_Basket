import 'package:daily_basket/admin_dashboard.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('net sales = total sales revenue - sales returns', () {
    final s = SalesSummary.fromOrders([
      {'status': 'delivered', 'total_amount': 500},
      {'status': 'confirmed', 'total_amount': '250.50'},
      {'status': 'cancelled', 'total_amount': 300},
      {'status': 'cancelled', 'total_amount': 100},
      {'status': 'pending', 'total_amount': 999},
    ]);
    expect(s.grossSales, closeTo(1150.50, 1e-9));
    expect(s.salesReturns, closeTo(400, 1e-9));
    expect(s.netSales, closeTo(750.50, 1e-9));
    expect(s.acceptedOrders, 2);
    expect(s.cancelledOrders, 2);
    expect(s.averageOrder, closeTo(375.25, 1e-9));
  });

  test('no orders gives zeros', () {
    final s = SalesSummary.fromOrders(const []);
    expect(s.grossSales, 0);
    expect(s.salesReturns, 0);
    expect(s.netSales, 0);
    expect(s.averageOrder, 0);
  });
}
