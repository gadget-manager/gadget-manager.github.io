// lib/screens/stats_chart_screen.dart
//
// 収支グラフ画面。Firestoreから取得済みの一覧をクライアント側で月別に集計する。

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/gadget.dart';
import '../models/gadget_groups.dart';
import '../providers/gadget_provider.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/layout.dart';

const _purchaseColor = Color(0xFF4A7FDB);
const _saleColor     = Color(0xFF10B981);
const _profitColor   = Color(0xFF1F2557);

enum StatsPeriod { thisYear, last12, all }

extension on StatsPeriod {
  String get label {
    switch (this) {
      case StatsPeriod.thisYear: return '今年';
      case StatsPeriod.last12:   return '過去12ヶ月';
      case StatsPeriod.all:      return '全期間';
    }
  }
}

// ── 集計 ──────────────────────────────────────────────────────────────────────

int _monthKey(DateTime d) => d.year * 12 + (d.month - 1);
int _keyYear(int key) => key ~/ 12;
int _keyMonth(int key) => key % 12 + 1;

/// 購入として計上しないステータス（購入予定タブに入るもの）
const _notPurchased = {
  GadgetStatus.wanted,
  GadgetStatus.planToBuy,
  GadgetStatus.cancelled,
};

class MonthlyStats {
  final List<int> monthKeys;     // 表示する月（古い順）
  final List<int> purchase;      // 月別購入額
  final List<int> sale;          // 月別売却額
  final List<int> cumulative;    // 月末時点の累計収益（期間内で積み上げ）
  final int purchaseTotal;
  final int saleTotal;
  final int profitTotal;
  final bool hasData;

  MonthlyStats._(this.monthKeys, this.purchase, this.sale, this.cumulative,
      this.purchaseTotal, this.saleTotal, this.profitTotal, this.hasData);

  factory MonthlyStats.compute(List<Gadget> gadgets, StatsPeriod period, DateTime now) {
    // (月キー, 金額) のイベントを集める
    final purchases = <(int, int)>[];
    final sales     = <(int, int)>[];
    final profits   = <(int, int)>[];
    // 金額・日付が不明・未入力のものは、その月に計上できないので除外する
    for (final g in gadgets) {
      if (_notPurchased.contains(g.status)) continue;
      if (g.purchaseDate != null && g.purchasePrice != null) {
        purchases.add((_monthKey(g.purchaseDate!), g.purchasePrice!));
      }
      final si = g.saleInfo;
      if (g.status == GadgetStatus.sold && si != null && si.saleDate != null) {
        final k = _monthKey(si.saleDate!);
        if (si.salePrice != null) sales.add((k, si.salePrice!));
        // 収益はアプリ全体（SUMMARYの累計収益）と同じく送料・手数料を差し引いた値
        final p = g.profit;
        if (p != null) profits.add((k, p));
      }
    }

    final nowKey = _monthKey(now);
    int start, end;
    switch (period) {
      case StatsPeriod.thisYear:
        start = now.year * 12;
        end   = nowKey;
      case StatsPeriod.last12:
        start = nowKey - 11;
        end   = nowKey;
      case StatsPeriod.all:
        final keys = [...purchases, ...sales].map((e) => e.$1);
        start = keys.isEmpty ? nowKey : keys.reduce(math.min);
        end   = keys.isEmpty ? nowKey : math.max(nowKey, keys.reduce(math.max));
    }
    final n = end - start + 1;
    final purchase = List<int>.filled(n, 0);
    final sale     = List<int>.filled(n, 0);
    final profit   = List<int>.filled(n, 0);
    var hasData = false;
    void put(List<(int, int)> src, List<int> dst) {
      for (final (k, v) in src) {
        if (k < start || k > end) continue;
        dst[k - start] += v;
        hasData = true;
      }
    }
    put(purchases, purchase);
    put(sales, sale);
    put(profits, profit);

    final cumulative = <int>[];
    var acc = 0;
    for (final p in profit) {
      acc += p;
      cumulative.add(acc);
    }
    return MonthlyStats._(
      List<int>.generate(n, (i) => start + i),
      purchase, sale, cumulative,
      purchase.fold(0, (a, b) => a + b),
      sale.fold(0, (a, b) => a + b),
      acc,
      hasData,
    );
  }
}

// ── 画面 ──────────────────────────────────────────────────────────────────────

class StatsChartScreen extends StatefulWidget {
  const StatsChartScreen({super.key});

