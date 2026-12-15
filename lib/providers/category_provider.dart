// lib/providers/category_provider.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/gadget.dart';

class CategoryItem {
  final String id;
  final String emoji;
  final String name;
  final bool isBuiltIn;

  const CategoryItem({
    required this.id,
    required this.emoji,
    required this.name,
    this.isBuiltIn = false,
  });

  GadgetCategory? get builtInCategory {
    switch (id) {
      case 'smartphone': return GadgetCategory.smartphone;
      case 'pc':         return GadgetCategory.pc;
      case 'audio':      return GadgetCategory.audio;
      case 'game':       return GadgetCategory.game;
      case 'camera':     return GadgetCategory.camera;
      case 'tablet':     return GadgetCategory.tablet;
      case 'wearable':   return GadgetCategory.wearable;
      case 'other':      return GadgetCategory.other;
      default:           return null;
    }
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'emoji': emoji, 'name': name, 'isBuiltIn': isBuiltIn};

  factory CategoryItem.fromJson(Map<String, dynamic> j) => CategoryItem(
    id:        j['id'],
    emoji:     j['emoji'] ?? '',
    name:      j['name'] ?? '',
    isBuiltIn: j['isBuiltIn'] ?? false,
  );
}

const _kDefaultCategories = [
  CategoryItem(id: 'smartphone', emoji: '📱', name: 'スマホ',       isBuiltIn: true),
  CategoryItem(id: 'pc',         emoji: '💻', name: 'PC',           isBuiltIn: true),
  CategoryItem(id: 'audio',      emoji: '🎧', name: 'オーディオ',   isBuiltIn: true),
  CategoryItem(id: 'game',       emoji: '🎮', name: 'ゲーム',       isBuiltIn: true),
  CategoryItem(id: 'camera',     emoji: '📷', name: 'カメラ',       isBuiltIn: true),
  CategoryItem(id: 'tablet',     emoji: '📟', name: 'タブレット',   isBuiltIn: true),
  CategoryItem(id: 'wearable',   emoji: '⌚', name: 'ウェアラブル', isBuiltIn: true),
  CategoryItem(id: 'other',      emoji: '📦', name: 'その他',       isBuiltIn: true),
];

class CategoryProvider extends ChangeNotifier {
  List<CategoryItem> _categories = List.from(_kDefaultCategories);

  List<CategoryItem> get categories => _categories;

  CategoryProvider() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('gadget_categories');
    if (json != null) {
      try {
        final list = (jsonDecode(json) as List)
            .map((e) => CategoryItem.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          _categories = list;
          notifyListeners();
        }
      } catch (_) {}
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'gadget_categories',
      jsonEncode(_categories.map((c) => c.toJson()).toList()),
    );
  }

  Future<CategoryItem> addCategory(String emoji, String name) async {
    // CSV読み込みで連続作成してもIDが重複しないよう、既存IDと被れば進める。
    var n = DateTime.now().millisecondsSinceEpoch;
    while (_categories.any((c) => c.id == '$n')) {
      n++;
    }
    final item = CategoryItem(id: '$n', emoji: emoji, name: name);
    _categories.add(item);
    notifyListeners();
    await _save();
    return item;
  }

  Future<void> removeCategory(String id) async {
    _categories.removeWhere((c) => c.id == id);
    notifyListeners();
    await _save();
  }

  Future<void> renameCategory(String id, String newEmoji, String newName) async {
    final idx = _categories.indexWhere((c) => c.id == id);
    if (idx < 0) return;
    final old = _categories[idx];
    _categories[idx] = CategoryItem(
      id: old.id, emoji: newEmoji, name: newName, isBuiltIn: old.isBuiltIn);
    notifyListeners();
    await _save();
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    final item = _categories.removeAt(oldIndex);
    _categories.insert(newIndex, item);
    notifyListeners();
    await _save();
  }

  /// 表示用の絵文字と名前。カスタムカテゴリは設定した名前・アイコンを使い、
  /// 見つからない場合（この端末に設定がない等）は列挙型の既定値で表示する。
  ({String emoji, String name}) displayOf(GadgetCategory category, String? customCategoryId) {
    final item = itemFor(category, customCategoryId);
    return (
      emoji: (item?.emoji.isNotEmpty ?? false) ? item!.emoji : category.emoji,
      name:  (item?.name.isNotEmpty ?? false) ? item!.name : category.label,
    );
  }

  ({String emoji, String name}) displayFor(Gadget g) =>
      displayOf(g.category, g.customCategory);

  /// GadgetのcategoryとcustomCategoryからCategoryItemを取得
  CategoryItem? itemFor(GadgetCategory category, String? customCategoryId) {
    if (category == GadgetCategory.custom) {
      return _categories.where((c) => c.id == customCategoryId).firstOrNull;
    }
    final catId = _idFor(category);
    return _categories.where((c) => c.id == catId).firstOrNull;
  }

  static String _idFor(GadgetCategory category) {
    switch (category) {
      case GadgetCategory.smartphone: return 'smartphone';
      case GadgetCategory.pc:         return 'pc';
      case GadgetCategory.audio:      return 'audio';
      case GadgetCategory.game:       return 'game';
      case GadgetCategory.camera:     return 'camera';
      case GadgetCategory.tablet:     return 'tablet';
      case GadgetCategory.wearable:   return 'wearable';
      case GadgetCategory.other:      return 'other';
      case GadgetCategory.custom:     return '';
    }
  }
}
