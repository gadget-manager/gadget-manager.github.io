// lib/widgets/manage_bodies.dart
//
// ステータス・カテゴリ・購入店・売却先の管理UI（栞の設定画面と同じ形）。
// 行内で絵文字・名前を編集、削除（確認ダイアログ付き）、長押しドラッグで並び替え、最大20件。
// 設定画面ではその場に展開して表示し、登録・編集画面の「✏️ 編集」からは
// [showManageDialog] でポップアップとして同じUIを開く。

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/category_provider.dart';
import '../providers/sale_platform_provider.dart';
import '../providers/status_provider.dart';
import '../utils/app_theme.dart';
import '../utils/responsive_nav.dart';

const int kManageMaxItems = 20;

/// 管理UIをポップアップで開く（PCは幅600pxのダイアログ、スマホは画面遷移）。
/// 閉じたら完了するFutureを返す。
Future<void> showManageDialog(BuildContext context, String title, Widget body) =>
    pushResponsive<void>(
      context,
      Scaffold(
        // 入力欄（背景色つき）が見えるよう、設定画面のカードと同じ白にする
        backgroundColor: Colors.white,
        appBar: AppBar(title: Text(title)),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: body,
        ),
      ),
    );

// ── 種類ごとの管理UI ────────────────────────────────────────────────────────

class StatusManageList extends StatelessWidget {
  const StatusManageList({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<StatusProvider>();
    return EditableItemList(
      items: [
        for (final s in p.statuses)
          EditableItem(id: s.id, emoji: s.emoji, name: s.name,
              deletable: !p.isProtected(s.id)),
      ],
      note: '長押しでドラッグ&ドロップ並び替え。最大$kManageMaxItems件。\n'
          '所有中・購入予定・売却予定・売却済みは一覧の振り分けに使うため削除できません。',
      defaultEmoji: '🏷️',
      nameHint: 'ステータス名（例：修理中）',
      onAdd: p.addStatus,
      onRename: p.renameStatus,
      onRemove: p.removeStatus,
      onReorder: p.reorder,
    );
  }
}

class CategoryManageList extends StatelessWidget {
  const CategoryManageList({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<CategoryProvider>();
    return EditableItemList(
      items: [
        for (final c in p.categories)
          EditableItem(id: c.id, emoji: c.emoji, name: c.name),
      ],
      note: '長押しでドラッグ&ドロップ並び替え。最大$kManageMaxItems件。',
      defaultEmoji: '🗂️',
      nameHint: 'カテゴリ名（例：ドローン）',
      onAdd: p.addCategory,
      onRename: p.renameCategory,
      onRemove: p.removeCategory,
      onReorder: p.reorder,
    );
  }
}

class ShopManageList extends StatelessWidget {
  const ShopManageList({super.key});

  @override
  Widget build(BuildContext context) =>
      _platformList(context.watch<PurchaseShopProvider>(), '購入店名（例：ヨドバシカメラ）');
}

class SalePlatformManageList extends StatelessWidget {
  const SalePlatformManageList({super.key});

  @override
  Widget build(BuildContext context) =>
      _platformList(context.watch<SalePlatformProvider>(), '売却先名（例：メルカリ）');
}

Widget _platformList(SalePlatformProvider p, String hint) => EditableItemList(
      items: [
        for (final s in p.platforms) EditableItem(id: s.id, emoji: s.emoji, name: s.name),
      ],
      note: '長押しでドラッグ&ドロップ並び替え。最大$kManageMaxItems件。',
      defaultEmoji: '🏪',
      nameHint: hint,
      onAdd: p.addPlatform,
      onRename: p.renamePlatform,
      onRemove: p.removePlatform,
      onReorder: p.reorder,
    );

// ── 共通の一覧編集UI ────────────────────────────────────────────────────────

class EditableItem {
  final String id;
  final String emoji;
  final String name;
  final bool deletable;
  const EditableItem({
    required this.id,
    required this.emoji,
    required this.name,
    this.deletable = true,
  });
}

class EditableItemList extends StatefulWidget {
  final List<EditableItem> items;
  final String note;
  final String defaultEmoji;
  final String nameHint;
  final Future<void> Function(String emoji, String name) onAdd;
  final Future<void> Function(String id, String emoji, String name) onRename;
  final Future<void> Function(String id) onRemove;
  final Future<void> Function(int oldIndex, int newIndex) onReorder;

