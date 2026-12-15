// lib/services/gadget_csv.dart
//
// ガジェットのCSV書き出し・読み込み（Notion対応）。
// UIやFirestoreに依存しない純粋なロジックだけを置き、単体テストできるようにしている。

import 'dart:convert';
import 'dart:typed_data';
import '../models/gadget.dart';

/// 書き出し・読み込みで使う列名。1列目はNotionでタイトル列になるため必ず「名前」。
class CsvCol {
  static const name            = '名前';
  static const manufacturer    = 'メーカー';
  static const modelNumber     = '型番';
  static const category        = 'カテゴリ';
  static const status          = 'ステータス';
  static const tags            = 'タグ';
  static const rating          = '評価';
  static const purchasePrice   = '購入価格';
  static const purchaseDate    = '購入日';
  static const purchaseShop    = '購入店';
  static const productUrl      = '商品URL';
  static const imageUrl        = '画像URL';
  static const salePlatform    = '売却先';
  static const salePrice       = '売却価格';
  static const saleDate        = '売却日';
  static const shippingFee     = '送料';
  static const profit          = '収益';
  static const wishReason      = '欲しい理由';
  static const purchaseTrigger = '購入のきっかけ';
  static const memo            = 'メモ';

  static const all = [
    name, manufacturer, modelNumber, category, status, tags, rating,
    purchasePrice, purchaseDate, purchaseShop, productUrl, imageUrl,
    salePlatform, salePrice, saleDate, shippingFee, profit,
    wishReason, purchaseTrigger, memo,
  ];

  // 旧エクスポート形式やNotion英語UIの列名も読めるようにする別名。
  static const _aliases = {
    'Name':     name,
    'Tags':     tags,
    '購入店舗':  purchaseShop,
    '送料手数料': shippingFee,
    '損益':     profit,
  };

  static String normalize(String header) {
    final h = header.replaceAll('﻿', '').trim();
    return _aliases[h] ?? h;
  }
}

/// 読み込んだ1行分の値（カテゴリ・ステータスは名前のまま。IDへの解決は呼び出し側で行う）。
class CsvGadgetRow {
  final int rowNumber;  // ヘッダーを1行目とした行番号
  final String name;
  final String? manufacturer;
  final String? modelNumber;
  final String? categoryName;
  final String? statusName;
  final List<String> tags;
  final int rating;  // 0〜5（空欄は0）
  final int? purchasePrice;      // 未入力・不明ならnull
  final DateTime? purchaseDate;  // 未入力・不明ならnull
  final String purchaseShop;
  final String? productUrl;
  final String? imageUrl;
  final String? salePlatform;
  final int? salePrice;
  final DateTime? saleDate;
  final int? shippingFee;
  final String? wishReason;
  final String? purchaseTrigger;
  final String? memo;
  final Set<String> unknownFields;  // 「不明」と書かれていた項目（UnknownField）

  CsvGadgetRow({
    required this.rowNumber,
    required this.name,
    this.manufacturer,
    this.modelNumber,
    this.categoryName,
    this.statusName,
    this.tags = const [],
    this.rating = 0,
    this.purchasePrice,
    this.purchaseDate,
    this.purchaseShop = '',
    this.productUrl,
    this.imageUrl,
    this.salePlatform,
    this.salePrice,
    this.saleDate,
    this.shippingFee,
    this.wishReason,
    this.purchaseTrigger,
    this.memo,
    this.unknownFields = const {},
  });

  bool get hasSale =>
      salePrice != null || saleDate != null ||
      unknownFields.any(UnknownField.sale.contains);
}

class CsvRowError {
  final int rowNumber;
  final String reason;
  const CsvRowError(this.rowNumber, this.reason);
}

class CsvReadResult {
  final List<CsvGadgetRow> rows;
  final List<CsvRowError> errors;
  final Set<String> columns;  // CSVに存在した既知の列（上書き時、ない列は既存値を残す）
  const CsvReadResult(this.rows, this.errors, this.columns);
}

class GadgetCsv {
  // ── 書き出し ─────────────────────────────────────

  static String fileName(DateTime now) =>
      'gadgets_${now.year.toString().padLeft(4, '0')}'
      '${_two(now.month)}${_two(now.day)}.csv';

