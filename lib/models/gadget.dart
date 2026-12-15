// lib/models/gadget.dart

import 'package:cloud_firestore/cloud_firestore.dart';

enum GadgetStatus {
  owned,
  sold,
  planToSell,
  wanted,
  planToBuy,
  cancelled,  // 購入見送り
  custom,
  pastOwned,  // 過去に持ってた（売った記録がない・経緯不明）
  // ※Firestoreにはindexで保存しているので、追加は必ず末尾に
}

extension GadgetStatusExt on GadgetStatus {
  String get defaultLabel {
    switch (this) {
      case GadgetStatus.owned:      return '所有中';
      case GadgetStatus.sold:       return '売却済';
      case GadgetStatus.planToSell: return '売却予定';
      case GadgetStatus.wanted:     return '欲しい';
      case GadgetStatus.planToBuy:  return '購入予定';
      case GadgetStatus.cancelled:  return '購入見送り';
      case GadgetStatus.custom:     return 'カスタム';
      case GadgetStatus.pastOwned:  return '過去に持ってた';
    }
  }

  String get defaultEmoji {
    switch (this) {
      case GadgetStatus.owned:      return '✅';
      case GadgetStatus.sold:       return '💰';
      case GadgetStatus.planToSell: return '📦';
      case GadgetStatus.wanted:     return '💗';
      case GadgetStatus.planToBuy:  return '🛍️';
      case GadgetStatus.cancelled:  return '❌';
      case GadgetStatus.custom:     return '🏷️';
      case GadgetStatus.pastOwned:  return '🗃️';
    }
  }
}

enum GadgetCategory {
  smartphone, pc, audio, game, camera, tablet, wearable, other, custom,
}

extension GadgetCategoryExt on GadgetCategory {
  String get label {
    switch (this) {
      case GadgetCategory.smartphone: return 'スマホ';
      case GadgetCategory.pc:         return 'PC';
      case GadgetCategory.audio:      return 'オーディオ';
      case GadgetCategory.game:       return 'ゲーム';
      case GadgetCategory.camera:     return 'カメラ';
      case GadgetCategory.tablet:     return 'タブレット';
      case GadgetCategory.wearable:   return 'ウェアラブル';
      case GadgetCategory.other:      return 'その他';
      case GadgetCategory.custom:     return 'カスタム';
    }
  }

  String get emoji {
    switch (this) {
      case GadgetCategory.smartphone: return '📱';
      case GadgetCategory.pc:         return '💻';
      case GadgetCategory.audio:      return '🎧';
      case GadgetCategory.game:       return '🎮';
      case GadgetCategory.camera:     return '📷';
      case GadgetCategory.tablet:     return '📟';
      case GadgetCategory.wearable:   return '⌚';
      case GadgetCategory.other:      return '📦';
      case GadgetCategory.custom:     return '🗂️';
    }
  }
}

/// 「不明」として記録された項目のキー（Gadget.unknownFields に入る）。
/// 値そのものは null で保存し、未入力（null かつ不明でない）と区別する。
class UnknownField {
  static const purchasePrice = 'purchasePrice';
  static const purchaseDate  = 'purchaseDate';
  static const purchaseShop  = 'purchaseShop';
  static const salePrice     = 'salePrice';
  static const saleDate      = 'saleDate';
  static const salePlatform  = 'salePlatform';
  static const sale = {salePrice, saleDate, salePlatform};
}

/// 旧データは未入力の金額を0で保存していたので、0は未入力（null）として読む。
int? _readAmount(dynamic v) {
  final n = (v as num?)?.toInt();
  return (n == null || n == 0) ? null : n;
}

class SaleInfo {
  final String platform;     // 空文字は未入力
  final int? salePrice;      // null は未入力 or 不明
  final DateTime? saleDate;  // null は未入力 or 不明
  final int shippingFee;
  final String? saleUrl;
  final String? saleMemo;

  SaleInfo({
    this.platform = '',
    this.salePrice,
    this.saleDate,
    this.shippingFee = 0,
    this.saleUrl,
    this.saleMemo,
  });

