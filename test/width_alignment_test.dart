// 一覧・詳細・登録・収支グラフの左右端が、共通の幅ルール（kContentMaxWidth / kHorizontalPadding）
// どおりに揃っているかを、PC幅（1200px）とスマホ幅（390px）で確認する。
//
// スクショも見たいとき：
//   flutter test test/width_alignment_test.dart --update-goldens \
//     --dart-define=LAYOUT_SHOTS=<出力先の絶対パス>

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadget_manager/models/gadget.dart';
import 'package:gadget_manager/models/gadget_groups.dart';
import 'package:gadget_manager/widgets/mobile/mobile_bottom_nav.dart';
import 'package:gadget_manager/providers/auth_provider.dart';
import 'package:gadget_manager/providers/category_provider.dart';
import 'package:gadget_manager/providers/gadget_provider.dart';
import 'package:gadget_manager/providers/sale_platform_provider.dart';
import 'package:gadget_manager/providers/status_provider.dart';
import 'package:gadget_manager/screens/add_edit_screen.dart';
import 'package:gadget_manager/screens/detail_screen.dart';
import 'package:gadget_manager/screens/home_screen.dart';
import 'package:gadget_manager/screens/stats_chart_screen.dart';
import 'package:gadget_manager/utils/app_theme.dart';
import 'package:gadget_manager/utils/layout.dart';
import 'package:gadget_manager/widgets/gadget_card.dart';
import 'package:gadget_manager/widgets/summary_card.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotsDir = String.fromEnvironment('LAYOUT_SHOTS');

// ignore: must_be_immutable
class _NoPhotoUser extends MockUser {
  _NoPhotoUser() : super(uid: 'u1', displayName: 'テストユーザー', email: 'test@example.com');
  @override
  String? get photoURL => null;
}

Future<void> _loadFont(String family, String path) async {
  final file = File(path);
  if (!file.existsSync()) return;
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
  await loader.load();
}

Future<GadgetProvider> _seededProvider() async {
  final db = FakeFirebaseFirestore();
  final col = db.collection('users').doc('u1').collection('gadgets');
  final samples = [
    ('iPhone 15 Pro Max', GadgetStatus.owned, 189800),
    ('MacBook Air M3', GadgetStatus.owned, 164800),
    ('Sony WH-1000XM5', GadgetStatus.planToSell, 49500),
    ('Nintendo Switch 有機ELモデル', GadgetStatus.owned, 37980),
    ('iPad mini', GadgetStatus.sold, 78800),
  ];
  // カスタムカテゴリ（モニター）・写真つき
  final photo = img.Image(width: 400, height: 300)..clear(img.ColorRgb8(70, 110, 200));
  img.fillRect(photo, x1: 0, y1: 0, x2: 200, y2: 300, color: img.ColorRgb8(240, 180, 60));
  await col.add(Gadget(
    name: 'Dell U2723QE',
    category: GadgetCategory.custom,
    customCategory: 'c_monitor',
    status: GadgetStatus.owned,
    purchasePrice: 79800,
    purchaseDate: DateTime(2026, 7, 1),
    purchaseShop: 'Amazon',
    imageUrls: [base64Encode(img.encodeJpg(photo))],
  ).toMap());
  for (final (i, (name, status, price)) in samples.indexed) {
    await col.add(Gadget(
      name: name,
      category: GadgetCategory.values[i % 8],
      status: status,
      purchasePrice: price,
      purchaseDate: DateTime(2026, 1 + i, 3),
      purchaseShop: 'ヨドバシカメラ',
      saleInfo: status == GadgetStatus.sold
          ? SaleInfo(platform: 'メルカリ', salePrice: 60000, saleDate: DateTime(2026, 9, 1))
          : null,
    ).toMap());
  }
  final gp = GadgetProvider(db: db as FirebaseFirestore);
  await gp.init('u1');
  return gp;
}

