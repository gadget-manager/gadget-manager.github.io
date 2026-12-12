// lib/screens/splash_screen.dart

import 'package:flutter/material.dart';
import '../utils/app_theme.dart';

/// 起動時・Googleログイン直後に表示するスプラッシュ（ロゴがフェード＋下から上へ浮かび上がる）。
/// [onDone] を渡すと、アニメーション終了後に一度だけ呼ばれる。
class SplashScreen extends StatefulWidget {
  final VoidCallback? onDone;
  const SplashScreen({super.key, this.onDone});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero)
        .animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    final onDone = widget.onDone;
    if (onDone != null) {
      Future.delayed(const Duration(milliseconds: 950), () {
        if (mounted) onDone();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: FadeTransition(
          opacity: _fade,
          child: SlideTransition(
            position: _slide,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 100, height: 100,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: const Center(child: Text('📦', style: TextStyle(fontSize: 50))),
                ),
                const SizedBox(height: 20),
                const Text('ガジェット記録',
                    style: TextStyle(
                        color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [child] を表示する前に一度だけ[SplashScreen]を挟むゲート。
/// keyを変えて再生成すると再びスプラッシュを再生する（＝ログイン状態が変わった時に使う）。
class SplashGate extends StatefulWidget {
  final Widget child;
  const SplashGate({super.key, required this.child});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return SplashScreen(onDone: () {
      if (mounted) setState(() => _done = true);
    });
  }
}
