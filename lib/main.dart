// lib/main.dart

import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth, Persistence, User;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/category_provider.dart';
import 'providers/gadget_provider.dart';
import 'providers/sale_platform_provider.dart';
import 'providers/status_provider.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';
import 'utils/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ja_JP');
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    // Web・Android 共にログアウトするまでログイン状態を維持
    if (kIsWeb) {
      await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
    }
    // Android はデフォルトで永続化済み（追加設定不要）
  } catch (e) {
    debugPrint('Firebase init error: $e');
  }
  runApp(const GadgetApp());
}

class GadgetApp extends StatelessWidget {
  // auth・gadgetsはテストで偽のFirebaseを渡すための引数。通常は省略する。
  final AuthProvider? auth;
  final GadgetProvider? gadgets;
  const GadgetApp({super.key, this.auth, this.gadgets});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => auth ?? AuthProvider()),
        ChangeNotifierProvider(create: (_) => gadgets ?? GadgetProvider()),
        ChangeNotifierProvider(create: (_) => SalePlatformProvider()),
        ChangeNotifierProvider(create: (_) => PurchaseShopProvider()),
        ChangeNotifierProvider(create: (_) => StatusProvider()),
        ChangeNotifierProvider(create: (_) => CategoryProvider()),
      ],
      child: MaterialApp(
        title: 'ガジェット記録',
        theme: AppTheme.theme,
        debugShowCheckedModeBanner: false,
        locale: const Locale('ja', 'JP'),
        supportedLocales: const [Locale('ja', 'JP'), Locale('en', 'US')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const _Root(),
      ),
    );
  }
}

/// 起動時の流れ（栞と同じ）：
/// ログイン済み（currentUserあり）→ スプラッシュの後すぐホーム。
/// 未確定 → ログイン状態がわかるまでスプラッシュ → 未ログインならウェルカム（ログイン）画面。
/// ログイン・ログアウトでログイン状態が変わると、もう一度スプラッシュを挟んで切り替える。
class _Root extends StatefulWidget {
  const _Root();

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  late final AuthProvider _auth = context.read<AuthProvider>();
  late final Stream<User?> _authStream = _auth.authStateChanges;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      initialData: _auth.user,
      builder: (context, snapshot) {
        final user = snapshot.data;
        if (user == null && snapshot.connectionState == ConnectionState.waiting) {
          return const SplashScreen();
        }
        return SplashGate(
          key: ValueKey(user?.uid),
          child: user != null ? _AuthedRoot(uid: user.uid) : const LoginScreen(),
        );
      },
    );
  }
}

class _AuthedRoot extends StatefulWidget {
  final String uid;
  const _AuthedRoot({required this.uid});

  @override
  State<_AuthedRoot> createState() => _AuthedRootState();
}

class _AuthedRootState extends State<_AuthedRoot> {
  late final GadgetProvider _gp;

  @override
  void initState() {
    super.initState();
    _gp = context.read<GadgetProvider>();
    // GadgetProviderを初期化（Firestoreリスナー開始）
    WidgetsBinding.instance.addPostFrameCallback((_) => _gp.init(widget.uid));
  }

  @override
  void dispose() {
    // ログアウト・アカウント削除でホームを離れたら購読を止める
    _gp.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const HomeScreen();
}