  const EditableItemList({
    super.key,
    required this.items,
    required this.note,
    required this.defaultEmoji,
    required this.nameHint,
    required this.onAdd,
    required this.onRename,
    required this.onRemove,
    required this.onReorder,
  });

  @override
  State<EditableItemList> createState() => _EditableItemListState();
}

class _EditableItemListState extends State<EditableItemList> {
  final _newEmojiCtrl = TextEditingController();
  final _newNameCtrl = TextEditingController();

  @override
  void dispose() {
    _newEmojiCtrl.dispose();
    _newNameCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _add() async {
    final name = _newNameCtrl.text.trim();
    if (name.isEmpty) return;
    if (widget.items.length >= kManageMaxItems) {
      _snack('最大$kManageMaxItems件です');
      return;
    }
    if (widget.items.any((i) => i.name == name)) {
      _snack('「$name」はすでにあります');
      return;
    }
    final emoji = _newEmojiCtrl.text.trim();
    await widget.onAdd(emoji.isEmpty ? widget.defaultEmoji : emoji, name);
    _newEmojiCtrl.clear();
    _newNameCtrl.clear();
  }

  Future<void> _delete(EditableItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('削除の確認',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text('「${item.emoji} ${item.name}」を削除しますか？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('キャンセル')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('削除',
                style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (ok == true) await widget.onRemove(item.id);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: Text(widget.note,
              style: const TextStyle(fontSize: 12, color: Colors.grey, height: 1.5)),
        ),
        ReorderableListView(
          buildDefaultDragHandles: false,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          onReorder: widget.onReorder,
          children: [
            for (final (i, item) in widget.items.indexed)
              _ItemRow(
                key: ValueKey(item.id),
                index: i,
                item: item,
                onChanged: (emoji, name) {
                  // 名前を空にしている途中は反映しない（空の項目を作らない）
                  if (name.trim().isEmpty) return;
                  widget.onRename(item.id,
                      emoji.trim().isEmpty ? item.emoji : emoji.trim(), name.trim());
                },
                onDelete: item.deletable ? () => _delete(item) : null,
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                child: TextField(
                  controller: _newEmojiCtrl,
                  decoration: InputDecoration(
                    hintText: widget.defaultEmoji,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _newNameCtrl,
                  maxLength: 20,
                  buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                  decoration: InputDecoration(
                    hintText: widget.nameHint,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onSubmitted: (_) => _add(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _add,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: const Text('追加',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ItemRow extends StatefulWidget {
  final int index;
  final EditableItem item;
  final void Function(String emoji, String name) onChanged;
  final VoidCallback? onDelete;  // nullなら削除不可

  const _ItemRow({
    super.key,
    required this.index,
    required this.item,
    required this.onChanged,
    required this.onDelete,
  });

  @override
  State<_ItemRow> createState() => _ItemRowState();
}

class _ItemRowState extends State<_ItemRow> {
  late final _emojiCtrl = TextEditingController(text: widget.item.emoji);
  late final _nameCtrl = TextEditingController(text: widget.item.name);

  @override
  void dispose() {
    _emojiCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  void _changed() => widget.onChanged(_emojiCtrl.text, _nameCtrl.text);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            // 長押しでドラッグ開始（入力欄の操作と競合しないよう、つまみ部分で受ける）
            ReorderableDelayedDragStartListener(
              index: widget.index,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                child: Icon(Icons.drag_handle, color: Colors.grey, size: 22),
              ),
            ),
            const SizedBox(width: 4),
            SizedBox(
              width: 52,
              child: TextField(
                controller: _emojiCtrl,
                decoration: const InputDecoration(
                  contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                ),
                onChanged: (_) => _changed(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _nameCtrl,
                maxLength: 20,
                buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                decoration: const InputDecoration(
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                onChanged: (_) => _changed(),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: widget.onDelete,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red.shade400,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: BorderSide(color: Colors.grey.shade300),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              child: const Text('削除', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}
