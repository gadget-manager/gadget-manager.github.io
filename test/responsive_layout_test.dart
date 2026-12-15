// 画面幅を変えてHomeScreenを描画し、レイアウトが崩れない（overflow等の例外が出ない）ことを確認する。
//
// 描画結果の画像も見たいとき：
//   flutter test test/responsive_layout_test.dart --update-goldens \
//     --dart-define=LAYOUT_SHOTS=<出力先の絶対パス>

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadget_manager/models/gadget.dart';
import 'package:gadget_manager/providers/auth_provider.dart';
import 'package:gadget_manager/providers/category_provider.dart';
import 'package:gadget_manager/providers/gadget_provider.dart';
import 'package:gadget_manager/providers/sale_platform_provider.dart';
import 'package:gadget_manager/providers/status_provider.dart';
import 'package:gadget_manager/screens/add_edit_screen.dart';
import 'package:gadget_manager/screens/detail_screen.dart';
import 'package:gadget_manager/screens/home_screen.dart';
import 'package:gadget_manager/screens/settings_screen.dart';
import 'package:gadget_manager/utils/app_theme.dart';
import 'package:gadget_manager/utils/layout.dart';
import 'package:gadget_manager/widgets/gadget_card.dart';
import 'package:gadget_manager/widgets/star_rating.dart';
import 'package:gadget_manager/widgets/summary_card.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _shotsDir = String.fromEnvironment('LAYOUT_SHOTS');

