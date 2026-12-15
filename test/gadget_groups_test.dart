// タブの振り分け・集計、不明／未入力の保存と読み込み、CSVの「不明」のテスト。

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadget_manager/models/gadget.dart';
import 'package:gadget_manager/models/gadget_groups.dart';
import 'package:gadget_manager/services/gadget_csv.dart';
import 'package:gadget_manager/utils/formatters.dart';

Gadget _g(GadgetStatus status, {int? price, SaleInfo? sale, Set<String> unknown = const {}}) =>
    Gadget(
      name: status.name,
      category: GadgetCategory.other,
      status: status,
      purchasePrice: price,
      saleInfo: sale,
      unknownFields: unknown,
    );

void main() {
  test('各ステータスはちょうど1つのタブに入る', () {
    expect(groupOf(_g(GadgetStatus.owned)), GadgetGroup.owned);
    expect(groupOf(_g(GadgetStatus.custom)), GadgetGroup.owned);
    expect(groupOf(_g(GadgetStatus.wanted)), GadgetGroup.wanted);
    expect(groupOf(_g(GadgetStatus.planToBuy)), GadgetGroup.wanted);
    expect(groupOf(_g(GadgetStatus.cancelled)), GadgetGroup.wanted);
    expect(groupOf(_g(GadgetStatus.planToSell)), GadgetGroup.toSell);
    expect(groupOf(_g(GadgetStatus.sold)), GadgetGroup.past);
    expect(groupOf(_g(GadgetStatus.pastOwned)), GadgetGroup.past);
  });

  test('集計：不明・未入力の金額は除外し、件数には含める', () {
    final items = [
      _g(GadgetStatus.owned, price: 10000),
      _g(GadgetStatus.owned, unknown: {UnknownField.purchasePrice}),
      _g(GadgetStatus.owned), // 未入力
      _g(GadgetStatus.planToSell, price: 30000, sale: SaleInfo(salePrice: 20000)),
      _g(GadgetStatus.sold, price: 50000,
          sale: SaleInfo(salePrice: 40000, shippingFee: 1000)), // 収益 -11000
      _g(GadgetStatus.sold, sale: SaleInfo(salePrice: 9000)), // 購入額不明→収益なし
      _g(GadgetStatus.pastOwned, price: 8000),
      _g(GadgetStatus.wanted, price: 5000),
    ];
    final by = GroupSummary.byGroup(items);
    expect(by[GadgetGroup.owned]!.count, 3);
    expect(by[GadgetGroup.owned]!.purchaseTotal, 10000);
    expect(by[GadgetGroup.toSell]!.purchaseTotal, 30000);
    expect(by[GadgetGroup.toSell]!.saleTotal, 20000);
    expect(by[GadgetGroup.past]!.count, 3);
    expect(by[GadgetGroup.past]!.purchaseTotal, 58000);
    expect(by[GadgetGroup.past]!.saleTotal, 49000);
    expect(by[GadgetGroup.past]!.profitTotal, -11000);
    expect(by[GadgetGroup.wanted]!.purchaseTotal, 5000);
    // 4タブの件数の合計＝全件数
    expect(by.values.fold<int>(0, (s, v) => s + v.count), items.length);
    // 累計収益は売却済みだけ（売る予定の見込み収益は含めない）
    expect(totalSoldProfit(items), -11000);
  });

  test('表示：不明は「不明」、未入力は「—」、¥0や今日の日付を出さない', () {
    expect(formatYenOrBlank(null, unknown: true), '不明');
    expect(formatYenOrBlank(null), '—');
    expect(formatYenOrBlank(1200), '¥1,200');
    expect(formatYenOrBlank(1200, masked: true), '¥●●●●');
    expect(formatYenOrBlank(null, masked: true), '—');
    expect(formatDateOrBlank(null), '—');
    expect(formatDateOrBlank(null, unknown: true), '不明');
    expect(textOrBlank(''), '—');
  });

  test('保存と読み込み：null と不明を保ち、旧データの0は未入力として読む', () async {
    final db = FakeFirebaseFirestore();
    final col = db.collection('gadgets');
    final ref = await col.add(Gadget(
      name: '不明だらけ',
      category: GadgetCategory.other,
      status: GadgetStatus.sold,
      saleInfo: SaleInfo(),
      unknownFields: {UnknownField.purchasePrice, UnknownField.saleDate},
    ).toMap());
    final g = Gadget.fromDoc(await ref.get());
    expect(g.purchasePrice, isNull);
    expect(g.purchaseDate, isNull);
    expect(g.purchaseShop, '');
    expect(g.saleInfo!.salePrice, isNull);
    expect(g.saleInfo!.saleDate, isNull); // 項目あり・null は null のまま（更新日で代用しない）
    expect(g.isUnknown(UnknownField.purchasePrice), isTrue);
    expect(g.isUnknown(UnknownField.saleDate), isTrue);
    expect(g.isUnknown(UnknownField.purchaseDate), isFalse);
    expect(g.profit, isNull);

    // 旧データ：金額0・売却日の項目なし
    final legacy = await col.add({
      'name': '旧データ',
      'category': 0,
      'status': GadgetStatus.sold.index,
      'purchasePrice': 0,
      'purchaseDate': Timestamp.fromDate(DateTime(2025, 1, 1)),
      'purchaseShop': 'Amazon',
      'createdAt': Timestamp.fromDate(DateTime(2025, 1, 1)),
      'updatedAt': Timestamp.fromDate(DateTime(2025, 6, 1)),
      'saleInfo': {'platform': 'メルカリ', 'salePrice': 5000, 'shippingFee': 0},
    });
    final old = Gadget.fromDoc(await legacy.get());
    expect(old.purchasePrice, isNull);
    expect(old.unknownFields, isEmpty);
    expect(old.saleInfo!.salePrice, 5000);
    expect(old.saleInfo!.saleDate, DateTime(2025, 6, 1)); // 更新日で代用

    // 新しいステータスは末尾に追加（既存データのindexが変わらない）
    expect(GadgetStatus.values.last, GadgetStatus.pastOwned);
    expect(GadgetStatus.sold.index, 1);
  });

  test('CSV：不明は「不明」で書き出し、読み込むと不明に戻る', () {
    final g = Gadget(
      name: 'ThinkPad',
      category: GadgetCategory.pc,
      status: GadgetStatus.sold,
      purchaseShop: '',
      saleInfo: SaleInfo(platform: 'メルカリ', salePrice: 30000),
      unknownFields: {UnknownField.purchasePrice, UnknownField.purchaseShop, UnknownField.saleDate},
    );
    final csv = GadgetCsv.encode([g],
        categoryName: (g) => g.category.label, statusName: (g) => g.status.defaultLabel);
    expect(csv, contains('不明'));
    final result = GadgetCsv.read(csv);
    expect(result.errors, isEmpty);
    final row = result.rows.single;
    expect(row.purchasePrice, isNull);
    expect(row.purchaseDate, isNull);
    expect(row.unknownFields,
        {UnknownField.purchasePrice, UnknownField.purchaseShop, UnknownField.saleDate});
    expect(row.salePrice, 30000);
  });
}
