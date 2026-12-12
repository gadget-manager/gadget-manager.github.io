// lib/utils/pwa_install_web.dart（Web）

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// インストール案内を表示し、ユーザーが追加したらtrue。
/// ブラウザが案内を出せない状態（対応外・インストール済みなど）ならfalse。
Future<bool> triggerPwaInstall() async {
  if (!globalContext.has('triggerPwaInstall')) return false;
  final result = globalContext.callMethod<JSPromise<JSBoolean>>('triggerPwaInstall'.toJS);
  return (await result.toDart).toDart;
}
