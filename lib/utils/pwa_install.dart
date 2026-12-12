// lib/utils/pwa_install.dart
//
// Web版の「ホーム画面にショートカットを追加」。web/index.html で保持している
// ブラウザのインストール案内（beforeinstallprompt）を表示する。Web以外では常にfalse。

export 'pwa_install_stub.dart'
    if (dart.library.js_interop) 'pwa_install_web.dart';
