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

class SaleInfo {
  final String platform;
  final int salePrice;
  final DateTime saleDate;
  final int shippingFee;
  final String? saleUrl;
  final String? saleMemo;

  SaleInfo({
    required this.platform,
    required this.salePrice,
    required this.saleDate,
    this.shippingFee = 0,
    this.saleUrl,
    this.saleMemo,
  });

  int get netProfit => salePrice - shippingFee;

  Map<String, dynamic> toMap() => {
    'platform':    platform,
    'salePrice':   salePrice,
    'saleDate':    Timestamp.fromDate(saleDate),
    'shippingFee': shippingFee,
    'saleUrl':     saleUrl,
    'saleMemo':    saleMemo,
  };

  /// [fallbackDate]: 売却日が保存されていない古いデータ用の代用日（更新日など）。
  factory SaleInfo.fromMap(Map<String, dynamic> map, {DateTime? fallbackDate}) => SaleInfo(
    platform:    map['platform'] ?? '',
    salePrice:   map['salePrice'] ?? 0,
    saleDate:    (map['saleDate'] as Timestamp?)?.toDate() ?? fallbackDate ?? DateTime.now(),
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
  final int purchasePrice;
  final DateTime purchaseDate;
  final String purchaseShop;
  final String? productUrl;
  final List<String> imageUrls;
  final List<String> tags;
  final int rating;                   // 評価（0〜5。0は未評価）
  final String? memo;
  final String? wishReason;           // 欲しいと思った理由
  final String? purchaseTrigger;      // 購入のきっかけ
  final SaleInfo? saleInfo;
  final DateTime createdAt;
  final DateTime? updatedAt;          // 最終更新日（追加前のデータはnull）

  Gadget({
    this.id,
    required this.name,
    this.manufacturer,
    this.modelNumber,
    required this.category,
    this.customCategory,
    required this.status,
    this.customStatus,
    required this.purchasePrice,
    required this.purchaseDate,
    required this.purchaseShop,
    this.productUrl,
    this.imageUrls = const [],
    this.tags = const [],
    this.rating = 0,
    this.memo,
    this.wishReason,
    this.purchaseTrigger,
    this.saleInfo,
    DateTime? createdAt,
    this.updatedAt,
  }) : createdAt = createdAt ?? DateTime.now();

  int? get profit {
    if (saleInfo == null) return null;
    return saleInfo!.netProfit - purchasePrice;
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
    'purchaseDate':    Timestamp.fromDate(purchaseDate),
    'purchaseShop':    purchaseShop,
    'productUrl':      productUrl,
    'imageUrls':       imageUrls,
    'tags':            tags,
    'rating':          rating,
    'memo':            memo,
    'wishReason':      wishReason,
    'purchaseTrigger': purchaseTrigger,
    'saleInfo':        saleInfo?.toMap(),
    'createdAt':       Timestamp.fromDate(createdAt),
    'updatedAt':       Timestamp.now(),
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
      purchasePrice:   d['purchasePrice'] ?? 0,
      purchaseDate:    (d['purchaseDate'] as Timestamp).toDate(),
      purchaseShop:    d['purchaseShop'] ?? '',
      productUrl:      d['productUrl'],
      imageUrls:       List<String>.from(d['imageUrls'] ?? []),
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
    List<String>? tags,
    int? rating,
    String? memo,
    String? wishReason,
    String? purchaseTrigger,
    SaleInfo? saleInfo,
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
    tags:            tags ?? this.tags,
    rating:          rating ?? this.rating,
    memo:            memo ?? this.memo,
    wishReason:      wishReason ?? this.wishReason,
    purchaseTrigger: purchaseTrigger ?? this.purchaseTrigger,
    saleInfo:        saleInfo ?? this.saleInfo,
    createdAt:       createdAt,
    updatedAt:       updatedAt,
  );
}