  /// 売却額から送料・手数料を引いた額（売却額が不明・未入力ならnull）
  int? get netProfit => salePrice == null ? null : salePrice! - shippingFee;

  Map<String, dynamic> toMap() => {
    'platform':    platform,
    'salePrice':   salePrice,
    'saleDate':    saleDate == null ? null : Timestamp.fromDate(saleDate!),
    'shippingFee': shippingFee,
    'saleUrl':     saleUrl,
    'saleMemo':    saleMemo,
  };

  /// [fallbackDate]: 売却日の項目自体がない古いデータ用の代用日（更新日など）。
  /// 項目があって null の場合は、未入力・不明として null のまま読む。
  factory SaleInfo.fromMap(Map<String, dynamic> map, {DateTime? fallbackDate}) => SaleInfo(
    platform:    map['platform'] ?? '',
    salePrice:   _readAmount(map['salePrice']),
    saleDate:    map.containsKey('saleDate')
                     ? (map['saleDate'] as Timestamp?)?.toDate()
                     : fallbackDate,
    shippingFee: map['shippingFee'] ?? 0,
    saleUrl:     map['saleUrl'],
    saleMemo:    map['saleMemo'],
  );
}

class Gadget {
  final String? id;
  final String name;
  final String? manufacturer;         // メーカー
  final String? modelNumber;          // 型番
  final GadgetCategory category;
  final String? customCategory;       // カスタムカテゴリのID
  final GadgetStatus status;
  final String? customStatus;         // カスタムステータスのID（status==custom時）
  final int? purchasePrice;           // null は未入力 or 不明
  final DateTime? purchaseDate;       // null は未入力 or 不明
  final String purchaseShop;          // 空文字は未入力
  final String? productUrl;
  final List<String> imageUrls;
  final String? thumbnail;            // 1枚目の写真のサムネイル（Base64・一覧カード用。なければnull）
  final List<String> tags;
  final int rating;                   // 評価（0〜5。0は未評価）
  final String? memo;
  final String? wishReason;           // 欲しいと思った理由
  final String? purchaseTrigger;      // 購入のきっかけ
  final SaleInfo? saleInfo;
  final DateTime createdAt;
  final DateTime? updatedAt;          // 最終更新日（追加前のデータはnull）
  final Set<String> unknownFields;    // 「不明」とした項目（UnknownField）

  Gadget({
    this.id,
    required this.name,
    this.manufacturer,
    this.modelNumber,
    required this.category,
    this.customCategory,
    required this.status,
    this.customStatus,
    this.purchasePrice,
    this.purchaseDate,
    this.purchaseShop = '',
    this.productUrl,
    this.imageUrls = const [],
    this.thumbnail,
    this.tags = const [],
    this.rating = 0,
    this.memo,
    this.wishReason,
    this.purchaseTrigger,
    this.saleInfo,
    DateTime? createdAt,
    this.updatedAt,
    this.unknownFields = const {},
  }) : createdAt = createdAt ?? DateTime.now();

  /// 一覧カードに出す画像。サムネイルがなければ1枚目の写真（写真なしはnull）
  String? get listImage => imageUrls.isEmpty ? null : thumbnail ?? imageUrls.first;

  bool isUnknown(String field) => unknownFields.contains(field);

  /// 収益（売却額 − 送料手数料 − 購入額）。どちらかが不明・未入力ならnull。
  int? get profit {
    final net = saleInfo?.netProfit;
    if (net == null || purchasePrice == null) return null;
    return net - purchasePrice!;
  }

  Map<String, dynamic> toMap() => {
    'name':            name,
    'manufacturer':    manufacturer,
    'modelNumber':     modelNumber,
    'category':        category.index,
    'customCategory':  customCategory,
    'status':          status.index,
    'customStatus':    customStatus,
    'purchasePrice':   purchasePrice,
    'purchaseDate':    purchaseDate == null ? null : Timestamp.fromDate(purchaseDate!),
    'purchaseShop':    purchaseShop,
    'productUrl':      productUrl,
    'imageUrls':       imageUrls,
    'thumbnail':       imageUrls.isEmpty ? null : thumbnail,
    'tags':            tags,
    'rating':          rating,
    'memo':            memo,
    'wishReason':      wishReason,
    'purchaseTrigger': purchaseTrigger,
    'saleInfo':        saleInfo?.toMap(),
    'createdAt':       Timestamp.fromDate(createdAt),
    'updatedAt':       Timestamp.now(),
    'unknownFields':   unknownFields.toList()..sort(),
  };

