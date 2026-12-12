// lib/widgets/star_rating.dart

import 'package:flutter/material.dart';
import '../utils/app_theme.dart';

/// 星5つの評価。onChangedを渡すと入力用、省略すると表示専用。
/// 入力用では、タップした星までが塗りつぶされ、同じ星をもう一度タップすると0（未評価）に戻る。
class StarRating extends StatelessWidget {
  final int value;  // 0〜5
  final ValueChanged<int>? onChanged;
  final double size;

  const StarRating({
    super.key,
    required this.value,
    this.onChanged,
    this.size = 28,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final n = i + 1;
        final filled = n <= value;
        final icon = Icon(
          filled ? Icons.star_rounded : Icons.star_border_rounded,
          size: size,
          color: filled ? AppColors.star : Colors.grey.shade400,
        );
        if (onChanged == null) return icon;
        return Semantics(
          button: true,
          label: '星$n',
          child: InkResponse(
            onTap: () => onChanged!(n == value ? 0 : n),
            radius: size * 0.8,
            child: Padding(
              // 指で押しやすいよう、星の周りにタップ領域を確保する
              padding: EdgeInsets.all(size * 0.2),
              child: icon,
            ),
          ),
        );
      }),
    );
  }
}