  @override
  State<StatsChartScreen> createState() => _StatsChartScreenState();
}

class _StatsChartScreenState extends State<StatsChartScreen> {
  StatsPeriod _period = StatsPeriod.thisYear;

  @override
  Widget build(BuildContext context) {
    final gp = context.watch<GadgetProvider>();
    final stats = MonthlyStats.compute(gp.unfiltered, _period, DateTime.now());
    final visible = gp.amountVisible;

    final byGroup = GroupSummary.byGroup(gp.unfiltered);
    final soldProfit = totalSoldProfit(gp.unfiltered);

    return Scaffold(
      appBar: AppBar(title: const Text('📊 内訳')),
      // スクロール領域は全幅のまま、中身だけ共通の最大幅に収める
      body: SingleChildScrollView(
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.all(kHorizontalPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
          // ─── 4タブの件数と金額・累計収益 ───────────────────
          _BreakdownCard(byGroup: byGroup, total: gp.unfiltered.length, visible: visible),
          const SizedBox(height: 12),
          _ProfitCard(profit: soldProfit, visible: visible),
          const SizedBox(height: 24),
          const Text('📈 収支グラフ',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const SizedBox(height: 10),
          _PeriodSelector(
            value: _period,
            onChanged: (p) => setState(() => _period = p),
          ),
          const SizedBox(height: 16),
          if (gp.loading)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (!stats.hasData)
            const _EmptyCard()
          else ...[
            _ChartCard(
              title: '月別の購入額・売却額',
              legend: const [
                _LegendItem(color: _purchaseColor, label: '購入額'),
                _LegendItem(color: _saleColor, label: '売却額'),
              ],
              child: _MonthlyBarChart(stats: stats, visible: visible),
            ),
            const SizedBox(height: 16),
            _ChartCard(
              title: '累計収益',
              legend: const [_LegendItem(color: _profitColor, label: '累計収益')],
              child: _CumulativeLineChart(stats: stats, visible: visible),
            ),
            const SizedBox(height: 16),
            _TotalsCard(stats: stats, visible: visible),
          ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 4タブそれぞれの件数と金額
class _BreakdownCard extends StatelessWidget {
  final Map<GadgetGroup, GroupSummary> byGroup;
  final int total;
  final bool visible;
  const _BreakdownCard({required this.byGroup, required this.total, required this.visible});

  @override
  Widget build(BuildContext context) {
    String yen(int v) => visible ? formatYen(v) : '¥●●●●';
    List<String> amounts(GadgetGroup g, GroupSummary s) => switch (g) {
          GadgetGroup.owned  => ['購入額 ${yen(s.purchaseTotal)}'],
          GadgetGroup.wanted => ['価格 ${yen(s.purchaseTotal)}'],
          GadgetGroup.toSell => ['購入額 ${yen(s.purchaseTotal)}', '売却予定額 ${yen(s.saleTotal)}'],
          GadgetGroup.past   => ['購入額 ${yen(s.purchaseTotal)}', '売却額 ${yen(s.saleTotal)}'],
        };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('全部で$total件',
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary)),
          const SizedBox(height: 6),
          for (final g in GadgetGroup.values) ...[
            Divider(height: 1, color: Colors.grey.shade200),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(g.emoji, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.label,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(amounts(g, byGroup[g]!).join('　'),
                            style: const TextStyle(fontSize: 11, color: Colors.black54)),
                      ],
                    ),
                  ),
                  Text('${byGroup[g]!.count}件',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.primary)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 累計収益（売却済みのもの）
class _ProfitCard extends StatelessWidget {
  final int profit;
  final bool visible;
  const _ProfitCard({required this.profit, required this.visible});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [AppColors.primary, AppColors.accent],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        const Expanded(
          child: Text('累計収益（売却額 − 購入額 − 手数料）',
              style: TextStyle(color: Colors.white70, fontSize: 12)),
        ),
        Text(visible ? formatProfit(profit) : '¥●●●●',
            style: TextStyle(
              color: profit >= 0 ? const Color(0xFF86efac) : const Color(0xFFfca5a5),
              fontSize: 20,
              fontWeight: FontWeight.w800,
            )),
      ],
    ),
  );
}

class _PeriodSelector extends StatelessWidget {
  final StatsPeriod value;
  final ValueChanged<StatsPeriod> onChanged;
  const _PeriodSelector({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8)],
    ),
    child: Row(
      children: StatsPeriod.values.map((p) {
        final active = p == value;
        return Expanded(
          child: GestureDetector(
            onTap: () => onChanged(p),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                gradient: active
                    ? const LinearGradient(
                        colors: [AppColors.primary, AppColors.accent],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Text(
                p.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? Colors.white : Colors.grey.shade600,
                ),
              ),
            ),
          ),
        );
      }).toList(),
    ),
  );
}

class _ChartCard extends StatelessWidget {
  final String title;
  final List<Widget> legend;
  final Widget child;
  const _ChartCard({required this.title, required this.legend, required this.child});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8)],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.primary)),
            ),
            ...legend,
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(height: 200, child: child),
      ],
    ),
  );
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 12),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10, height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      ],
    ),
  );
}

