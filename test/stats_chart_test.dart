import 'package:flutter_test/flutter_test.dart';
import 'package:gadget_manager/models/gadget.dart';
import 'package:gadget_manager/screens/stats_chart_screen.dart';

Gadget _g(GadgetStatus status, int price, DateTime bought, {int? sale, DateTime? sold, int fee = 0}) =>
    Gadget(
      name: 'x',
      category: GadgetCategory.other,
      status: status,
      purchasePrice: price,
      purchaseDate: bought,
      purchaseShop: '',
      saleInfo: sale == null
          ? null
          : SaleInfo(platform: 'p', salePrice: sale, saleDate: sold!, shippingFee: fee),
    );

void main() {
  final now = DateTime(2026, 12, 15);

  test('月別集計・購入予定除外・累計収益', () {
    final items = [
      _g(GadgetStatus.owned, 10000, DateTime(2026, 1, 5)),
      _g(GadgetStatus.planToBuy, 99999, DateTime(2026, 2, 1)), // 除外
      _g(GadgetStatus.wanted, 88888, DateTime(2026, 2, 1)),    // 除外
      _g(GadgetStatus.sold, 20000, DateTime(2025, 6, 1),
          sale: 15000, sold: DateTime(2026, 3, 10), fee: 1000),
      _g(GadgetStatus.sold, 5000, DateTime(2026, 4, 1),
          sale: 9000, sold: DateTime(2026, 5, 1)),
    ];

    final y = MonthlyStats.compute(items, StatsPeriod.thisYear, now);
    expect(y.monthKeys.length, 12);
    expect(y.purchase[0], 10000);
    expect(y.purchase[1], 0);
    expect(y.purchase[3], 5000);
    expect(y.sale[2], 15000);
    expect(y.sale[4], 9000);
    expect(y.purchaseTotal, 15000); // 2025年の購入は含まない
    expect(y.saleTotal, 24000);
    // 3月: 15000-1000-20000 = -6000, 5月: +4000 → -2000
    expect(y.cumulative[2], -6000);
    expect(y.cumulative[4], -2000);
    expect(y.cumulative.last, -2000);
    expect(y.profitTotal, -2000);

    final all = MonthlyStats.compute(items, StatsPeriod.all, now);
    expect(all.monthKeys.length, 19); // 2025/6〜2026/12
    expect(all.purchaseTotal, 35000);

    final l12 = MonthlyStats.compute(items, StatsPeriod.last12, now);
    expect(l12.monthKeys.length, 12);
  });

  test('データなし', () {
    final s = MonthlyStats.compute([], StatsPeriod.all, now);
    expect(s.hasData, isFalse);
    final p = MonthlyStats.compute(
        [_g(GadgetStatus.planToBuy, 1000, DateTime(2026, 1, 1))], StatsPeriod.thisYear, now);
    expect(p.hasData, isFalse);
  });
}
