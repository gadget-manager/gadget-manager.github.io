// lib/models/gadget_groups.dart
//
// 一覧タブの振り分け（どのガジェットがどのタブに出るか）と、タブごとの集計。
// 各ステータスはちょうど1つのタブに入るので、4タブの件数の合計＝全件数になる。

import 'gadget.dart';

enum GadgetGroup { owned, wanted, toSell, past }

extension GadgetGroupExt on GadgetGroup {
  String get label {
    switch (this) {
      case GadgetGroup.owned:  return '今持ってるもの';
      case GadgetGroup.wanted: return '欲しいもの';
      case GadgetGroup.toSell: return '売る予定のもの';
      case GadgetGroup.past:   return '過去に持ってたもの';
    }
  }

  String get emoji {
    switch (this) {
      case GadgetGroup.owned:  return '📦';
      case GadgetGroup.wanted: return '💗';
      case GadgetGroup.toSell: return '🏷️';
      case GadgetGroup.past:   return '🗃️';
    }
  }
}

/// ガジェットが表示されるタブ
GadgetGroup groupOf(Gadget g) {
  switch (g.status) {
    case GadgetStatus.wanted:
    case GadgetStatus.planToBuy:
    case GadgetStatus.cancelled:
      return GadgetGroup.wanted;
    case GadgetStatus.planToSell:
      return GadgetGroup.toSell;
    case GadgetStatus.sold:
    case GadgetStatus.pastOwned:
      return GadgetGroup.past;
    case GadgetStatus.owned:
    case GadgetStatus.custom:
      return GadgetGroup.owned;
  }
}

/// タブ（または任意の一覧）の集計。金額が不明・未入力のものは金額から除外し、件数には含める。
class GroupSummary {
  final int count;
  final int purchaseTotal;  // 購入額（欲しいものでは予定価格）の合計
  final int saleTotal;      // 売却額（売る予定のものでは売却予定額）の合計
  final int profitTotal;    // 収益（売却額 − 送料手数料 − 購入額）の合計

  const GroupSummary({
    required this.count,
    required this.purchaseTotal,
    required this.saleTotal,
    required this.profitTotal,
  });

  factory GroupSummary.of(Iterable<Gadget> gadgets) {
    var count = 0, purchase = 0, sale = 0, profit = 0;
    for (final g in gadgets) {
      count++;
      purchase += g.purchasePrice ?? 0;
      sale += g.saleInfo?.salePrice ?? 0;
      profit += g.profit ?? 0;
    }
    return GroupSummary(
        count: count, purchaseTotal: purchase, saleTotal: sale, profitTotal: profit);
  }

  /// 全件をタブごとに集計する
  static Map<GadgetGroup, GroupSummary> byGroup(Iterable<Gadget> gadgets) => {
        for (final group in GadgetGroup.values)
          group: GroupSummary.of(gadgets.where((g) => groupOf(g) == group)),
      };
}

/// 累計収益：売却済みのもので、購入額・売却額がわかっているものの収益の合計
int totalSoldProfit(Iterable<Gadget> gadgets) => gadgets
    .where((g) => g.status == GadgetStatus.sold)
    .fold(0, (sum, g) => sum + (g.profit ?? 0));
