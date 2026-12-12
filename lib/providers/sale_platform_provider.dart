// lib/providers/sale_platform_provider.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 売却先・購入店の1件（絵文字＋名前）。
class SalePlatform {
  final String id;
  final String emoji;
  final String name;

  const SalePlatform({required this.id, required this.emoji, required this.name});

  String get displayName => '$emoji $name';

  Map<String, dynamic> toJson() => {'id': id, 'emoji': emoji, 'name': name};

  factory SalePlatform.fromJson(Map<String, dynamic> j) =>
      SalePlatform(id: j['id'], emoji: j['emoji'], name: j['name']);
}

const _kDefaultPlatforms = [
  SalePlatform(id: 'mercari',  emoji: '🛒', name: 'メルカリ'),
  SalePlatform(id: 'yahoo',   emoji: '🏷️', name: 'ヤフオク'),
  SalePlatform(id: 'paypay',  emoji: '📱', name: 'PayPayフリマ'),
  SalePlatform(id: 'jimoty',  emoji: '📍', name: 'ジモティー'),
  SalePlatform(id: 'amazon',  emoji: '📦', name: 'Amazon'),
  SalePlatform(id: 'other',   emoji: '🏪', name: 'その他'),
];

/// 売却先の一覧（端末に保存）。購入店も同じ仕組みで [PurchaseShopProvider] が使う。
class SalePlatformProvider extends ChangeNotifier {
  final String _prefsKey;
  List<SalePlatform> _platforms;

  List<SalePlatform> get platforms => _platforms;

  SalePlatformProvider()
      : this.withStorage('sale_platforms', _kDefaultPlatforms);

  SalePlatformProvider.withStorage(this._prefsKey, List<SalePlatform> defaults)
      : _platforms = List.from(defaults) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_prefsKey);
    if (json != null) {
      try {
        final list = (jsonDecode(json) as List)
            .map((e) => SalePlatform.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          _platforms = list;
          notifyListeners();
        }
      } catch (_) {}
    }
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode(_platforms.map((p) => p.toJson()).toList()),
    );
  }

  Future<void> addPlatform(String emoji, String name) async {
    var n = DateTime.now().millisecondsSinceEpoch;
    while (_platforms.any((p) => p.id == '$n')) {
      n++;
    }
    _platforms.add(SalePlatform(id: '$n', emoji: emoji, name: name));
    notifyListeners();
    await _save();
  }

  Future<void> renamePlatform(String id, String emoji, String name) async {
    final idx = _platforms.indexWhere((p) => p.id == id);
    if (idx < 0) return;
    _platforms[idx] = SalePlatform(id: id, emoji: emoji, name: name);
    notifyListeners();
    await _save();
  }

  Future<void> removePlatform(String id) async {
    _platforms.removeWhere((p) => p.id == id);
    notifyListeners();
    await _save();
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    final item = _platforms.removeAt(oldIndex);
    _platforms.insert(newIndex, item);
    notifyListeners();
    await _save();
  }
}

const _kDefaultShops = [
  SalePlatform(id: 'amazon',  emoji: '📦', name: 'Amazon'),
  SalePlatform(id: 'rakuten', emoji: '🛍️', name: '楽天市場'),
  SalePlatform(id: 'yodobashi', emoji: '🏬', name: 'ヨドバシカメラ'),
  SalePlatform(id: 'bic',     emoji: '🏬', name: 'ビックカメラ'),
  SalePlatform(id: 'apple',   emoji: '🍎', name: 'Apple Store'),
  SalePlatform(id: 'mercari', emoji: '🛒', name: 'メルカリ'),
  SalePlatform(id: 'other',   emoji: '🏪', name: 'その他'),
];

/// 購入店の一覧。仕組みは売却先と同じで、保存先と初期値だけが違う。
class PurchaseShopProvider extends SalePlatformProvider {
  PurchaseShopProvider() : super.withStorage('purchase_shops', _kDefaultShops);
}
