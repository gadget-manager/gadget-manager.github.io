// lib/screens/csv_import_screen.dart
//
// CSV読み込みのプレビュー画面。新規／重複／失敗行を確認してから登録する。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/gadget.dart';
import '../providers/auth_provider.dart';
import '../providers/category_provider.dart';
import '../providers/gadget_provider.dart';
import '../providers/status_provider.dart';
import '../services/gadget_csv.dart';
import '../utils/app_theme.dart';

enum _DuplicateAction { skip, overwrite }

class CsvImportScreen extends StatefulWidget {
  final CsvReadResult result;
  const CsvImportScreen({super.key, required this.result});

  @override
  State<CsvImportScreen> createState() => _CsvImportScreenState();
}

class _CsvImportScreenState extends State<CsvImportScreen> {
  _DuplicateAction _dupAction = _DuplicateAction.skip;
  bool _importing = false;

  // 購入日が空の行は読み込み日を購入日にする（重複判定もこの日付で行う）。

  late final List<CsvGadgetRow> _newRows;
  late final List<(CsvGadgetRow, Gadget)> _dupRows;  // (CSVの行, 既存ガジェット)

  @override
  void initState() {
    super.initState();
    final existing = <String, Gadget>{};
    for (final g in context.read<GadgetProvider>().unfiltered) {
      existing.putIfAbsent(GadgetCsv.duplicateKey(g.name, g.purchaseDate), () => g);
    }
    _newRows = [];
    _dupRows = [];
    for (final row in widget.result.rows) {
      final hit = existing[GadgetCsv.duplicateKey(row.name, row.purchaseDate)];
      if (hit != null) {
        _dupRows.add((row, hit));
      } else {
        _newRows.add(row);
      }
    }
  }

  List<CsvGadgetRow> get _rowsToImport => [
        ..._newRows,
        if (_dupAction == _DuplicateAction.overwrite) ..._dupRows.map((d) => d.$1),
      ];

  // ── カテゴリ・ステータスの名前解決 ─────────────────────

  (GadgetCategory, String?)? _findCategory(CategoryProvider cp, String name) {
    final item = cp.categories.where((c) => c.name == name).firstOrNull;
    if (item != null) {
      final builtIn = item.builtInCategory;
      return builtIn != null ? (builtIn, null) : (GadgetCategory.custom, item.id);
    }
    // 組み込みカテゴリを改名していても、元の名前なら同じカテゴリとみなす
    final byLabel = GadgetCategory.values
        .where((c) => c != GadgetCategory.custom && c.label == name)
        .firstOrNull;
    return byLabel != null ? (byLabel, null) : null;
  }

  (GadgetStatus, String?)? _findStatus(StatusProvider sp, String name) {
    final item = sp.statuses.where((s) => s.name == name).firstOrNull;
    if (item != null) {
      final builtIn = item.builtInStatus;
      return builtIn != null ? (builtIn, null) : (GadgetStatus.custom, item.id);
    }
    final byLabel = GadgetStatus.values
        .where((s) => s != GadgetStatus.custom && s.defaultLabel == name)
        .firstOrNull;
    return byLabel != null ? (byLabel, null) : null;
  }

  Set<String> _missingCategories(CategoryProvider cp) => _rowsToImport
      .map((r) => r.categoryName)
      .whereType<String>()
      .where((n) => _findCategory(cp, n) == null)
      .toSet();

  Set<String> _missingStatuses(StatusProvider sp) => _rowsToImport
      .map((r) => r.statusName)
      .whereType<String>()
      .where((n) => _findStatus(sp, n) == null)
      .toSet();

  // ── 登録 ───────────────────────────────────────

