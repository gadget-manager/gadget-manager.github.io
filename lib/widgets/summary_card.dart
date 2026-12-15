// lib/widgets/summary_card.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/gadget_groups.dart';
import '../providers/gadget_provider.dart';
import '../screens/stats_chart_screen.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/layout.dart';
import '../utils/responsive_nav.dart';

class SummaryCard extends StatelessWidget {
  /// 開いているタブ。中の数字がこのタブ向けに切り替わる
  final GadgetGroup group;
  const SummaryCard({super.key, this.group = GadgetGroup.owned});

  @override
  Widget build(BuildContext context) {
    final gp = context.watch<GadgetProvider>();
    final visible = gp.amountVisible;
    final all = gp.unfiltered;
    final sum = GroupSummary.of(all.where((g) => groupOf(g) == group));

    final items = <Widget>[
      _SumItem(label: '件数', value: '${sum.count}件', alwaysShow: true, visible: true),
      ...switch (group) {
        GadgetGroup.owned => [
            _SumItem(label: '購入額合計', value: formatYen(sum.purchaseTotal), visible: visible),
          ],
        GadgetGroup.wanted => [
            _SumItem(label: '価格合計', value: formatYen(sum.purchaseTotal), visible: visible),
          ],
        GadgetGroup.toSell => [
            _SumItem(label: '購入額合計', value: formatYen(sum.purchaseTotal), visible: visible),
            _SumItem(label: '売却予定額合計', value: formatYen(sum.saleTotal), visible: visible),
          ],
        GadgetGroup.past => [
            _SumItem(label: '購入額合計', value: formatYen(sum.purchaseTotal), visible: visible),
            _SumItem(label: '売却額合計', value: formatYen(sum.saleTotal), visible: visible),
            _SumItem(
              label: '累計収益',
              value: formatProfit(sum.profitTotal),
              valueColor: sum.profitTotal >= 0
                  ? const Color(0xFF86efac)
                  : const Color(0xFFfca5a5),
              visible: visible,
            ),
          ],
      },
    ];

    // タップで内訳画面へ（目のボタンは内側のGestureDetectorが優先される）
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
      onTap: () => pushResponsive<void>(context, const StatsChartScreen()),
      child: Container(
      margin: const EdgeInsets.fromLTRB(kHorizontalPadding, 12, kHorizontalPadding, 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          // ヘッダー行：「SUMMARY　全部で○件 >」（全タブ共通）
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'SUMMARY',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '全部で${all.length}件',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right, color: Colors.white70, size: 16),
                  ],
                ),
              ),
              GestureDetector(
                onTap: gp.toggleAmountVisible,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Text(
                        visible ? '👁' : '🙈',
                        style: const TextStyle(fontSize: 12),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        visible ? '非表示にする' : '表示する',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // 数値行
          IntrinsicHeight(
            child: Row(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) _Divider(),
                  items[i],
                ],
              ],
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }
}

class _SumItem extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final bool visible;
  final bool alwaysShow;

  const _SumItem({
    required this.label,
    required this.value,
    this.valueColor,
    required this.visible,
    this.alwaysShow = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              (visible || alwaysShow) ? value : '¥●●●●',
              style: TextStyle(
                color: valueColor ?? Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              style: const TextStyle(color: Colors.white60, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, color: Colors.white24, margin: const EdgeInsets.symmetric(horizontal: 4));
}
