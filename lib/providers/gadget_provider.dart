// lib/providers/gadget_provider.dart

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/gadget.dart';
import '../utils/image_compress.dart';

enum SortType { manual, newest, oldest, title, model }

extension SortTypeLabel on SortType {
  String get label {
    switch (this) {
      case SortType.manual: return '手動順';
      case SortType.newest: return '新しい順';
      case SortType.oldest: return '古い順';
      case SortType.title:  return 'タイトル順';
      case SortType.model:  return '機種順';
    }
  }
}

class GadgetProvider extends ChangeNotifier {
  final FirebaseFirestore _db;

  // dbはテストで差し替えるための引数。通常は省略する。
  GadgetProvider({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  List<Gadget> _gadgets = [];
  bool _loading = false;   // 初期データ読み込み中フラグ（ホーム画面のスピナー用）
  bool _saving = false;    // 保存（追加・更新）処理中フラグ（保存ボタンのスピナー用）
  bool _amountVisible = true;         // 金額表示切替
  SortType _sortType = SortType.newest;
  GadgetCategory? _filterCategory;    // nullで全件
  String _searchQuery = '';

  List<Gadget> get gadgets => _filtered();
  List<Gadget> get unfiltered => List<Gadget>.from(_gadgets);
  bool get loading => _loading;
  bool get saving => _saving;
  bool get amountVisible => _amountVisible;
  SortType get sortType => _sortType;
  GadgetCategory? get filterCategory => _filterCategory;
  String get searchQuery => _searchQuery;

  // ── 統計 ──────────────────────────────────────────
  int get totalOwned =>
      _gadgets.where((g) => g.status == GadgetStatus.owned).length;

  // 金額が不明・未入力のものは合計から除く
  int get totalPurchaseAmount =>
      _gadgets.fold(0, (sum, g) => sum + (g.purchasePrice ?? 0));

  int get totalProfit =>
      _gadgets.where((g) => g.profit != null).fold(0, (sum, g) => sum + g.profit!);

  // ── 初期化 ────────────────────────────────────────
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;

  Future<void> init(String uid) async {
    // ログアウト→別アカウントでログインし直した時に、前の購読が残らないようにする
    await _sub?.cancel();
    _gadgets = [];
    _loading = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    _amountVisible = prefs.getBool('amountVisible') ?? true;

    _sub = _db
        .collection('users')
        .doc(uid)
        .collection('gadgets')
        .snapshots()
        .listen((snap) {
      _gadgets = snap.docs.map((d) => Gadget.fromDoc(d)).toList();
      _loading = false;
      notifyListeners();
    }, onError: (Object e) {
      // Firestoreの購読が初回スナップショット前に失敗した場合、
      // スピナーが解除されず残り続けるのを防ぐ。
      _loading = false;
      notifyListeners();
    });
  }

  /// ログアウト時に購読を止め、前のユーザーのデータを消す。
  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _gadgets = [];
  }

  // ── フィルタ・ソート ──────────────────────────────
  List<Gadget> _filtered() {
    var list = List<Gadget>.from(_gadgets);

    // カテゴリフィルタ
    if (_filterCategory != null) {
      list = list.where((g) => g.category == _filterCategory).toList();
    }

    // 検索
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((g) =>
        g.name.toLowerCase().contains(q) ||
        g.purchaseShop.toLowerCase().contains(q) ||
        g.tags.any((t) => t.toLowerCase().contains(q))
      ).toList();
    }

    return applySort(list);
  }

