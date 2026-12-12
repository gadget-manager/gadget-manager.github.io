// lib/screens/search_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/gadget_provider.dart';
import '../utils/app_theme.dart';
import '../utils/responsive_nav.dart';
import '../widgets/gadget_card.dart';
import 'detail_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gp = context.watch<GadgetProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('🔍 検索')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _ctrl,
              autofocus: false,
              decoration: InputDecoration(
                hintText: '商品名・店舗名・タグで検索',
                prefixIcon: const Icon(Icons.search, color: Colors.grey),
                suffixIcon: _ctrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _ctrl.clear();
                          gp.setSearch('');
                        },
                      )
                    : null,
              ),
              onChanged: gp.setSearch,
            ),
          ),
          Expanded(
            child: gp.gadgets.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('🔍', style: TextStyle(fontSize: 48)),
                        const SizedBox(height: 12),
                        Text(
                          gp.searchQuery.isEmpty ? 'キーワードを入力してください' : '「${gp.searchQuery}」に一致するガジェットはありません',
                          style: const TextStyle(color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 80),
                    itemCount: gp.gadgets.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final g = gp.gadgets[i];
                      return GadgetCard(
                        gadget: g,
                        amountVisible: gp.amountVisible,
                        onTap: () => pushResponsive<void>(
                            context, DetailScreen(gadget: g)),
                        onDelete: () {},
                        onSell: () {},
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