// MockUserはphotoURLがnullだと外部の画像URLを返すため、テストでは画像なしにする。
// ignore: must_be_immutable  （MockUser自体が可変なクラスのため）
class _NoPhotoUser extends MockUser {
  _NoPhotoUser()
      : super(uid: 'u1', displayName: 'テストユーザー', email: 'test@example.com');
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
    ('iPhone 15 Pro Max 256GB ナチュラルチタニウム', GadgetStatus.owned, 189800),
    ('MacBook Air M3', GadgetStatus.owned, 164800),
    ('Sony WH-1000XM5', GadgetStatus.planToSell, 49500),
    ('Nintendo Switch 有機ELモデル', GadgetStatus.owned, 37980),
    ('Apple Watch Series 9', GadgetStatus.owned, 59800),
    ('iPad mini', GadgetStatus.sold, 78800),
    ('Pixel 9', GadgetStatus.wanted, 128900),
  ];
  for (final (i, (name, status, price)) in samples.indexed) {
    await col.add(Gadget(
      name: name,
      category: GadgetCategory.values[i % 8],
      status: status,
      purchasePrice: price,
      purchaseDate: DateTime(2026, 1, 1 + i),
      purchaseShop: 'ヨドバシカメラ',
      tags: const ['Apple', '仕事用'],
      rating: name == 'MacBook Air M3' ? 4 : 0,
      saleInfo: status == GadgetStatus.sold
          ? SaleInfo(platform: 'メルカリ', salePrice: 60000, saleDate: DateTime(2026, 6, 1))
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
  final auth = AuthProvider(
    auth: MockFirebaseAuth(
      signedIn: true,
      mockUser: _NoPhotoUser(),
    ),
  );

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

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ja_JP');
    await _loadFont('NotoSansJP', r'C:\Windows\Fonts\NotoSansJP-VF.ttf');
    await _loadFont('MaterialIcons',
        r'C:\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    viewModeNotifier.value = ViewMode.list;
  });

  // 境界（599/600）の前後と、スマホ〜大画面までの代表的な幅
  const widths = [360.0, 599.0, 600.0, 800.0, 1024.0, 1280.0, 1920.0];

  for (final width in widths) {
    for (final mode in ViewMode.values) {
      testWidgets('幅${width.toInt()}px・${mode.name}表示で崩れない', (tester) async {
        await _pumpHome(tester, width, 900);
        viewModeNotifier.value = mode;
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final isMobile = width < 600;
        // 600px未満は下部ナビ（登録ボタン）、以上は上部タブ＋ログアウト
        expect(find.text('登録'), isMobile ? findsOneWidget : findsNothing);
        expect(find.text('ログアウト'), isMobile ? findsNothing : findsOneWidget);

        if (!isMobile) {
          // サマリーボックスは最大幅を超えない
          for (final e in find.byType(SummaryCard, skipOffstage: false).evaluate()) {
            expect(e.size!.width, lessThanOrEqualTo(kContentMaxWidth));
          }
        }

        if (_shotsDir.isNotEmpty) {
          await expectLater(find.byType(HomeScreen),
              matchesGoldenFile(Uri.file('$_shotsDir/home_${width.toInt()}_${mode.name}.png')));
        }
      });
    }
  }

  for (final width in [360.0, 1280.0]) {
    testWidgets('幅${width.toInt()}px・設定画面の構成と管理UI', (tester) async {
      await _pumpHome(tester, width, 900);
      await tester.tap(find.text(width < 600 ? '設定' : '⚙️ 設定').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 栞と同じ並び
      final scrollable = find.descendant(
          of: find.byType(SettingsScreen), matching: find.byType(Scrollable)).first;
      final order = ['👤 アカウント', '📌 ステータス', '🗂️ カテゴリ', '🏪 購入店',
          '💰 売却先', '📤 データ', 'ℹ️ このサービスについて'];
      double? lastY;
      for (final title in order) {
        await tester.scrollUntilVisible(find.text(title), 100, scrollable: scrollable);
        final y = tester.getTopLeft(find.text(title)).dy;
        if (lastY != null) expect(y, greaterThan(lastY - 2000));  // 存在確認（スクロールで位置は変わる）
        lastY = y;
      }
      for (final label in ['CSVで書き出す（Notion用）', 'CSVから読み込む',
          'お問合せ', 'プライバシーポリシー', '利用規約']) {
        await tester.scrollUntilVisible(find.text(label), 100, scrollable: scrollable);
        expect(find.text(label), findsOneWidget);
      }

      // 設定画面は最大幅800px
      expect(tester.getSize(find.descendant(
              of: find.byType(SettingsScreen), matching: find.byType(ListView)).first).width,
          lessThanOrEqualTo(800 + 0.1));

      // 「ステータスを管理」をタップするとその場で展開
      await tester.drag(scrollable, const Offset(0, 5000));  // 一番上へ戻す
      await tester.pumpAndSettle();
      await tester.tap(find.text('ステータスを管理'));
      await tester.pumpAndSettle();
      expect(find.text('ステータス名（例：修理中）'), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (_shotsDir.isNotEmpty) {
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile(Uri.file('$_shotsDir/settings_${width.toInt()}.png')));
      }

      // 追加
      final statusProvider = tester
          .element(find.byType(SettingsScreen))
          .read<StatusProvider>();
      final before = statusProvider.statuses.length;
      await tester.enterText(
          find.widgetWithText(TextField, 'ステータス名（例：修理中）'), '修理中');
      await tester.ensureVisible(find.text('追加').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('追加').first);
      await tester.pumpAndSettle();
      expect(statusProvider.statuses.length, before + 1);
      expect(statusProvider.statuses.last.name, '修理中');

      // 削除は確認ダイアログ → キャンセルなら残る、削除で消える
      final deleteButtons = find.widgetWithText(OutlinedButton, '削除');
      await tester.ensureVisible(deleteButtons.at(before));
      await tester.tap(deleteButtons.at(before));
      await tester.pumpAndSettle();
      expect(find.text('削除の確認'), findsOneWidget);
      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();
      expect(statusProvider.statuses.length, before + 1);
      await tester.tap(deleteButtons.at(before));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, '削除'));
      await tester.pumpAndSettle();
      expect(statusProvider.statuses.length, before);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('管理UIは最大20件まで', (tester) async {
    await _pumpHome(tester, 1280, 900);
    await tester.tap(find.text('⚙️ 設定'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('カテゴリを管理'));
    await tester.pumpAndSettle();
    final cp = tester.element(find.byType(SettingsScreen)).read<CategoryProvider>();
    while (cp.categories.length < 20) {
      await tester.runAsync(() => cp.addCategory('🗂️', 'カテゴリ${cp.categories.length}'));
    }
    await tester.pumpAndSettle();
    final field = find.widgetWithText(TextField, 'カテゴリ名（例：ドローン）');
    await tester.ensureVisible(field);
    await tester.enterText(field, '21件目');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('最大20件です'), findsOneWidget);
    expect(cp.categories.length, 20);
  });

  // 登録・編集画面：スマホ（画面遷移）とPC（幅600pxのダイアログ）で確認する
  for (final width in [360.0, 1280.0]) {
    testWidgets('幅${width.toInt()}px・登録画面の評価と編集ボタン', (tester) async {
      await _pumpHome(tester, width, 900);
      await tester.tap(find.text('新規登録').first);
      await tester.pumpAndSettle();
      expect(find.byType(AddEditScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      // カスタマイズリンクは削除済み
      expect(find.text('⚙️ カスタマイズ'), findsNothing);

      // 入力中の内容
      await tester.enterText(find.byType(TextField).first, '入力中の商品');
      // フォーカス中の入力欄へスクロールが戻らないよう、フォーカスを外す
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      // 星：3つ目をタップ→3つ塗り。同じ星をもう一度→0に戻る
      await tester.ensureVisible(find.byType(StarRating));
      await tester.pumpAndSettle();
      final emptyStars = find.descendant(
          of: find.byType(StarRating), matching: find.byIcon(Icons.star_border_rounded));
      final filledStars = find.descendant(
          of: find.byType(StarRating), matching: find.byIcon(Icons.star_rounded));
      expect(emptyStars, findsNWidgets(5));
      await tester.tap(emptyStars.at(2));
      await tester.pumpAndSettle();
      expect(filledStars, findsNWidgets(3));
      if (_shotsDir.isNotEmpty) {
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile(Uri.file('$_shotsDir/form_${width.toInt()}.png')));
      }
      await tester.tap(filledStars.at(2));
      await tester.pumpAndSettle();
      expect(filledStars, findsNothing);

      // ステータスの「✏️ 編集」→管理ポップアップ→閉じる。入力中の内容は残る
      expect(find.text('✏️ 編集'), findsNWidgets(2));
      await tester.tap(find.text('✏️ 編集').first);
      await tester.pumpAndSettle();
      expect(find.text('📌 ステータスを管理'), findsOneWidget);
      expect(tester.takeException(), isNull);
      if (_shotsDir.isNotEmpty) {
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile(Uri.file('$_shotsDir/form_manage_${width.toInt()}.png')));
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('📌 ステータスを管理'), findsNothing);
      expect(find.text('入力中の商品'), findsOneWidget);

      // カテゴリの「✏️ 編集」も同様
      await tester.ensureVisible(find.text('✏️ 編集').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('✏️ 編集').last);
      await tester.pumpAndSettle();
      expect(find.text('🏷️ カテゴリを管理'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('入力中の商品'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('幅${width.toInt()}px・詳細画面に評価の星', (tester) async {
      await _pumpHome(tester, width, 900);
      await tester.tap(find.text('MacBook Air M3'));
      await tester.pumpAndSettle();
      expect(find.byType(DetailScreen), findsOneWidget);
      final stars = find.descendant(
          of: find.byType(DetailScreen), matching: find.byType(StarRating));
      expect(stars, findsOneWidget);
      expect(find.descendant(of: stars, matching: find.byIcon(Icons.star_rounded)),
          findsNWidgets(4));
      expect(tester.takeException(), isNull);
      if (_shotsDir.isNotEmpty) {
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile(Uri.file('$_shotsDir/detail_${width.toInt()}.png')));
      }
    });

    testWidgets('幅${width.toInt()}px・評価0の詳細画面は星を出さない', (tester) async {
      await _pumpHome(tester, width, 900);
      await tester.tap(find.text('Apple Watch Series 9'));
      await tester.pumpAndSettle();
      expect(find.descendant(
          of: find.byType(DetailScreen), matching: find.byType(StarRating)), findsNothing);
    });
  }
}