  /// カテゴリ・ステータスは表示名で出すため、名前の解決関数を受け取る。
  static String encode(
    List<Gadget> gadgets, {
    required String Function(Gadget) categoryName,
    required String Function(Gadget) statusName,
  }) {
    final lines = <String>[CsvCol.all.map(escape).join(',')];
    for (final g in gadgets) {
      final si = g.saleInfo;
      final values = <String, String>{
        CsvCol.name:            g.name,
        CsvCol.manufacturer:    g.manufacturer ?? '',
        CsvCol.modelNumber:     g.modelNumber ?? '',
        CsvCol.category:        categoryName(g),
        CsvCol.status:          statusName(g),
        CsvCol.tags:            g.tags.join(','),
        CsvCol.rating:          '${g.rating}',
        // 不明は「不明」、未入力は空欄
        CsvCol.purchasePrice:   g.isUnknown(UnknownField.purchasePrice)
            ? '不明' : (g.purchasePrice?.toString() ?? ''),
        CsvCol.purchaseDate:    g.isUnknown(UnknownField.purchaseDate)
            ? '不明' : (g.purchaseDate == null ? '' : formatIsoDate(g.purchaseDate!)),
        CsvCol.purchaseShop:    g.isUnknown(UnknownField.purchaseShop) ? '不明' : g.purchaseShop,
        CsvCol.productUrl:      g.productUrl ?? '',
        CsvCol.imageUrl:        firstUrlImage(g.imageUrls) ?? '',
        CsvCol.salePlatform:    g.isUnknown(UnknownField.salePlatform) ? '不明' : (si?.platform ?? ''),
        CsvCol.salePrice:       g.isUnknown(UnknownField.salePrice)
            ? '不明' : (si?.salePrice?.toString() ?? ''),
        CsvCol.saleDate:        g.isUnknown(UnknownField.saleDate)
            ? '不明' : (si?.saleDate == null ? '' : formatIsoDate(si!.saleDate!)),
        CsvCol.shippingFee:     si != null ? '${si.shippingFee}' : '',
        CsvCol.profit:          g.profit?.toString() ?? '',
        CsvCol.wishReason:      g.wishReason ?? '',
        CsvCol.purchaseTrigger: g.purchaseTrigger ?? '',
        CsvCol.memo:            g.memo ?? '',
      };
      lines.add(CsvCol.all.map((c) => escape(values[c]!)).join(','));
    }
    // RFC 4180 に合わせて改行はCRLF。
    return '${lines.join('\r\n')}\r\n';
  }