  // 現在のソート設定を任意のリストに適用する（購入予定・売却タブ等、
  // カテゴリフィルタを無視する画面でも同じソート順を反映できるように公開）。
  /// 購入日順の比較。日付が不明・未入力のものは常に後ろ
  static int _byDate(DateTime? a, DateTime? b, {required bool desc}) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return desc ? b.compareTo(a) : a.compareTo(b);
  }

  List<Gadget> applySort(List<Gadget> list) {
    final sorted = List<Gadget>.from(list);
    if (_sortType == SortType.manual) return sorted;
    sorted.sort((a, b) {
      switch (_sortType) {
        case SortType.manual:
          return 0;
        case SortType.newest:
          return _byDate(a.purchaseDate, b.purchaseDate, desc: true);
        case SortType.oldest:
          return _byDate(a.purchaseDate, b.purchaseDate, desc: false);
        case SortType.title:
          return a.name.compareTo(b.name);
        case SortType.model:
          final c = a.category.index.compareTo(b.category.index);
          return c != 0 ? c : a.name.compareTo(b.name);
      }
    });
    return sorted;
  }

  void setSort(SortType type) {
    _sortType = type;
    notifyListeners();
  }

  void setFilterCategory(GadgetCategory? cat) {
    _filterCategory = cat;
    notifyListeners();
  }

  void setSearch(String q) {
    _searchQuery = q;
    notifyListeners();
  }

  Future<void> toggleAmountVisible() async {
    _amountVisible = !_amountVisible;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('amountVisible', _amountVisible);
    notifyListeners();
  }

  // ── CRUD ─────────────────────────────────────────
  Future<void> addGadget(String uid, Gadget gadget, List<Uint8List> imageFiles) async {
    _saving = true;
    notifyListeners();
    try {
      final g = await _withImages(gadget, _encodeImages(imageFiles));
      await _db
          .collection('users').doc(uid)
          .collection('gadgets')
          .add(g.toMap())
          .timeout(const Duration(seconds: 20));
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<void> updateGadget(String uid, Gadget gadget, List<Uint8List> newImageFiles) async {
    _saving = true;
    notifyListeners();
    try {
      final newEncoded = _encodeImages(newImageFiles);
      final allImages = [...gadget.imageUrls, ...newEncoded];
      final g = await _withImages(gadget, allImages.take(5).toList());
      await _db
          .collection('users').doc(uid)
          .collection('gadgets')
          .doc(g.id)
          .update(g.toMap())
          .timeout(const Duration(seconds: 20));
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  /// CSV読み込み用の一括登録。idがあるものは上書き、ないものは新規追加。
  Future<void> importGadgets(String uid, List<Gadget> gadgets) async {
    _saving = true;
    notifyListeners();
    try {
      final col = _db.collection('users').doc(uid).collection('gadgets');
      // Firestoreのバッチは1回500件までなので分割する。
      for (var i = 0; i < gadgets.length; i += 400) {
        final batch = _db.batch();
        for (final g in gadgets.skip(i).take(400)) {
          final ref = g.id != null ? col.doc(g.id) : col.doc();
          batch.set(ref, g.toMap());
        }
        await batch.commit().timeout(const Duration(seconds: 30));
      }
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<void> deleteGadget(String uid, Gadget gadget) async {
    // 新しい画像はFirestoreドキュメントにBase64で埋め込まれているため、ドキュメント削除で消える。
    // 以前の版でFirebase Storageに上げた画像（URL）は個別に削除する。
    await _deleteStorageImages(gadget.imageUrls);
    await _db
        .collection('users').doc(uid)
        .collection('gadgets')
        .doc(gadget.id)
        .delete();
  }

  Future<void> recordSale(String uid, Gadget gadget, SaleInfo saleInfo) async {
    final updated = gadget.copyWith(
      status:   GadgetStatus.sold,
      saleInfo: saleInfo,
    );
    await _db
        .collection('users').doc(uid)
        .collection('gadgets')
        .doc(gadget.id)
        .update(updated.toMap());
  }

  /// Firebase StorageのURLの画像を削除する（失敗してもガジェットの削除は続ける）。
  Future<void> _deleteStorageImages(List<String> urls) async {
    final storageUrls = urls.where((u) =>
        u.startsWith('gs://') ||
        (u.startsWith('https://') &&
            (u.contains('firebasestorage.googleapis.com') ||
                u.contains('.firebasestorage.app'))));
    for (final url in storageUrls) {
      try {
        await FirebaseStorage.instance.refFromURL(url).delete()
            .timeout(const Duration(seconds: 10));
      } catch (e) {
        // 既に無い・権限がない等。ドキュメント削除は止めない。
        debugPrint('storage delete failed: $url $e');
      }
    }
  }

  // ── 画像エンコード（Base64。Firebase Storageは使用しない）──────
  List<String> _encodeImages(List<Uint8List> files) =>
      files.map(base64Encode).toList();

  /// 写真を1ドキュメントの上限（1MB）に収め、一覧用のサムネイルを付ける。
  Future<Gadget> _withImages(Gadget gadget, List<String> images) async {
    // 文字などの項目の分と余裕を引いた残りが、写真に使える量
    final base = _approxBytes(gadget.copyWith(imageUrls: const []).toMap());
    final budget = 1048576 - 8 * 1024 - base;

    var thumb = images.isEmpty ? null : gadget.thumbnail;
    if (thumb == null && images.isNotEmpty && !images.first.startsWith('http')) {
      try {
        final bytes = await makeThumbnail(base64Decode(images.first));
        if (bytes != null) thumb = base64Encode(bytes);
      } catch (e) {
        debugPrint('thumbnail failed: $e');  // 一覧では元の写真を表示する
      }
    }
    final fitted = await fitImages(images, budget - (thumb?.length ?? 0));
    return gadget.copyWith(imageUrls: fitted, thumbnail: thumb);
  }

  /// Firestoreに保存したときのおおよそのサイズ（バイト）
  static int _approxBytes(Object? v) => switch (v) {
        String s => utf8.encode(s).length + 1,
        Map m => m.entries.fold(0, (n, e) => n + _approxBytes(e.key) + _approxBytes(e.value)),
        Iterable l => l.fold(0, (n, e) => n + _approxBytes(e)),
        _ => 16,
      };
}
