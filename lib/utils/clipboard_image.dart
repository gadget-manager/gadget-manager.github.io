// lib/utils/clipboard_image.dart
//
// クリップボードから画像（PNG/JPEG）を読み、保存用に縮小・圧縮する。

import 'dart:async';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:super_clipboard/super_clipboard.dart';

/// 貼り付け画像の長辺の最大px（Firestoreの1ドキュメント1MB制限に収めるため）
const _maxSide = 1280;
const _jpegQuality = 80;

/// リーダーから最初に見つかったPNG/JPEG画像を読む。なければnull。
Future<Uint8List?> readImageFromReader(ClipboardReader reader) async {
  for (final format in [Formats.png, Formats.jpeg]) {
    if (!reader.canProvide(format)) continue;
    final completer = Completer<Uint8List?>();
    final progress = reader.getFile(
      format,
      (file) async {
        try {
          completer.complete(await file.readAll());
        } catch (e) {
          if (!completer.isCompleted) completer.completeError(e);
        }
      },
      onError: (e) {
        if (!completer.isCompleted) completer.completeError(e);
      },
    );
    if (progress == null) continue;
    final bytes = await completer.future;
    if (bytes != null && bytes.isNotEmpty) return bytes;
  }
  return null;
}

/// システムのクリップボードから画像を読む（ボタン操作用）。
/// クリップボードが使えない／画像がない場合はnull。
Future<Uint8List?> readClipboardImage() async {
  final clipboard = SystemClipboard.instance;
  if (clipboard == null) return null;
  final reader = await clipboard.read();
  return readImageFromReader(reader);
}

/// 長辺 [_maxSide] px 以内に縮小し、JPEG（品質80）に変換する。
/// 透過部分は白で塗る。デコードできなければnull。
Uint8List? compressPastedImage(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  var image = decoded;
  final longSide = image.width > image.height ? image.width : image.height;
  if (longSide > _maxSide) {
    image = image.width >= image.height
        ? img.copyResize(image, width: _maxSide, interpolation: img.Interpolation.average)
        : img.copyResize(image, height: _maxSide, interpolation: img.Interpolation.average);
  }
  if (image.hasAlpha) {
    final bg = img.Image(width: image.width, height: image.height)
      ..clear(img.ColorRgb8(255, 255, 255));
    image = img.compositeImage(bg, image);
  }
  return img.encodeJpg(image, quality: _jpegQuality);
}
