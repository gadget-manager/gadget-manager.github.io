// lib/providers/status_provider.dart

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/gadget.dart';

class StatusItem {
  final String id;
  final String emoji;
  final String name;
  final bool isBuiltIn;

  const StatusItem({
    required this.id,
    required this.emoji,
    required this.name,
    this.isBuiltIn = false,
  });

  GadgetStatus? get builtInStatus {
    switch (id) {
      case 'owned':      return GadgetStatus.owned;
      case 'sold':       return GadgetStatus.sold;
      case 'planToSell': return GadgetStatus.planToSell;
      case 'wanted':     return GadgetStatus.wanted;
      case 'planToBuy':  return GadgetStatus.planToBuy;
      case 'cancelled':  return GadgetStatus.cancelled;
      case 'pastOwned':  return GadgetStatus.pastOwned;
      default:           return null;
    }
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'emoji': emoji, 'name': name, 'isBuiltIn': isBuiltIn};

  factory StatusItem.fromJson(Map<String, dynamic> j) => StatusItem(
    id:        j['id'],
    emoji:     j['emoji'] ?? '',
    name:      j['name'] ?? '',
    isBuiltIn: j['isBuiltIn'] ?? false,
  );
}

const _kDefaultStatuses = [
  StatusItem(id: 'wanted',     emoji: '💗',  name: '欲しい',      isBuiltIn: true),
  StatusItem(id: 'planToBuy',  emoji: '🛍️', name: '購入予定',     isBuiltIn: true),
  StatusItem(id: 'cancelled',  emoji: '❌',  name: '購入見送り',   isBuiltIn: true),
  StatusItem(id: 'owned',      emoji: '✅',  name: '所有中',      isBuiltIn: true),
  StatusItem(id: 'planToSell', emoji: '📦',  name: '売却予定',     isBuiltIn: true),
  StatusItem(id: 'sold',       emoji: '💰',  name: '売却済み',     isBuiltIn: true),
  StatusItem(id: 'pastOwned',  emoji: '🗃️', name: '過去に持ってた', isBuiltIn: true),
];

class StatusProvider extends ChangeNotifier {
  // 一覧・購入予定・売却タブの振り分けに必須のため削除不可のステータス。
  // 追加した組み込みステータスは、保存済みの一覧に無ければ読み込み時に足される。
  static const _protectedIds = {'owned', 'planToBuy', 'planToSell', 'sold', 'pastOwned'};

  List<StatusItem> _statuses = List.from(_kDefaultStatuses);

  List<StatusItem> get statuses => _statuses;

  bool isProtected(String id) => _protectedIds.contains(id);

  StatusProvider() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('gadget_statuses');
    if (json != null) {
      try {
        final list = (jsonDecode(json) as List)
            .map((e) => StatusItem.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          _statuses = list;
        }
      } catch (_) {}
    }
    final restored = _restoreProtectedStatuses();
    notifyListeners();
    if (restored) await _save();
  }

  // 以前削除できてしまった保護対象ステータスが欠けていれば復元する。
  bool _restoreProtectedStatuses() {
    var changed = false;
    for (final defaultItem in _kDefaultStatuses) {
      if (_protectedIds.contains(defaultItem.id) &&
          !_statuses.any((s) => s.id == defaultItem.id)) {
        _statuses.add(defaultItem);
        changed = true;
      }
    }
    return changed;
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      'gadget_statuses',
      jsonEncode(_statuses.map((s) => s.toJson()).toList()),
    );
  }

  Future<StatusItem> addStatus(String emoji, String name) async {
    // CSV読み込みで連続作成してもIDが重複しないよう、既存IDと被れば進める。
    var n = DateTime.now().millisecondsSinceEpoch;
    while (_statuses.any((c) => c.id == '$n')) {
      n++;
    }
    final item = StatusItem(id: '$n', emoji: emoji, name: name);
    _statuses.add(item);
    notifyListeners();
    await _save();
    return item;
  }

  Future<void> removeStatus(String id) async {
    if (_protectedIds.contains(id)) return;
    _statuses.removeWhere((s) => s.id == id);
    notifyListeners();
    await _save();
  }

  Future<void> renameStatus(String id, String newEmoji, String newName) async {
    final idx = _statuses.indexWhere((s) => s.id == id);
    if (idx < 0) return;
    final old = _statuses[idx];
    _statuses[idx] = StatusItem(
      id: old.id, emoji: newEmoji, name: newName, isBuiltIn: old.isBuiltIn);
    notifyListeners();
    await _save();
  }

  Future<void> reorder(int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex--;
    final item = _statuses.removeAt(oldIndex);
    _statuses.insert(newIndex, item);
    notifyListeners();
    await _save();
  }

  // gadgetのstatusとcustomStatusからStatusItemを取得
  StatusItem? itemFor(GadgetStatus status, String? customStatusId) {
    if (status == GadgetStatus.custom) {
      return _statuses.where((s) => s.id == customStatusId).firstOrNull;
    }
    final statusId = _idFor(status);
    return _statuses.where((s) => s.id == statusId).firstOrNull;
  }

  static String _idFor(GadgetStatus status) {
    switch (status) {
      case GadgetStatus.owned:      return 'owned';
      case GadgetStatus.sold:       return 'sold';
      case GadgetStatus.planToSell: return 'planToSell';
      case GadgetStatus.wanted:     return 'wanted';
      case GadgetStatus.planToBuy:  return 'planToBuy';
      case GadgetStatus.cancelled:  return 'cancelled';
      case GadgetStatus.pastOwned:  return 'pastOwned';
      case GadgetStatus.custom:     return '';
    }
  }
}