  Future<void> _import() async {
    final uid = context.read<AuthProvider>().uid;
    if (uid == null) return;
    final cp = context.read<CategoryProvider>();
    final sp = context.read<StatusProvider>();
    final gp = context.read<GadgetProvider>();

    setState(() => _importing = true);
    try {
      // 存在しないカテゴリ・ステータスはカスタムとして先に作成する
      for (final name in _missingCategories(cp)) {
        await cp.addCategory('🗂️', name);
      }
      for (final name in _missingStatuses(sp)) {
        await sp.addStatus('🏷️', name);
      }

      final gadgets = [
        for (final row in _newRows) _toGadget(row, cp, sp, null),
        if (_dupAction == _DuplicateAction.overwrite)
          for (final (row, existing) in _dupRows) _toGadget(row, cp, sp, existing),
      ];
      await gp.importGadgets(uid, gadgets);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${gadgets.length}件を登録しました')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _importing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('登録に失敗しました: $e')),
      );
    }
  }

  /// CSVの行からGadgetを作る。existingがあれば上書き：
  /// CSVにない列は既存値を残し、アップロード写真も消さない。
  Gadget _toGadget(
      CsvGadgetRow row, CategoryProvider cp, StatusProvider sp, Gadget? existing) {
    final cols = widget.result.columns;
    T pick<T>(String col, T csvValue, T Function(Gadget) old) =>
        existing != null && !cols.contains(col) ? old(existing) : csvValue;

    final category = row.categoryName != null
        ? _findCategory(cp, row.categoryName!)!
        : (GadgetCategory.other, null);
    final hasSaleCols = cols.contains(CsvCol.salePrice) || cols.contains(CsvCol.saleDate);
    final saleInfo = !hasSaleCols && existing != null
        ? existing.saleInfo
        : row.hasSale
            ? SaleInfo(
                platform:    row.salePlatform ?? existing?.saleInfo?.platform ?? '',
                salePrice:   row.salePrice,
                saleDate:    row.saleDate,
                shippingFee: row.shippingFee ?? 0,
                saleUrl:     existing?.saleInfo?.saleUrl,
                saleMemo:    existing?.saleInfo?.saleMemo,
              )
            : null;
    final status = row.statusName != null
        ? _findStatus(sp, row.statusName!)!
        : existing != null && !cols.contains(CsvCol.status)
            ? (existing.status, existing.customStatus)
            : (saleInfo != null ? GadgetStatus.sold : GadgetStatus.owned, null);

    // 画像：既存の写真は残し、CSVの画像URLが未登録なら先頭に追加（最大5枚）
    final images = [...?existing?.imageUrls];
    if (row.imageUrl != null && !images.contains(row.imageUrl)) {
      images.insert(0, row.imageUrl!);
    }

    return Gadget(
      id:              existing?.id,
      createdAt:       existing?.createdAt,
      name:            row.name,
      manufacturer:    pick(CsvCol.manufacturer, row.manufacturer, (g) => g.manufacturer),
      modelNumber:     pick(CsvCol.modelNumber, row.modelNumber, (g) => g.modelNumber),
      category:        pick(CsvCol.category, category.$1, (g) => g.category),
      customCategory:  pick(CsvCol.category, category.$2, (g) => g.customCategory),
      status:          status.$1,
      customStatus:    status.$2,
      purchasePrice:   pick(CsvCol.purchasePrice, row.purchasePrice, (g) => g.purchasePrice),
      purchaseDate:    pick(CsvCol.purchaseDate, row.purchaseDate, (g) => g.purchaseDate),
      purchaseShop:    pick(CsvCol.purchaseShop, row.purchaseShop, (g) => g.purchaseShop),
      productUrl:      pick(CsvCol.productUrl, row.productUrl, (g) => g.productUrl),
      imageUrls:       images.take(5).toList(),
      // 1枚目が変わらないときだけ、今のサムネイルを使い続ける
      thumbnail:       images.isNotEmpty && images.first == existing?.imageUrls.firstOrNull
          ? existing?.thumbnail
          : null,
      tags:            pick(CsvCol.tags, row.tags, (g) => g.tags),
      rating:          pick(CsvCol.rating, row.rating, (g) => g.rating),
      memo:            pick(CsvCol.memo, row.memo, (g) => g.memo),
      wishReason:      pick(CsvCol.wishReason, row.wishReason, (g) => g.wishReason),
      purchaseTrigger: pick(CsvCol.purchaseTrigger, row.purchaseTrigger, (g) => g.purchaseTrigger),
      saleInfo:        saleInfo,
      // CSVにある列は「不明」の有無をCSVに合わせ、ない列は既存データのまま
      unknownFields: {
        for (final (col, field) in const [
          (CsvCol.purchasePrice, UnknownField.purchasePrice),
          (CsvCol.purchaseDate, UnknownField.purchaseDate),
          (CsvCol.purchaseShop, UnknownField.purchaseShop),
          (CsvCol.salePrice, UnknownField.salePrice),
          (CsvCol.saleDate, UnknownField.saleDate),
          (CsvCol.salePlatform, UnknownField.salePlatform),
        ])
          if (cols.contains(col)
              ? row.unknownFields.contains(field)
              : (existing?.isUnknown(field) ?? false))
            field,
      },
    );
  }

  // ── UI ────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final cp = context.watch<CategoryProvider>();
    final sp = context.watch<StatusProvider>();
    final errors = widget.result.errors;
    final count = _rowsToImport.length;
    final newCats = _missingCategories(cp);
    final newStatuses = _missingStatuses(sp);

    return Scaffold(
      appBar: AppBar(title: const Text('CSVから読み込む')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            _CountTile(label: '新規', count: _newRows.length, color: AppColors.accent),
            const SizedBox(width: 8),
            _CountTile(label: '重複の可能性', count: _dupRows.length, color: AppColors.planBadge),
            const SizedBox(width: 8),
            _CountTile(label: '読み込めない行', count: errors.length, color: AppColors.loss),
          ]),
          const SizedBox(height: 16),

          if (_dupRows.isNotEmpty) ...[
            _Section(
              title: '重複の可能性（名前＋購入日が一致）',
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: SegmentedButton<_DuplicateAction>(
                    segments: const [
                      ButtonSegment(value: _DuplicateAction.skip, label: Text('スキップ')),
                      ButtonSegment(value: _DuplicateAction.overwrite, label: Text('上書き')),
                    ],
                    selected: {_dupAction},
                    onSelectionChanged: _importing
                        ? null
                        : (s) => setState(() => _dupAction = s.first),
                  ),
                ),
                for (final (row, _) in _dupRows)
                  ListTile(
                    dense: true,
                    title: Text(row.name),
                    subtitle: Text(
                        '${row.rowNumber}行目・購入日 ${row.purchaseDate == null ? '—' : GadgetCsv.formatIsoDate(row.purchaseDate!)}'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],

          if (newCats.isNotEmpty || newStatuses.isNotEmpty) ...[
            _Section(
              title: 'カスタムとして新しく作成',
              children: [
                if (newCats.isNotEmpty)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.category_outlined),
                    title: const Text('カテゴリ'),
                    subtitle: Text(newCats.join('、')),
                  ),
                if (newStatuses.isNotEmpty)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.label_outline),
                    title: const Text('ステータス'),
                    subtitle: Text(newStatuses.join('、')),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],

          if (errors.isNotEmpty) ...[
            _Section(
              title: '読み込めない行（登録されません）',
              children: [
                for (final e in errors)
                  ListTile(
                    dense: true,
                    leading: Text('${e.rowNumber}行目',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: AppColors.loss)),
                    title: Text(e.reason),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],

          if (widget.result.rows.any((r) => r.purchaseDate == null))
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: Text('※ 購入日が空の行は、今日の日付で登録されます。',
                  style: TextStyle(fontSize: 12, color: Colors.grey)),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ElevatedButton(
            onPressed: count == 0 || _importing ? null : _import,
            child: _importing
                ? const SizedBox(
                    height: 20, width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(count == 0 ? '登録できる行がありません' : '$count件を登録する'),
          ),
        ),
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _CountTile({required this.label, required this.count, required this.color});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(children: [
            Text('$count件',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(height: 4),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ]),
        ),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(title,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: Colors.grey)),
          ),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(children: children),
          ),
        ],
      );
}
