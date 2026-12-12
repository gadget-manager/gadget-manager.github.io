import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadget_manager/models/gadget.dart';
import 'package:gadget_manager/services/gadget_csv.dart';

void main() {
  group('書き出し', () {
    final sold = Gadget(
      name: 'iPhone 15, "Pro"',
      manufacturer: 'Apple',
      category: GadgetCategory.smartphone,
      status: GadgetStatus.sold,
      purchasePrice: 150000,
      purchaseDate: DateTime(2026, 1, 5),
      purchaseShop: 'Apple Store',
      imageUrls: ['iVBORw0KGgo=', 'https://example.com/a.jpg'],
      tags: ['Apple', '5G'],
      rating: 4,
      memo: '1行目\n2行目',
      saleInfo: SaleInfo(
          platform: 'メルカリ', salePrice: 120000,
          saleDate: DateTime(2026, 12, 1), shippingFee: 1000),
    );
    final wanted = Gadget(
      name: 'Pixel',
      category: GadgetCategory.custom,
      customCategory: '123',
      status: GadgetStatus.wanted,
      purchasePrice: 0,
      purchaseDate: DateTime(2026, 12, 12),
      purchaseShop: '',
      imageUrls: ['iVBORw0KGgo='],
    );

    String encode() => GadgetCsv.encode(
          [sold, wanted],
          categoryName: (g) => g.customCategory == '123' ? '自作カテゴリ' : g.category.label,
          statusName: (g) => g.status.defaultLabel,
        );

    test('列の並び・形式・エスケープ', () {
      final records = GadgetCsv.parse(encode());
      expect(records.first, CsvCol.all);
      expect(records.first.first, '名前');
      final r = Map.fromIterables(records[0], records[1]);
      expect(r['名前'], 'iPhone 15, "Pro"');
      expect(r['購入日'], '2026-01-05');
      expect(r['購入価格'], '150000');
      expect(r['タグ'], 'Apple,5G');
      expect(r['評価'], '4');
      expect(records[0].indexOf('評価'), records[0].indexOf('タグ') + 1);
      expect(r['画像URL'], 'https://example.com/a.jpg');
      expect(r['収益'], '-31000');  // 120000 - 150000 - 1000
      expect(r['メモ'], '1行目\n2行目');
      final w = Map.fromIterables(records[0], records[2]);
      expect(w['カテゴリ'], '自作カテゴリ');
      expect(w['画像URL'], '');   // アップロード写真のみ
      expect(w['収益'], '');
      expect(w['評価'], '0');  // 未評価
      expect(w['売却価格'], '');
    });

    test('RFC 4180のクォートとCRLF', () {
      final csv = encode();
      expect(csv, contains('"iPhone 15, ""Pro"""'));
      expect(csv, contains('"1行目\n2行目"'));
      expect(csv.split('\r\n').first, CsvCol.all.join(','));
    });

    test('BOM付きUTF-8とファイル名', () {
      final bytes = GadgetCsv.toBomUtf8('名前\r\n');
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
      expect(GadgetCsv.decode(bytes), '名前\r\n');
      expect(GadgetCsv.fileName(DateTime(2026, 3, 7)), 'gadgets_20260307.csv');
    });

    test('書き出したCSVをそのまま読み戻せる', () {
      final result = GadgetCsv.read(encode());
      expect(result.errors, isEmpty);
      final r = result.rows.first;
      expect(r.name, 'iPhone 15, "Pro"');
      expect(r.purchaseDate, DateTime(2026, 1, 5));
      expect(r.tags, ['Apple', '5G']);
      expect(r.rating, 4);
      expect(r.salePrice, 120000);
      expect(r.shippingFee, 1000);
      expect(r.memo, '1行目\n2行目');
      expect(result.rows[1].categoryName, '自作カテゴリ');
    });
  });

  group('読み込み', () {
    test('Notion形式：列順不同・知らない列・日付と金額の表記ゆれ', () {
      const csv = '﻿メモ,購入価格,Name,購入日,Created time,タグ\n'
          'メモ1,"¥12,000",AirPods,2026年12月12日,x,"Apple, Audio"\n'
          ',１２，０００円,Switch,"December 12, 2026 3:00 PM",x,\n'
          ',\$99.6,Kindle,Dec 1 2026,x,\n';
      final result = GadgetCsv.read(GadgetCsv.decode(utf8.encode(csv)));
      expect(result.errors, isEmpty);
      expect(result.rows.map((r) => r.name), ['AirPods', 'Switch', 'Kindle']);
      expect(result.rows[0].purchasePrice, 12000);
      expect(result.rows[0].purchaseDate, DateTime(2026, 12, 12));
      expect(result.rows[0].tags, ['Apple', 'Audio']);
      expect(result.rows[1].purchasePrice, 12000);
      expect(result.rows[1].purchaseDate, DateTime(2026, 12, 12));
      expect(result.rows[2].purchasePrice, 100);
      expect(result.columns, containsAll(['名前', 'メモ', '購入価格', '購入日', 'タグ']));
      expect(result.columns, isNot(contains('メーカー')));
    });

    test('日付の各形式', () {
      expect(GadgetCsv.parseDate('2026/12/1'), DateTime(2026, 12, 1));
      expect(GadgetCsv.parseDate('2026-12-12T10:00:00Z'), DateTime(2026, 12, 12));
      expect(GadgetCsv.parseDate('12/31/2026'), DateTime(2026, 12, 31));
      expect(GadgetCsv.parseDate('December 1, 2026 → December 3, 2026'), DateTime(2026, 12, 1));
      expect(GadgetCsv.parseDate('2026-02-30'), isNull);
      expect(GadgetCsv.parseDate('そのうち'), isNull);
    });

    test('失敗行は行番号と理由を返し、他の行は読み込む', () {
      const csv = '名前,購入日,購入価格,売却価格\n'
          'OK,2026-01-01,100,\n'
          ',2026-01-01,100,\n'
          '日付NG,昨日,100,\n'
          '\n'
          '金額NG,2026-01-01,たくさん,\n'
          '売却日なし,2026-01-01,100,500\n';
      final result = GadgetCsv.read(csv);
      expect(result.rows.map((r) => r.name), ['OK']);
      expect(result.errors.map((e) => e.rowNumber), [3, 4, 6, 7]);
      expect(result.errors[0].reason, contains('名前が空'));
      expect(result.errors[1].reason, contains('購入日'));
      expect(result.errors[2].reason, contains('購入価格'));
      expect(result.errors[3].reason, contains('売却日'));
    });

    test('評価：数字・星の数・範囲外', () {
      expect(GadgetCsv.parseRating('3'), 3);
      expect(GadgetCsv.parseRating('５'), 5);
      expect(GadgetCsv.parseRating('4.0'), 4);
      expect(GadgetCsv.parseRating('★★★'), 3);
      expect(GadgetCsv.parseRating('\u2B50\uFE0F\u2B50\uFE0F'), 2);
      expect(GadgetCsv.parseRating('6'), isNull);
      expect(GadgetCsv.parseRating('3.5'), isNull);
      final r = GadgetCsv.read('名前,評価\nA,\nB,2\nC,すごい\n');
      expect(r.rows.map((x) => x.rating), [0, 2]);
      expect(r.errors.single.rowNumber, 4);
      expect(r.errors.single.reason, contains('評価'));
    });

    test('「名前」列がなければファイルごとエラー', () {
      expect(() => GadgetCsv.read('タイトル,購入日\nA,2026-01-01\n'),
          throwsFormatException);
    });

    test('旧エクスポート形式の列名も読める', () {
      final r = GadgetCsv.read('名前,購入店舗,送料手数料\nA,ヨドバシ,500\n');
      expect(r.rows.single.purchaseShop, 'ヨドバシ');
      expect(r.rows.single.shippingFee, 500);
    });

    test('重複判定キーは名前＋購入日（時刻は無視）', () {
      expect(GadgetCsv.duplicateKey(' A ', DateTime(2026, 1, 1, 15)),
          GadgetCsv.duplicateKey('A', DateTime(2026, 1, 1)));
      expect(GadgetCsv.duplicateKey('A', DateTime(2026, 1, 1)),
          isNot(GadgetCsv.duplicateKey('A', DateTime(2026, 1, 2))));
    });
  });
}