  factory Gadget.fromDoc(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    final statusIdx = d['status'] as int? ?? 0;
    final status = statusIdx < GadgetStatus.values.length
        ? GadgetStatus.values[statusIdx]
        : GadgetStatus.owned;
    final catIdx = d['category'] as int? ?? 0;
    final category = catIdx < GadgetCategory.values.length
        ? GadgetCategory.values[catIdx]
        : GadgetCategory.other;
    final createdAt = (d['createdAt'] as Timestamp).toDate();
    final updatedAt = (d['updatedAt'] as Timestamp?)?.toDate();
    return Gadget(
      id:              doc.id,
      name:            d['name'] ?? '',
      manufacturer:    d['manufacturer'],
      modelNumber:     d['modelNumber'],
      category:        category,
      customCategory:  d['customCategory'],
      status:          status,
      customStatus:    d['customStatus'],
      purchasePrice:   _readAmount(d['purchasePrice']),
      purchaseDate:    (d['purchaseDate'] as Timestamp?)?.toDate(),
      purchaseShop:    d['purchaseShop'] ?? '',
      productUrl:      d['productUrl'],
      imageUrls:       List<String>.from(d['imageUrls'] ?? []),
      thumbnail:       d['thumbnail'] as String?,
      tags:            List<String>.from(d['tags'] ?? []),
      // 評価追加前のデータはratingが無いので0（未評価）として読む
      rating:          ((d['rating'] as num?)?.toInt() ?? 0).clamp(0, 5),
      memo:            d['memo'],
      wishReason:      d['wishReason'],
      purchaseTrigger: d['purchaseTrigger'],
      saleInfo:        d['saleInfo'] != null
                         ? SaleInfo.fromMap(d['saleInfo'],
                             fallbackDate: updatedAt ?? createdAt)
                         : null,
      createdAt:       createdAt,
      updatedAt:       updatedAt,
      unknownFields:   Set<String>.from(d['unknownFields'] ?? const []),
    );
  }

  Gadget copyWith({
    String? id,
    String? name,
    String? manufacturer,
    String? modelNumber,
    GadgetCategory? category,
    String? customCategory,
    GadgetStatus? status,
    String? customStatus,
    int? purchasePrice,
    DateTime? purchaseDate,
    String? purchaseShop,
    String? productUrl,
    List<String>? imageUrls,
    String? thumbnail,
    List<String>? tags,
    int? rating,
    String? memo,
    String? wishReason,
    String? purchaseTrigger,
    SaleInfo? saleInfo,
    Set<String>? unknownFields,
  }) => Gadget(
    id:              id ?? this.id,
    name:            name ?? this.name,
    manufacturer:    manufacturer ?? this.manufacturer,
    modelNumber:     modelNumber ?? this.modelNumber,
    category:        category ?? this.category,
    customCategory:  customCategory ?? this.customCategory,
    status:          status ?? this.status,
    customStatus:    customStatus ?? this.customStatus,
    purchasePrice:   purchasePrice ?? this.purchasePrice,
    purchaseDate:    purchaseDate ?? this.purchaseDate,
    purchaseShop:    purchaseShop ?? this.purchaseShop,
    productUrl:      productUrl ?? this.productUrl,
    imageUrls:       imageUrls ?? this.imageUrls,
    thumbnail:       thumbnail ?? this.thumbnail,
    tags:            tags ?? this.tags,
    rating:          rating ?? this.rating,
    memo:            memo ?? this.memo,
    wishReason:      wishReason ?? this.wishReason,
    purchaseTrigger: purchaseTrigger ?? this.purchaseTrigger,
    saleInfo:        saleInfo ?? this.saleInfo,
    createdAt:       createdAt,
    updatedAt:       updatedAt,
    unknownFields:   unknownFields ?? this.unknownFields,
  );
}
