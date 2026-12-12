// 起動の流れ（栞と同じ）：スプラッシュ → ログイン済みならホーム／未ログインならウェルカム画面。

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadget_manager/main.dart';
import 'package:gadget_manager/providers/auth_provider.dart';
import 'package:gadget_manager/providers/gadget_provider.dart';
import 'package:gadget_manager/screens/home_screen.dart';
import 'package:gadget_manager/screens/login_screen.dart';
import 'package:gadget_manager/screens/splash_screen.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

// MockUserはphotoURLがnullだと外部の画像URLを返すため、テストでは画像なしにする。
// ignore: must_be_immutable  （MockUser自体が可変なクラスのため）
class _NoPhotoUser extends MockUser {
  _NoPhotoUser() : super(uid: 'u1', displayName: 'テストユーザー', email: 'test@example.com');
  @override
  String? get photoURL => null;
}

// 本物のFirebaseAuthは購読するたびに現在のログイン状態を最初に通知するが、
// MockFirebaseAuthは最初の購読者にしか通知しないため、本物と同じ動きにそろえる。
class _ReplayingMockAuth extends MockFirebaseAuth {
  _ReplayingMockAuth({required super.signedIn, required super.mockUser});
  @override
  Stream<User?> authStateChanges() async* {
    yield currentUser;
    yield* super.authStateChanges();
  }
}

Future<MockFirebaseAuth> _pumpApp(WidgetTester tester,
    {required bool signedIn, double width = 1280}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final mockAuth = _ReplayingMockAuth(signedIn: signedIn, mockUser: _NoPhotoUser());
  await tester.pumpWidget(GadgetApp(
    auth: AuthProvider(auth: mockAuth),
    gadgets: GadgetProvider(db: FakeFirebaseFirestore() as FirebaseFirestore),
  ));
  return mockAuth;
}

/// スプラッシュのアニメーション（約1秒）を進めて落ち着くまで待つ。
Future<void> _finishSplash(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 1000));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('ja_JP'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('未ログイン：スプラッシュ → ウェルカム画面', (tester) async {
    await _pumpApp(tester, signedIn: false);
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);

    await _finishSplash(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Googleでログイン'), findsOneWidget);
    // ログイン画面は最大幅800pxで中央寄せ
    final content = find.ancestor(
        of: find.text('Googleでログイン'),
        matching: find.byWidgetPredicate((w) =>
            w is ConstrainedBox && w.constraints.maxWidth == 800));
    expect(content, findsOneWidget);
    expect(tester.getSize(content).width, lessThanOrEqualTo(800));
    expect(tester.getCenter(content).dx, closeTo(640, 1));
  });

  testWidgets('ログイン済み：スプラッシュ → ホーム', (tester) async {
    await _pumpApp(tester, signedIn: true);
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);

    await _finishSplash(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);
  });

  testWidgets('ログアウトするとスプラッシュを挟んでウェルカム画面に戻る', (tester) async {
    final mockAuth = await _pumpApp(tester, signedIn: true);
    await tester.pump();
    await _finishSplash(tester);
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.runAsync(mockAuth.signOut);
    await tester.pump();
    expect(find.byType(SplashScreen), findsOneWidget);
    await _finishSplash(tester);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
  });
}
