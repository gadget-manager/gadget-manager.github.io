import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadget_manager/utils/clipboard_image.dart';
import 'package:image/image.dart' as img;

void main() {
  test('大きな透過PNGは長辺1280以内のJPEGになる', () {
    final src = img.Image(width: 3000, height: 1500, numChannels: 4)
      ..clear(img.ColorRgba8(255, 0, 0, 0));
    final out = compressPastedImage(img.encodePng(src))!;
    final decoded = img.decodeJpg(out)!;
    expect(decoded.width, 1280);
    expect(decoded.height, 640);
    // 透過部分は白
    final p = decoded.getPixel(10, 10);
    expect(p.r, greaterThan(240));
    expect(p.g, greaterThan(240));
  });

  test('小さい画像はサイズそのまま', () {
    final src = img.Image(width: 300, height: 400)..clear(img.ColorRgb8(0, 0, 255));
    final decoded = img.decodeJpg(compressPastedImage(img.encodeJpg(src))!)!;
    expect(decoded.width, 300);
    expect(decoded.height, 400);
  });

  test('画像でないデータはnull', () {
    expect(compressPastedImage(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
