// lib/widgets/summary_card.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/gadget_provider.dart';
import '../screens/stats_chart_screen.dart';
import '../utils/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/layout.dart';
import '../utils/responsive_nav.dart';

class SummaryCard extends StatelessWidget {
  const SummaryCard({super.key});

  @override
  Widget build(BuildContext context) {
    final gp = context.watch<GadgetProvider>();
    final visible = gp.amountVisible;
    final profit = gp.totalProfit;

    // タップで収支グラフへ（目のボタンは内側のGestureDetectorが優先される）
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
          // ヘッダー行
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Text(
                    'SUMMARY',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(Icons.chevron_right, color: Colors.white70, size: 16),
                ],
              ),
              GestureDetector(
                onTap: gp.toggleAmountVisible,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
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
                _SumItem(
                  label: '所有中',
                  value: '${gp.totalOwned}件',
                  alwaysShow: true,
                  visible: true,
                ),
                _Divider(),
                _SumItem(
                  label: '総購入額',
                  value: formatYen(gp.totalPurchaseAmount),
                  visible: visible,
                ),
                _Divider(),
                _SumItem(
                  label: '累計収益',
                  value: formatProfit(profit),
                  valueColor: profit >= 0 ? const Color(0xFF86efac) : const Color(0xFFfca5a5),
                  visible: visible,
                ),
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
