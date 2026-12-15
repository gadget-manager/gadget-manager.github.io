// lib/utils/clipboard_image.dart
//
// クリップボードから画像（PNG/JPEG）を読む（縮小・圧縮は image_compress.dart）。

import 'dart:async';
import 'dart:typed_data';

import 'package:super_clipboard/super_clipboard.dart';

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