Future<void> _pumpHome(WidgetTester tester, double width, double height) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final gp = await tester.runAsync(_seededProvider);
  final auth = AuthProvider(auth: MockFirebaseAuth(signedIn: true, mockUser: _NoPhotoUser()));
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: gp!),
      ChangeNotifierProvider(create: (_) => SalePlatformProvider()),
      ChangeNotifierProvider(create: (_) => PurchaseShopProvider()),
      ChangeNotifierProvider(create: (_) => StatusProvider()),
      ChangeNotifierProvider(create: (_) => CategoryProvider()),
    ],
    child: MaterialApp(
      theme: AppTheme.theme.copyWith(
        textTheme: AppTheme.theme.textTheme.apply(fontFamily: 'NotoSansJP'),
      ),
      debugShowCheckedModeBanner: false,
      home: const DefaultTextStyle(
        style: TextStyle(fontFamily: 'NotoSansJP'),
        child: HomeScreen(),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _shot(String name) async {
  if (_shotsDir.isEmpty) return;
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$_shotsDir/$name.png')));
}

/// 幅 [areaWidth]・左端 [areaLeft] の領域に共通ルールを当てたときのコンテンツ左右端
(double, double) _edges(double areaLeft, double areaWidth) {
  final col = areaWidth < kContentMaxWidth ? areaWidth : kContentMaxWidth;
  final left = areaLeft + (areaWidth - col) / 2 + kHorizontalPadding;
  return (left, left + col - kHorizontalPadding * 2);
}

void _expectEdges(Rect r, (double, double) e, String what) {
  expect(r.left, moreOrLessEquals(e.$1, epsilon: 0.5), reason: '$what の左端');
  expect(r.right, moreOrLessEquals(e.$2, epsilon: 0.5), reason: '$what の右端');
}

Rect _union(Finder f) => f.evaluate().map((e) {
      final box = e.renderObject! as RenderBox;
      return box.localToGlobal(Offset.zero) & box.size;
    }).reduce((a, b) => a.expandToInclude(b));

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ja_JP');
    await _loadFont('NotoSansJP', r'C:\Windows\Fonts\NotoSansJP-VF.ttf');
    await _loadFont('MaterialIcons',
        r'C:\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'gadget_categories': jsonEncode([
        {'id': 'pc', 'emoji': '💻', 'name': 'PC', 'isBuiltIn': true},
        {'id': 'other', 'emoji': '📦', 'name': 'その他', 'isBuiltIn': true},
        {'id': 'c_monitor', 'emoji': '🖥️', 'name': 'モニター', 'isBuiltIn': false},
      ]),
    });
    viewModeNotifier.value = ViewMode.list;
  });

  for (final (width, height) in [(1200.0, 900.0), (390.0, 844.0)]) {
    final w = width.toInt();
    final isMobile = width < 600;

    testWidgets('幅${w}px・一覧：SUMMARY・ボタン列・カード・タブの左右端が揃う', (tester) async {
      await _pumpHome(tester, width, height);
      final e = _edges(0, width);

      final summary = find.descendant(
          of: find.byType(SummaryCard).first, matching: find.byType(DecoratedBox)).first;
      _expectEdges(tester.getRect(summary), e, 'SUMMARY');

      // ボタン列：左端は揃い、右端ははみ出さない（スマホは横スクロールで端まで使う）
      final bar = find.byKey(const ValueKey('actionBar')).first;
      final barRect = tester.getRect(bar);
      expect(barRect.left + kHorizontalPadding, moreOrLessEquals(e.$1, epsilon: 0.5));
      expect(barRect.right - kHorizontalPadding, moreOrLessEquals(e.$2, epsilon: 0.5));
      expect(tester.getRect(find.text('新規登録').first).left, greaterThanOrEqualTo(e.$1));

      final cards = find.byType(GadgetCard);
      expect(cards, findsWidgets);
      _expectEdges(_union(cards), e, 'カード列');

      if (!isMobile) {
        _expectEdges(tester.getRect(find.byKey(const ValueKey('homeTabs'))), e, 'タブ');
      }
      expect(tester.takeException(), isNull);
      await _shot('list_$w');
    });

    testWidgets('幅${w}px・詳細：本文とボタンの端が揃い「閉じる」で戻る', (tester) async {
      await _pumpHome(tester, width, height);
      await tester.tap(find.text('MacBook Air M3'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);

      final area = tester.getRect(find.byType(DetailScreen));
      final e = _edges(area.left, area.width);
      final close = find.widgetWithText(OutlinedButton, '閉じる');
      final edit = find.widgetWithText(OutlinedButton, '編集');
      expect(close, findsOneWidget);
      expect(edit, findsOneWidget);
      final cr = tester.getRect(close), er = tester.getRect(edit);
      expect(cr.left, moreOrLessEquals(e.$1, epsilon: 0.5));
      expect(er.right, moreOrLessEquals(e.$2, epsilon: 0.5));
      expect(cr.width, moreOrLessEquals(er.width, epsilon: 0.5));
      expect(cr.center.dx, lessThan(er.center.dx)); // 左：閉じる、右：編集
      // 「売却を記録」「過去に持ってたに移動」は状態ボタンの下に半分ずつ・間隔8px
      final sell = tester.getRect(find.widgetWithText(ElevatedButton, '売却を記録'));
      final move = tester.getRect(find.widgetWithText(OutlinedButton, '過去に持ってたに移動'));
      expect(sell.left, moreOrLessEquals(e.$1, epsilon: 0.5));
      expect(move.right, moreOrLessEquals(e.$2, epsilon: 0.5));
      expect(sell.width, moreOrLessEquals(move.width, epsilon: 0.5));
      expect(move.left - sell.right, moreOrLessEquals(8, epsilon: 0.5));
      expect(sell.top, move.top);
      expect(sell.top, greaterThan(tester.getRect(find.textContaining('検討中')).bottom));
      expect(sell.bottom, lessThan(tester.getRect(find.text('ガジェット情報')).top));
      // ボタンは高さ44・角丸12。主要＝ブルー塗り、サブ＝白背景＋グレー枠＋ネイビー文字
      expect(sell.height, moreOrLessEquals(kButtonHeight, epsilon: 0.5));
      expect(cr.height, moreOrLessEquals(kButtonHeight, epsilon: 0.5));
      ButtonStyle styleOf(Finder f) {
        final b = tester.widget<ButtonStyleButton>(
            find.ancestor(of: f, matching: find.bySubtype<ButtonStyleButton>()).first);
        final theme = Theme.of(tester.element(f));
        final base = b is ElevatedButton
            ? theme.elevatedButtonTheme.style!
            : theme.outlinedButtonTheme.style!;
        return (b.style ?? const ButtonStyle()).merge(base);
      }
      final sellStyle = styleOf(find.text('売却を記録'));
      expect(sellStyle.backgroundColor!.resolve({}), AppColors.blue);
      expect(sellStyle.foregroundColor!.resolve({}), Colors.white);
      final closeStyle = styleOf(find.text('閉じる'));
      expect(closeStyle.backgroundColor!.resolve({}), Colors.white);
      expect(closeStyle.foregroundColor!.resolve({}), AppColors.navy);
      expect(closeStyle.side!.resolve({})!.color, AppColors.border);
      expect((closeStyle.shape!.resolve({}) as RoundedRectangleBorder).borderRadius,
          BorderRadius.circular(kButtonRadius));
      expect(tester.takeException(), isNull);
      await _shot('detail_$w');

      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsNothing);
      expect(find.byType(GadgetCard), findsWidgets);
    });

    testWidgets('幅${w}px・登録画面：中身とボタンの端が揃う', (tester) async {
      await _pumpHome(tester, width, height);
      await tester.tap(find.text('新規登録').first);
      await tester.pumpAndSettle();
      expect(find.byType(AddEditScreen), findsOneWidget);
      final area = tester.getRect(find.byType(AddEditScreen));
      final e = _edges(area.left, area.width);
      final firstSection = find.descendant(
          of: find.byType(AddEditScreen), matching: find.byType(SingleChildScrollView)).first;
      final content = find.descendant(of: firstSection, matching: find.byType(Column)).first;
      _expectEdges(tester.getRect(content), e, '登録フォーム');
      expect(tester.takeException(), isNull);
      await _shot('form_$w');
    });

    testWidgets('幅${w}px・収支グラフ：中身の端が揃う', (tester) async {
      await _pumpHome(tester, width, height);
      await tester.tap(find.text('SUMMARY').first);
      await tester.pumpAndSettle();
      expect(find.byType(StatsChartScreen), findsOneWidget);
      final area = tester.getRect(find.byType(StatsChartScreen));
      final e = _edges(area.left, area.width);
      final content = find.descendant(
          of: find.byType(StatsChartScreen), matching: find.byType(Column)).first;
      _expectEdges(tester.getRect(content), e, '収支グラフ');
      expect(tester.takeException(), isNull);
      await _shot('stats_$w');
    });

    testWidgets('幅${w}px・カスタムカテゴリは名前のまま表示', (tester) async {
      await _pumpHome(tester, width, height);
      // 一覧カード
      expect(find.textContaining('モニター'), findsWidgets);
      expect(find.textContaining('カスタム'), findsNothing);
      // 詳細
      await tester.tap(find.text('Dell U2723QE'));
      await tester.pumpAndSettle();
      final detail = find.byType(DetailScreen);
      expect(find.descendant(of: detail, matching: find.text('モニター')), findsOneWidget);
      expect(find.descendant(of: detail, matching: find.text('その他')), findsNothing);
      expect(find.descendant(of: detail, matching: find.text('カスタム')), findsNothing);
      // 画像：切り抜かず contain・横幅いっぱい（水色の背景なし）
      final photo = find.descendant(of: detail, matching: find.byType(Image)).first;
      expect(tester.widget<Image>(photo).fit, BoxFit.contain);
      expect(tester.widget<Image>(photo).filterQuality, FilterQuality.high);
      expect(tester.getSize(photo).width, tester.getSize(detail).width);
      // テストでは画像のデコードが非同期なので、描画前に待つ
      late Size natural;
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
        final info = await _decodeSize((tester.widget<Image>(photo)).image);
        natural = info;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      // 高さは画像の比率どおり（上限300px）
      final shown = tester.getSize(photo);
      final expected = (shown.width * natural.height / natural.width).clamp(80.0, 300.0);
      expect(shown.height, moreOrLessEquals(expected, epsilon: 1));
      expect(tester.takeException(), isNull);
      await _shot('detail_photo_$w');
    });

    testWidgets('幅${w}px・詳細の削除：キャンセルで残り、削除で一覧に戻る', (tester) async {
      await _pumpHome(tester, width, height);
      final gp = tester.element(find.byType(HomeScreen)).read<GadgetProvider>();
      final before = gp.unfiltered.length;
      await tester.tap(find.text('MacBook Air M3'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('削除'));
      await tester.pumpAndSettle();
      expect(find.text('このガジェットを削除しますか？'), findsOneWidget);
      expect(find.text('この操作は取り消せません'), findsOneWidget);
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('MacBook Air M3')),
          findsOneWidget);
      final del = tester.widget<TextButton>(find.widgetWithText(TextButton, '削除'));
      expect(del.style?.foregroundColor?.resolve({}), Colors.red);
      await _shot('delete_dialog_$w');

      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);
      expect(gp.unfiltered.length, before);

      await tester.tap(find.byTooltip('削除'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.widgetWithText(TextButton, '削除'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsNothing);
      expect(find.text('削除しました'), findsOneWidget);
      expect(find.text('MacBook Air M3'), findsNothing);
      expect(gp.unfiltered.length, before - 1);
      expect(tester.takeException(), isNull);
    });

    for (final (status, mobileLabel, pcLabel) in [
      ('Sony WH-1000XM5', '売る予定', '売る予定'),
      ('iPad mini', '過去に持ってた', '過去に持ってた'),
    ]) {
      testWidgets('幅${w}px・$status（売る予定/売却済）の詳細にも削除ボタン', (tester) async {
        await _pumpHome(tester, width, height);
        // 売却予定は「売る予定」、売却済みは「過去に持ってた」タブ
        await tester.tap(isMobile
            ? find.descendant(of: find.byType(MobileBottomNav), matching: find.text(mobileLabel))
            : find.descendant(
                of: find.byKey(const ValueKey('homeTabs')),
                matching: find.textContaining(pcLabel)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(status).first);
        await tester.pumpAndSettle();
        expect(find.byTooltip('削除'), findsOneWidget);
      });
    }

    // ── タブ・SUMMARY・内訳・不明 ─────────────────────────────
    Future<void> openTab(WidgetTester tester, GadgetGroup g) async {
      await tester.tap(isMobile
          ? find.descendant(of: find.byType(MobileBottomNav), matching: find.text(g.label))
          : find.descendant(
              of: find.byKey(const ValueKey('homeTabs')),
              matching: find.textContaining(g.label)));
      await tester.pumpAndSettle();
    }

    Finder summaryText(String text) => find.descendant(
        of: find.byType(SummaryCard).hitTestable(), matching: find.text(text));

    testWidgets('幅${w}px・タブ名・並び順とSUMMARYの切り替え', (tester) async {
      await _pumpHome(tester, width, height);
      if (!isMobile) {
        final tabs = find.byKey(const ValueKey('homeTabs'));
        final xs = [
          for (final g in GadgetGroup.values)
            tester.getCenter(find.descendant(of: tabs, matching: find.textContaining(g.label))).dx,
        ];
        expect(xs, orderedEquals([...xs]..sort()));
        expect([for (final g in GadgetGroup.values) g.label],
            ['今持ってる', '欲しい物', '売る予定', '過去に持ってた']);
        expect(find.descendant(of: tabs, matching: find.textContaining('設定')), findsOneWidget);
      }
      // 今持ってるもの：件数／購入額合計（全部で6件）
      expect(summaryText('全部で6件'), findsOneWidget);
      expect(summaryText('購入額合計'), findsOneWidget);
      expect(summaryText('累計収益'), findsNothing);
      await _shot('tab_owned_$w');

      await openTab(tester, GadgetGroup.wanted);
      expect(summaryText('価格合計'), findsOneWidget);
      expect(summaryText('全部で6件'), findsOneWidget);

      await openTab(tester, GadgetGroup.toSell);
      expect(summaryText('売却予定額合計'), findsOneWidget);
      expect(find.text('Sony WH-1000XM5').hitTestable(), findsOneWidget);

      await openTab(tester, GadgetGroup.past);
      expect(summaryText('売却額合計'), findsOneWidget);
      expect(summaryText('累計収益'), findsOneWidget);
      expect(find.text('iPad mini').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _shot('tab_past_$w');

      // 見出しタップ → 内訳画面（4タブの件数・累計収益・収支グラフ）
      await tester.tap(summaryText('全部で6件'));
      await tester.pumpAndSettle();
      expect(find.byType(StatsChartScreen), findsOneWidget);
      final screen = find.byType(StatsChartScreen);
      for (final g in GadgetGroup.values) {
        expect(find.descendant(of: screen, matching: find.text(g.label)), findsOneWidget);
      }
      expect(find.descendant(of: screen, matching: find.text('全部で6件')), findsOneWidget);
      expect(find.descendant(of: screen, matching: find.text('📈 収支グラフ')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _shot('breakdown_$w');
    });

    testWidgets('幅${w}px・過去に持ってたへ移動して戻す', (tester) async {
      await _pumpHome(tester, width, height);
      final gp = tester.element(find.byType(HomeScreen)).read<GadgetProvider>();
      Gadget mac() => gp.unfiltered.firstWhere((g) => g.name == 'MacBook Air M3');
      await tester.tap(find.text('MacBook Air M3'));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(find.text('過去に持ってたに移動'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(mac().status, GadgetStatus.pastOwned);
      // 状態ボタンはセグメント風：どれも選択されていない（過去に持ってた）ので白背景なし
      // 詳細画面は最新の内容に更新される（バッジ・ボタンが切り替わる）
      expect(find.descendant(of: find.byType(DetailScreen), matching: find.text('過去に持ってた')),
          findsOneWidget);
      expect(find.text('今持ってるに戻す'), findsOneWidget);
      await _shot('detail_past_$w');

      await tester.runAsync(() async {
        await tester.tap(find.text('今持ってるに戻す'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(mac().status, GadgetStatus.owned);
      expect(tester.takeException(), isNull);
    });

    testWidgets('幅${w}px・売却済みは「今持ってるに戻す」だけ、戻した後に編集しても売却済みに戻らない', (tester) async {
      await _pumpHome(tester, width, height);
      final gp = tester.element(find.byType(HomeScreen)).read<GadgetProvider>();
      Gadget ipad() => gp.unfiltered.firstWhere((g) => g.name == 'iPad mini');
      await openTab(tester, GadgetGroup.past);
      await tester.tap(find.text('iPad mini').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('売却を記録'), findsNothing);
      await tester.runAsync(() async {
        await tester.tap(find.text('今持ってるに戻す'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(ipad().status, GadgetStatus.owned);
      expect(ipad().saleInfo!.salePrice, 60000); // 売却の記録は消えない
      await _shot('detail_restored_$w');
      // お知らせ（SnackBar）が消えるまで待つ
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, '編集'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('💾 保存する'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      expect(find.byType(AddEditScreen), findsNothing);
      expect(ipad().status, GadgetStatus.owned);
      expect(tester.takeException(), isNull);
    });

    testWidgets('幅${w}px・商品リンクがあるときの並び順', (tester) async {
      await _pumpHome(tester, width, height);
      final gp = tester.element(find.byType(HomeScreen)).read<GadgetProvider>();
      final mac = gp.unfiltered.firstWhere((g) => g.name == 'MacBook Air M3');
      await tester.runAsync(() async {
        await gp.updateGadget('u1',
            mac.copyWith(productUrl: 'https://www.amazon.co.jp/dp/B000000000'), []);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('MacBook Air M3'));
      await tester.pumpAndSettle();
      double y(String t) => tester.getCenter(find.textContaining(t).last).dy;
      final ys = [for (final t in ['検討中', 'Amazonで見る', '売却を記録', 'ガジェット情報', '閉じる']) y(t)];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(tester.takeException(), isNull);
      await _shot('detail_link_$w');
    });

    testWidgets('幅${w}px・価格を「不明」にして保存→詳細にすぐ反映', (tester) async {
      await _pumpHome(tester, width, height);
      final gp = tester.element(find.byType(HomeScreen)).read<GadgetProvider>();
      await tester.tap(find.text('MacBook Air M3'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, '編集'));
      await tester.pumpAndSettle();
      expect(find.byType(AddEditScreen), findsOneWidget);

      // 価格・購入日・購入場所を「不明」に
      final checks = find.descendant(of: find.byType(AddEditScreen), matching: find.byType(Checkbox));
      await tester.ensureVisible(checks.at(0));
      await tester.tap(checks.at(0));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('❓ 不明').first);
      await tester.tap(find.text('❓ 不明').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(checks.at(1));
      await tester.tap(checks.at(1));
      await tester.pumpAndSettle();
      // 不明にした入力欄は無効
      final priceField = find.descendant(
          of: find.byType(AddEditScreen), matching: find.byType(TextField)).at(3);
      expect(tester.widget<TextField>(priceField).enabled, isFalse);
      expect(tester.takeException(), isNull);
      await _shot('form_unknown_$w');

      await tester.runAsync(() async {
        await tester.tap(find.text('💾 保存する'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      final mac = gp.unfiltered.firstWhere((g) => g.name == 'MacBook Air M3');
      expect(mac.purchasePrice, isNull);
      expect(mac.purchaseDate, isNull);
      expect(mac.unknownFields,
          {UnknownField.purchasePrice, UnknownField.purchaseDate, UnknownField.purchaseShop});

      // 詳細画面（開いたまま）が最新の内容になっている
      final detail = find.byType(DetailScreen);
      expect(detail, findsOneWidget);
      expect(find.descendant(of: detail, matching: find.text('¥164,800')), findsNothing);
      expect(find.descendant(of: detail, matching: find.text('不明')), findsNWidgets(3));
      expect(tester.takeException(), isNull);
      await _shot('detail_unknown_$w');
    });
  }
}

/// 画像の元のサイズ（px）
Future<Size> _decodeSize(ImageProvider provider) {
  final c = Completer<Size>();
  final stream = provider.resolve(ImageConfiguration.empty);
  late ImageStreamListener l;
  l = ImageStreamListener((info, _) {
    stream.removeListener(l);
    c.complete(Size(info.image.width.toDouble(), info.image.height.toDouble()));
  });
  stream.addListener(l);
  return c.future;
}
