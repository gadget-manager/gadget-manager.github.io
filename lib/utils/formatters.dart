// lib/utils/formatters.dart

import 'package:intl/intl.dart';

final _yenFmt  = NumberFormat('#,###', 'ja_JP');
final _dateFmt = DateFormat('yyyy/MM/dd', 'ja_JP');

String formatYen(int amount) => '¥${_yenFmt.format(amount)}';
String formatDate(DateTime d) => _dateFmt.format(d);

String formatProfit(int profit) {
  if (profit >= 0) return '+${formatYen(profit)}';
  return formatYen(profit);
}