// ── グラフ共通 ────────────────────────────────────────────────────────────────

/// 軸ラベル用の短い金額表記（例: 15000 → 1.5万）
String _compactYen(double v) {
  final abs = v.abs();
  final sign = v < 0 ? '-' : '';
  if (abs >= 10000) {
    final man = abs / 10000;
    final s = man >= 10 ? man.round().toString() : man.toStringAsFixed(1);
    return '$sign${s.replaceAll(RegExp(r'\.0$'), '')}万';
  }
  return '$sign${abs.round()}';
}

String _monthLabel(int key, {required bool withYear}) {
  final m = _keyMonth(key);
  if (!withYear) return '$m月';
  return "'${(_keyYear(key) % 100).toString().padLeft(2, '0')}/$m";
}

/// 月数に応じて間引いたX軸ラベル
/// [width] はグラフの横幅。ラベル1つあたり約36pxを確保できる数まで間引く
SideTitles _bottomTitles(MonthlyStats stats, double width) {
  final n = stats.monthKeys.length;
  final withYear = _keyYear(stats.monthKeys.first) != _keyYear(stats.monthKeys.last);
  final maxLabels = math.max(2, ((width - 40) / (withYear ? 40 : 34)).floor());
  final step = math.max(1, (n / math.min(12, maxLabels)).ceil());
  return SideTitles(
    showTitles: true,
    reservedSize: 24,
    interval: 1,
    getTitlesWidget: (value, meta) {
      final i = value.round();
      if (i != value || i < 0 || i >= n) return const SizedBox.shrink();
      // 最後の月は常に表示し、それ以外は step ごとに表示
      if ((n - 1 - i) % step != 0) return const SizedBox.shrink();
      return SideTitleWidget(
        meta: meta,
        child: Text(_monthLabel(stats.monthKeys[i], withYear: withYear),
            style: const TextStyle(fontSize: 10, color: Colors.black54)),
      );
    },
  );
}

SideTitles _leftTitles(bool visible) => SideTitles(
  showTitles: visible,
  reservedSize: 40,
  getTitlesWidget: (value, meta) {
    if (value == meta.max || (value == meta.min && value != 0)) {
      return const SizedBox.shrink();
    }
    return SideTitleWidget(
      meta: meta,
      child: Text(_compactYen(value),
          style: const TextStyle(fontSize: 10, color: Colors.black45)),
    );
  },
);

const _noTitles = AxisTitles(sideTitles: SideTitles(showTitles: false));

FlGridData _grid() => FlGridData(
  drawVerticalLine: false,
  getDrawingHorizontalLine: (_) => FlLine(color: Colors.grey.shade200, strokeWidth: 1),
);

// ── 月別棒グラフ ──────────────────────────────────────────────────────────────

class _MonthlyBarChart extends StatelessWidget {
  final MonthlyStats stats;
  final bool visible;
  const _MonthlyBarChart({required this.stats, required this.visible});

