import 'dart:js_interop';
import 'package:web/web.dart' as web;

bool _installed = false;
bool _lastPasteHasImage = false;

/// 直前のpasteイベントに画像ファイルが含まれていたか
bool get lastPasteHasImage => _lastPasteHasImage;

/// window にキャプチャ段階のpasteリスナーを登録する。
/// super_clipboard のリスナー（バブル段階）より先に呼ばれる。
void installPasteProbe() {
  if (_installed) return;
  _installed = true;
  web.window.addEventListener(
    'paste',
    ((web.Event e) {
      final files = (e as web.ClipboardEvent).clipboardData?.files;
      var hasImage = false;
      if (files != null) {
        for (var i = 0; i < files.length; i++) {
          if (files.item(i)?.type.startsWith('image/') ?? false) {
            hasImage = true;
            break;
          }
        }
      }
      _lastPasteHasImage = hasImage;
    }).toJS,
    true.toJS,
  );
}
