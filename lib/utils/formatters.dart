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

// ── 不明・未入力を含む表示 ─────────────────────────────────────
/// 不明は「不明」、未入力は「—」と表示する（¥0 や今日の日付を出さない）
const kUnknownText = '不明';
const kBlankText   = '—';

/// 金額。[masked] は金額非表示中（実際の金額があるときだけ伏せる）
String formatYenOrBlank(int? amount, {bool unknown = false, bool masked = false}) {
  if (unknown) return kUnknownText;
  if (amount == null) return kBlankText;
  return masked ? '¥●●●●' : formatYen(amount);
}

String formatDateOrBlank(DateTime? date, {bool unknown = false}) {
  if (unknown) return kUnknownText;
  if (date == null) return kBlankText;
  return formatDate(date);
}

String textOrBlank(String? text, {bool unknown = false}) {
  if (unknown) return kUnknownText;
  if (text == null || text.trim().isEmpty) return kBlankText;
  return text;
}