  /// BOM付きUTF-8のバイト列にする（ExcelやNotionで文字化けさせないため）。
  static Uint8List toBomUtf8(String csv) =>
      Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csv)]);

  static String escape(String s) {
    if (s.contains(RegExp(r'[",\r\n]'))) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  /// imageUrlsにはURLとBase64（アップロード写真）が混在するので、URLの先頭1枚だけ返す。
  static String? firstUrlImage(List<String> imageUrls) => imageUrls
      .where((u) => u.startsWith('http://') || u.startsWith('https://'))
      .firstOrNull;

  static String formatIsoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

  static String _two(int n) => n.toString().padLeft(2, '0');

  // ── 読み込み ─────────────────────────────────────

  /// バイト列をデコードする。BOMの有無はどちらでもよい。UTF-8でなければFormatException。
  static String decode(Uint8List bytes) {
    final text = utf8.decode(bytes);  // 不正なUTF-8なら例外
    return text.startsWith('﻿') ? text.substring(1) : text;
  }

  /// RFC 4180 形式のCSVを行×列に分解する。クォート内の改行・カンマ・""にも対応。
  static List<List<String>> parse(String text) {
    final records = <List<String>>[];
    var record = <String>[];
    final field = StringBuffer();
    var inQuotes = false;
    var i = 0;

    void endField() {
      record.add(field.toString());
      field.clear();
    }

    void endRecord() {
      endField();
      records.add(record);
      record = <String>[];
    }

    while (i < text.length) {
      final c = text[i];
      if (inQuotes) {
        if (c == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            field.write('"');
            i += 2;
            continue;
          }
          inQuotes = false;
        } else {
          field.write(c);
        }
        i++;
        continue;
      }
      switch (c) {
        case '"':
          inQuotes = true;
        case ',':
          endField();
        case '\r':
          endRecord();
          if (i + 1 < text.length && text[i + 1] == '\n') i++;
        case '\n':
          endRecord();
        default:
          field.write(c);
      }
      i++;
    }
    // 末尾に改行がない最終行
    if (field.isNotEmpty || record.isNotEmpty) endRecord();
    return records;
  }

  /// CSV全体を読み、行ごとの値と失敗行の一覧を返す。
  /// 「名前」列がない場合はFormatException（ファイル単位で読めない）。
  static CsvReadResult read(String text) {
    final records = parse(text);
    if (records.isEmpty) {
      throw const FormatException('CSVが空です');
    }
    final headers = records.first.map(CsvCol.normalize).toList();
    if (!headers.contains(CsvCol.name)) {
      throw const FormatException('「名前」列が見つかりません');
    }
    // 同名の列が複数あれば先頭を使う。知らない列は無視。
    final index = <String, int>{};
    for (var i = 0; i < headers.length; i++) {
      index.putIfAbsent(headers[i], () => i);
    }

    final rows = <CsvGadgetRow>[];
    final errors = <CsvRowError>[];
    for (var r = 1; r < records.length; r++) {
      final rec = records[r];
      final rowNumber = r + 1;
      if (rec.every((v) => v.trim().isEmpty)) continue;  // 空行は無視

      String? get(String col) {
        final i = index[col];
        if (i == null || i >= rec.length) return null;
        final v = rec[i].trim();
        return v.isEmpty ? null : v;
      }

      final problems = <String>[];

      // 「不明」と書かれた項目は値なし（null）＋不明として読む
      final unknown = <String>{};
      bool isUnknown(String col, String field) {
        if (get(col) != '不明') return false;
        unknown.add(field);
        return true;
      }

      int? amount(String col, [String? field]) {
        final v = get(col);
        if (v == null) return null;
        if (field != null && isUnknown(col, field)) return null;
        final n = parseAmount(v);
        if (n == null) problems.add('$colが数値として読めません（$v）');
        return n;
      }

      DateTime? date(String col, String field) {
        final v = get(col);
        if (v == null) return null;
        if (isUnknown(col, field)) return null;
        final d = parseDate(v);
        if (d == null) problems.add('$colが日付として読めません（$v）');
        return d;
      }

      final name = get(CsvCol.name);
      if (name == null) problems.add('名前が空です');
      int? rating;
      final ratingText = get(CsvCol.rating);
      if (ratingText != null) {
        rating = parseRating(ratingText);
        if (rating == null) problems.add('評価は0〜5の数字で入力してください（$ratingText）');
      }
      final purchasePrice = amount(CsvCol.purchasePrice, UnknownField.purchasePrice);
      final purchaseDate  = date(CsvCol.purchaseDate, UnknownField.purchaseDate);
      final salePrice     = amount(CsvCol.salePrice, UnknownField.salePrice);
      final saleDate      = date(CsvCol.saleDate, UnknownField.saleDate);
      final shopUnknown     = isUnknown(CsvCol.purchaseShop, UnknownField.purchaseShop);
      final platformUnknown = isUnknown(CsvCol.salePlatform, UnknownField.salePlatform);
      final shippingFee   = amount(CsvCol.shippingFee);
      if (salePrice != null && saleDate == null && get(CsvCol.saleDate) == null) {
        problems.add('売却価格があるのに売却日が空です');
      }

      if (problems.isNotEmpty) {
        errors.add(CsvRowError(rowNumber, problems.join('／')));
        continue;
      }

      rows.add(CsvGadgetRow(
        rowNumber:       rowNumber,
        name:            name!,
        manufacturer:    get(CsvCol.manufacturer),
        modelNumber:     get(CsvCol.modelNumber),
        categoryName:    get(CsvCol.category),
        statusName:      get(CsvCol.status),
        tags:            parseTags(get(CsvCol.tags)),
        rating:          rating ?? 0,
        purchasePrice:   purchasePrice,
        purchaseDate:    purchaseDate,
        purchaseShop:    shopUnknown ? '' : (get(CsvCol.purchaseShop) ?? ''),
        productUrl:      get(CsvCol.productUrl),
        imageUrl:        get(CsvCol.imageUrl),
        salePlatform:    platformUnknown ? null : get(CsvCol.salePlatform),
        salePrice:       salePrice,
        saleDate:        saleDate,
        shippingFee:     shippingFee,
        wishReason:      get(CsvCol.wishReason),
        purchaseTrigger: get(CsvCol.purchaseTrigger),
        memo:            get(CsvCol.memo),
        unknownFields:   unknown,
      ));
    }
    return CsvReadResult(
        rows, errors, CsvCol.all.where(index.containsKey).toSet());
  }

  static List<String> parseTags(String? v) {
    if (v == null) return const [];
    return v
        .split(RegExp(r'[,、，]'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList();
  }

  /// 評価（0〜5）。「4」「4.0」「４」のほか、Notionなどの「★★★★」「⭐⭐⭐⭐」も星の数で読む。
  static int? parseRating(String raw) {
    final s = _toHalfWidth(raw).trim();
    // 「⭐」には異体字セレクタ（U+FE0F）が付くことがあるので許可する
    final stars = RegExp(r'^[★⭐☆️\s]+$').hasMatch(s)
        ? RegExp(r'[★⭐]').allMatches(s).length
        : null;
    final n = stars ?? num.tryParse(s);
    if (n == null || n != n.roundToDouble() || n < 0 || n > 5) return null;
    return n.toInt();
  }

  /// 「¥12,000」「12000円」「￥１２，０００」なども数値として読む。小数は四捨五入。
  static int? parseAmount(String raw) {
    var s = _toHalfWidth(raw)
        .replaceAll(RegExp(r'[¥￥$円,\s]'), '')
        .replaceAll('JPY', '');
    if (s.isEmpty) return null;
    final n = num.tryParse(s);
    return n?.round();
  }

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  /// 対応する形式：
  ///   2026-12-12 / 2026/12/12 / 2026.12.12（後ろに時刻があってもよい）
  ///   2026年12月12日（Notion日本語）
  ///   December 12, 2026 / Dec 12, 2026（Notion英語。時刻付きも可）
  ///   12/12/2026（Notionの「月/日/年」形式）
  /// Notionの期間（「A → B」）は開始日を使う。
  static DateTime? parseDate(String raw) {
    var s = _toHalfWidth(raw).split('→').first.trim();
    if (s.isEmpty) return null;

    RegExpMatch? m;
    m = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:$|[\sT])').firstMatch(s);
    if (m != null) return _ymd(m[1]!, m[2]!, m[3]!);

    m = RegExp(r'^(\d{4})年\s*(\d{1,2})月\s*(\d{1,2})日').firstMatch(s);
    if (m != null) return _ymd(m[1]!, m[2]!, m[3]!);

    m = RegExp(r'^([A-Za-z]+)\.?\s+(\d{1,2}),?\s+(\d{4})').firstMatch(s);
    if (m != null) {
      final key = m[1]!.toLowerCase();
      final month = key.length >= 3 ? _months[key.substring(0, 3)] : null;
      if (month == null) return null;
      return _ymd(m[3]!, '$month', m[2]!);
    }

    m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})(?:$|\s)').firstMatch(s);
    if (m != null) return _ymd(m[3]!, m[1]!, m[2]!);

    return null;
  }

  static DateTime? _ymd(String y, String mo, String d) {
    final year = int.parse(y), month = int.parse(mo), day = int.parse(d);
    final dt = DateTime(year, month, day);
    // 2月30日などのあり得ない日付はDateTimeが繰り上げるので弾く
    if (dt.year != year || dt.month != month || dt.day != day) return null;
    return dt;
  }

  /// 全角の英数字・記号を半角にする。
  static String _toHalfWidth(String s) => String.fromCharCodes(s.runes.map(
        (r) => (r >= 0xFF01 && r <= 0xFF5E) ? r - 0xFEE0 : (r == 0x3000 ? 0x20 : r),
      ));

  /// 重複判定キー（名前＋購入日）。
  static String duplicateKey(String name, DateTime? purchaseDate) =>
      '${name.trim()}\u0000${purchaseDate == null ? '' : formatIsoDate(purchaseDate)}';
}
