// lib/widgets/gadget_image.dart

import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

// 画像データがBase64文字列か（従来のFirebase Storage URLではないか）を判定する。
bool isBase64ImageData(String data) =>
    !data.startsWith('http://') && !data.startsWith('https://');

// ガジェット画像の表示ウィジェット。
// Base64文字列（新規保存分）とURL（既存データとの後方互換）の両方に対応する。
class GadgetImage extends StatelessWidget {
  final String data;
  final BoxFit fit;
  final double? width;
  final double? height;
  final WidgetBuilder? placeholder;
  final Widget Function(BuildContext context, Object error)? errorWidget;

  const GadgetImage({
    super.key,
    required this.data,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.placeholder,
    this.errorWidget,
  });

  @override
  Widget build(BuildContext context) {
    if (isBase64ImageData(data)) {
      try {
        final bytes = base64Decode(data);
        return Image.memory(
          bytes,
          fit: fit,
          width: width,
          height: height,
          errorBuilder: (ctx, error, stackTrace) =>
              errorWidget?.call(ctx, error) ?? const SizedBox(),
        );
      } catch (e) {
        return errorWidget?.call(context, e) ?? const SizedBox();
      }
    }
    return CachedNetworkImage(
      imageUrl: data,
      fit: fit,
      width: width,
      height: height,
      placeholder: placeholder != null ? (ctx, _) => placeholder!(ctx) : null,
      errorWidget: errorWidget != null
          ? (ctx, _, error) => errorWidget!(ctx, error)
          : null,
    );
  }
}

/// 画像データ（Base64 または URL）から ImageProvider を作る。
/// 画像の縦横比を先に知りたいとき（詳細画面の高さ合わせ）に使う。
ImageProvider gadgetImageProvider(String data) {
  if (isBase64ImageData(data)) return MemoryImage(base64Decode(data));
  return CachedNetworkImageProvider(data);
}
