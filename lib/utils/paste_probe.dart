// lib/utils/paste_probe.dart
//
// Webのpasteイベントに画像ファイルが含まれているかを、他の処理より先に調べる。
// （super_clipboard は読み取り開始時に既定の貼り付けを止めてしまうため、
//   文字入力欄での文字の貼り付けを邪魔しないよう事前に判定する）

export 'paste_probe_stub.dart' if (dart.library.js_interop) 'paste_probe_web.dart';
