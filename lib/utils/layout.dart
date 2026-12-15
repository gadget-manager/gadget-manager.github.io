// lib/utils/layout.dart
//
// 全画面共通の横幅ルール。
// コンテンツは最大 [kContentMaxWidth] で中央寄せし、左右に [kHorizontalPadding] の余白をとる。
// それより狭い画面では全幅（＋左右余白）で表示する。

import 'package:flutter/widgets.dart';

/// コンテンツ列の最大幅（ヘッダー・タブ・SUMMARY・ボタン列・カード一覧・各画面で共通）
const double kContentMaxWidth = 800;

/// コンテンツ列の左右の余白
const double kHorizontalPadding = 16;

/// 子を最大幅 [kContentMaxWidth] に収めて上寄せ・中央寄せにする。
class ContentWidth extends StatelessWidget {
  final Widget child;
  const ContentWidth({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        // 高さは子に合わせる（下部ボタン欄などで縦いっぱいに広がらないように）
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: child,
        ),
      );
}