  @override
  Widget build(BuildContext context) {
    final n = stats.monthKeys.length;
    final rodWidth = n <= 12 ? 8.0 : n <= 24 ? 5.0 : n <= 48 ? 3.0 : 2.0;
    final maxY = [...stats.purchase, ...stats.sale].reduce(math.max).toDouble();

    return LayoutBuilder(builder: (context, constraints) {
    final width = constraints.maxWidth;
    return BarChart(
      BarChartData(
        maxY: maxY <= 0 ? 1 : maxY * 1.1,
        alignment: BarChartAlignment.spaceAround,
        gridData: _grid(),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: _noTitles,
          rightTitles: _noTitles,
          leftTitles: AxisTitles(sideTitles: _leftTitles(visible)),
          bottomTitles: AxisTitles(sideTitles: _bottomTitles(stats, width)),
        ),
        barTouchData: BarTouchData(
          enabled: visible,
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.primary,
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              final key = stats.monthKeys[group.x];
              final label = rodIndex == 0 ? '購入' : '売却';
              return BarTooltipItem(
                '${_monthLabel(key, withYear: true)}\n$label ${formatYen(rod.toY.round())}',
                const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
              );
            },
          ),
        ),
        barGroups: List.generate(n, (i) => BarChartGroupData(
          x: i,
          barsSpace: 2,
          barRods: [
            BarChartRodData(
              toY: stats.purchase[i].toDouble(),
              color: _purchaseColor,
              width: rodWidth,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            ),
            BarChartRodData(
              toY: stats.sale[i].toDouble(),
              color: _saleColor,
              width: rodWidth,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            ),
          ],
        )),
      ),
    );
    });
  }
}

// ── 累計収益の折れ線 ──────────────────────────────────────────────────────────

class _CumulativeLineChart extends StatelessWidget {
  final MonthlyStats stats;
  final bool visible;
  const _CumulativeLineChart({required this.stats, required this.visible});

  @override
  Widget build(BuildContext context) {
    final n = stats.monthKeys.length;
    final values = stats.cumulative.map((v) => v.toDouble()).toList();
    var minY = math.min(0.0, values.reduce(math.min));
    var maxY = math.max(0.0, values.reduce(math.max));
    if (minY == maxY) maxY = minY + 1;
    final pad = (maxY - minY) * 0.1;

    return LayoutBuilder(builder: (context, constraints) {
    final width = constraints.maxWidth;
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: math.max(1, n - 1).toDouble(),
        minY: minY < 0 ? minY - pad : 0,
        maxY: maxY + pad,
        gridData: _grid(),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: _noTitles,
          rightTitles: _noTitles,
          leftTitles: AxisTitles(sideTitles: _leftTitles(visible)),
          bottomTitles: AxisTitles(sideTitles: _bottomTitles(stats, width)),
        ),
        extraLinesData: ExtraLinesData(horizontalLines: [
          HorizontalLine(y: 0, color: Colors.grey.shade400, strokeWidth: 1),
        ]),
        lineTouchData: LineTouchData(
          enabled: visible,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppColors.primary,
            getTooltipItems: (spots) => spots.map((s) => LineTooltipItem(
              '${_monthLabel(stats.monthKeys[s.x.round()], withYear: true)}\n'
              '${formatProfit(s.y.round())}',
              const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
            )).toList(),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: List.generate(n, (i) => FlSpot(i.toDouble(), values[i])),
            color: _profitColor,
            barWidth: 2.5,
            isCurved: true,
            preventCurveOverShooting: true,
            dotData: FlDotData(show: n <= 24),
            belowBarData: BarAreaData(
              show: true,
              color: _profitColor.withValues(alpha: 0.08),
              cutOffY: 0,
              applyCutOffY: true,
            ),
          ),
        ],
      ),
    );
    });
  }
}

// ── 数字サマリー ──────────────────────────────────────────────────────────────

class _TotalsCard extends StatelessWidget {
  final MonthlyStats stats;
  final bool visible;
  const _TotalsCard({required this.stats, required this.visible});

  @override
  Widget build(BuildContext context) {
    String yen(String s) => visible ? s : '¥●●●●';
    final profit = stats.profitTotal;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            _TotalItem(label: '購入合計', value: yen(formatYen(stats.purchaseTotal))),
            const _VDivider(),
            _TotalItem(label: '売却合計', value: yen(formatYen(stats.saleTotal))),
            const _VDivider(),
            _TotalItem(
              label: '収益合計',
              value: yen(formatProfit(profit)),
              color: profit >= 0 ? const Color(0xFF86efac) : const Color(0xFFfca5a5),
            ),
          ],
        ),
      ),
    );
  }
}

class _TotalItem extends StatelessWidget {
  final String label, value;
  final Color? color;
  const _TotalItem({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) => Expanded(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value,
              style: TextStyle(
                  color: color ?? Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Colors.white60, fontSize: 11)),
        ],
      ),
    ),
  );
}

class _VDivider extends StatelessWidget {
  const _VDivider();
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, color: Colors.white24, margin: const EdgeInsets.symmetric(horizontal: 4));
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Column(
      children: [
        Text('📊', style: TextStyle(fontSize: 40)),
        SizedBox(height: 12),
        Text('まだ記録がありません',
            style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}
