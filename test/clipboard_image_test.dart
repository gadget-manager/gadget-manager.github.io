import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gadget_manager/models/gadget.dart';
import 'package:gadget_manager/providers/gadget_provider.dart';
import 'package:gadget_manager/utils/image_compress.dart';
import 'package:image/image.dart' as img;

/// 圧縮しにくい（ノイズの多い）画像
Uint8List _noisy(int w, int h, int seed, {int amount = 256}) {
  final r = Random(seed);
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    final base = (256 - amount) * p.x ~/ w;
    p.setRgb(base + r.nextInt(amount), base + r.nextInt(amount), base + r.nextInt(amount));
  }
  return img.encodeJpg(im, quality: 85);
}

Gadget _gadget({String? id, List<String> images = const [], String? thumb}) => Gadget(
    id: id, name: 'x', category: GadgetCategory.other, status: GadgetStatus.owned,
    imageUrls: images, thumbnail: thumb);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('大きな透過PNGは長辺1200のJPEG、透過部分は白', () async {
    final src = img.Image(width: 3000, height: 1500, numChannels: 4)
      ..clear(img.ColorRgba8(255, 0, 0, 0));
    final decoded = img.decodeJpg((await compressImage(img.encodePng(src)))!)!;
    expect((decoded.width, decoded.height), (1200, 600));
    final p = decoded.getPixel(10, 10);
    expect(p.r, greaterThan(240));
    expect(p.g, greaterThan(240));
  });

  test('小さい画像は拡大しない・色が保たれる', () async {
    final src = img.Image(width: 300, height: 400)..clear(img.ColorRgb8(20, 60, 220));
    final decoded = img.decodeJpg((await compressImage(img.encodePng(src)))!)!;
    expect((decoded.width, decoded.height), (300, 400));
    final p = decoded.getPixel(150, 200);
    expect(p.r, closeTo(20, 8));
    expect(p.b, closeTo(220, 8));
  });

  test('画像でないデータはnull', () async {
    expect(await compressImage(Uint8List.fromList([1, 2, 3])), isNull);
  });

  test('保存：フルサイズはそのまま、長辺400のサムネイルが付く', () async {
    final db = FakeFirebaseFirestore();
    final gp = GadgetProvider(db: db);
    final full = (await compressImage(_noisy(1600, 800, 1, amount: 30)))!;
    await gp.addGadget('u1', _gadget(), [full]);
    final doc = (await db.collection('users/u1/gadgets').get()).docs.single;
    final g = Gadget.fromDoc(doc);
    expect(g.imageUrls.single == base64Encode(full), isTrue);
    final thumb = img.decodeJpg(base64Decode(g.thumbnail!))!;
    expect((thumb.width, thumb.height), (400, 200));
    expect(g.listImage == g.thumbnail, isTrue);

    // 写真を変えない更新ではサムネイルも写真も変わらない
    await gp.updateGadget('u1', g.copyWith(status: GadgetStatus.pastOwned), []);
    final g2 = Gadget.fromDoc(await doc.reference.get());
    expect(g2.thumbnail == g.thumbnail, isTrue);
    expect(g2.imageUrls.single == g.imageUrls.single, isTrue);

    // 写真を全部外すとサムネイルも消える
    await gp.updateGadget('u1', _gadget(id: g.id), []);
    final g3 = Gadget.fromDoc(await doc.reference.get());
    expect(g3.thumbnail, isNull);
    expect(g3.listImage, isNull);
  });

  test('5枚で1MBを超えるときは自動で縮めて収める', () async {
    final db = FakeFirebaseFirestore();
    final gp = GadgetProvider(db: db);
    final files = [for (var i = 0; i < 5; i++) _noisy(1200, 900, i, amount: 90)];
    expect(files.fold<int>(0, (s, f) => s + f.length), greaterThan(1048576));
    await gp.addGadget('u1', _gadget(), files);
    final g = Gadget.fromDoc((await db.collection('users/u1/gadgets').get()).docs.single);
    expect(g.imageUrls.length, 5);
    final size = g.imageUrls.fold<int>(g.thumbnail!.length, (s, e) => s + e.length);
    expect(size, lessThan(1048576));
  });
}
