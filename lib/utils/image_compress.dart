// lib/utils/image_compress.dart
//
// 保存用の画像の縮小・圧縮。
//   フルサイズ（詳細画面用）：長辺1200px・JPEG品質85
//   サムネイル（一覧カード用）：長辺400px・JPEG品質80

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

const kFullMaxSide = 1200;
const kFullQuality = 85;
const kThumbMaxSide = 400;
const kThumbQuality = 80;

/// 長辺 [maxSide] px 以内に縮小し（小さい画像は拡大しない）、JPEGに変換する。
/// 透過部分は白で塗る。読み込めない画像はnull。
Future<Uint8List?> compressImage(
  Uint8List bytes, {
  int maxSide = kFullMaxSide,
  int quality = kFullQuality,
}) async {
  ui.Image? image;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    image = (await codec.getNextFrame()).image;
    codec.dispose();

    final scale = math.min(1.0, maxSide / math.max(image.width, image.height));
    final w = math.max(1, (image.width * scale).round());
    final h = math.max(1, (image.height * scale).round());

    // 一度に大きく縮めると粗くなるので、半分ずつ縮めてから目的のサイズにする
    while (image!.width >= w * 2 && image.height >= h * 2) {
      image = await _redraw(image, (image.width / 2).ceil(), (image.height / 2).ceil());
    }
    image = await _redraw(image, w, h);

    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    return img.encodeJpg(
      img.Image.fromBytes(width: w, height: h, bytes: data.buffer, numChannels: 4),
      quality: quality,
    );
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
  }
}

/// 一覧カード用のサムネイル
Future<Uint8List?> makeThumbnail(Uint8List bytes) =>
    compressImage(bytes, maxSide: kThumbMaxSide, quality: kThumbQuality);

/// [src] を白背景の上に w×h で描き直す（[src] は破棄する）
Future<ui.Image> _redraw(ui.Image src, int w, int h) async {
  final recorder = ui.PictureRecorder();
  final dst = ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble());
  ui.Canvas(recorder)
    ..drawRect(dst, ui.Paint()..color = const ui.Color(0xFFFFFFFF))
    ..drawImageRect(
      src,
      ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
      dst,
      ui.Paint()..filterQuality = ui.FilterQuality.low,
    );
  final picture = recorder.endRecording();
  final out = await picture.toImage(w, h);
  picture.dispose();
  src.dispose();
  return out;
}

/// 写真の合計が保存できる上限を超えていて、縮めても収まらないとき
class ImagesTooLargeException implements Exception {}

/// Base64画像の合計文字数を [budget] 以内に収める。
/// 収まっていれば何もしない。超えるときは、1枚あたりの割り当てより大きい画像だけを
/// 段階的に縮める。URLの画像（http〜）はそのまま。
Future<List<String>> fitImages(List<String> images, int budget) async {
  int total(List<String> l) => l.fold(0, (s, e) => s + e.length);
  if (total(images) <= budget) return images;

  final result = List<String>.from(images);
  final share = budget ~/ images.length;
  const steps = [(1200, 75), (1000, 75), (900, 70), (800, 65), (640, 60)];
  for (final (side, quality) in steps) {
    for (var i = 0; i < images.length; i++) {
      if (result[i].length <= share || images[i].startsWith('http')) continue;
      // 劣化が重ならないよう、毎回もとの画像から作り直す
      final out = await compressImage(base64Decode(images[i]), maxSide: side, quality: quality);
      if (out == null) continue;
      final encoded = base64Encode(out);
      if (encoded.length < result[i].length) result[i] = encoded;
      if (total(result) <= budget) return result;
    }
  }
  throw ImagesTooLargeException();
}
