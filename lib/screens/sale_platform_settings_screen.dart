// lib/screens/sale_platform_settings_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sale_platform_provider.dart';
import '../utils/app_theme.dart';

class SalePlatformSettingsScreen extends StatelessWidget {
  const SalePlatformSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SalePlatformProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('🏪 売却先を管理')),
      body: provider.platforms.isEmpty
          ? const Center(child: Text('売却先がありません'))
          : ReorderableListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: provider.platforms.length,
              onReorder: (oldIndex, newIndex) =>
                  provider.reorder(oldIndex, newIndex),
              itemBuilder: (context, i) {
                final p = provider.platforms[i];
                return ListTile(
                  key: ValueKey(p.id),
                  leading: Text(p.emoji,
                      style: const TextStyle(fontSize: 26)),
                  title: Text(p.name,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red, size: 20),
                        onPressed: () =>
                            _confirmDelete(context, provider, p),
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
        onPressed: () => _showAddDialog(context),
        backgroundColor: AppColors.accent,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  void _confirmDelete(
      BuildContext context, SalePlatformProvider provider, SalePlatform p) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('削除確認'),
        content: Text('「${p.emoji} ${p.name}」を削除しますか？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル')),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              provider.removePlatform(p.id);
            },
            child:
                const Text('削除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showAddDialog(BuildContext context) {
    final emojiCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final provider = context.read<SalePlatformProvider>();

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('売却先を追加'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: emojiCtrl,
              decoration: const InputDecoration(
                labelText: '絵文字',
                hintText: '🛒',
              ),
              maxLength: 4,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'プラットフォーム名',
                hintText: 'メルカリ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル')),
          TextButton(
            onPressed: () {
              final emoji = emojiCtrl.text.trim();
              final name = nameCtrl.text.trim();
              if (name.isNotEmpty) {
                provider.addPlatform(
                    emoji.isEmpty ? '🏪' : emoji, name);
                Navigator.pop(context);
              }
            },
            child: const Text('追加'),
          ),
        ],
      ),
    );
  }
}
