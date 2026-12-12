// lib/screens/category_settings_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/category_provider.dart';
import '../utils/app_theme.dart';

class CategorySettingsScreen extends StatelessWidget {
  const CategorySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CategoryProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('🗂️ カテゴリを管理')),
      body: ReorderableListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 4),
              header: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                color: Colors.white,
                child: const Text(
                  'ドラッグで並び替え。組み込みカテゴリは削除不可。',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
              itemCount: provider.categories.length,
              onReorder: (oldIndex, newIndex) =>
                  provider.reorder(oldIndex, newIndex),
              itemBuilder: (context, i) {
                final item = provider.categories[i];
                return ListTile(
                  key: ValueKey(item.id),
                  leading: Text(item.emoji,
                      style: const TextStyle(fontSize: 24)),
                  title: Text(item.name,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  subtitle: item.isBuiltIn
                      ? const Text('組み込み',
                          style: TextStyle(fontSize: 11, color: Colors.grey))
                      : null,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined,
                            size: 20, color: Colors.grey),
                        onPressed: () =>
                            _showEditDialog(context, provider, item),
                      ),
                      if (!item.isBuiltIn)
                        IconButton(
                          icon: const Icon(Icons.delete_outline,
                              size: 20, color: Colors.red),
                          onPressed: () =>
                              _confirmDelete(context, provider, item),
                        ),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Icon(Icons.drag_handle,
                            color: Colors.grey),
                      ),
                    ],
                  ),
                );
              },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddDialog(context, provider),
        backgroundColor: AppColors.accent,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  void _showAddDialog(BuildContext context, CategoryProvider provider) {
    final emojiCtrl = TextEditingController();
    final nameCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('カテゴリを追加'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: emojiCtrl,
              decoration: const InputDecoration(labelText: '絵文字', hintText: '🗂️'),
              maxLength: 4,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'カテゴリ名', hintText: 'ドローン'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル')),
          TextButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              if (name.isNotEmpty) {
                provider.addCategory(
                    emojiCtrl.text.trim().isEmpty
                        ? '🗂️'
                        : emojiCtrl.text.trim(),
                    name);
                Navigator.pop(context);
              }
            },
            child: const Text('追加'),
          ),
        ],
      ),
    );
  }

  void _showEditDialog(
      BuildContext context, CategoryProvider provider, CategoryItem item) {
    final emojiCtrl = TextEditingController(text: item.emoji);
    final nameCtrl = TextEditingController(text: item.name);

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('カテゴリを編集'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: emojiCtrl,
              decoration: const InputDecoration(labelText: '絵文字'),
              maxLength: 4,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'カテゴリ名'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル')),
          TextButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              final emoji = emojiCtrl.text.trim();
              if (name.isNotEmpty) {
                provider.renameCategory(
                    item.id, emoji.isEmpty ? item.emoji : emoji, name);
                Navigator.pop(context);
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(
      BuildContext context, CategoryProvider provider, CategoryItem item) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('削除確認'),
        content: Text('「${item.emoji} ${item.name}」を削除しますか？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル')),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              provider.removeCategory(item.id);
            },
            child: const Text('削除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
