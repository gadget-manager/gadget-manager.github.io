// lib/providers/auth_provider.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthProvider extends ChangeNotifier {
  final FirebaseAuth _auth;
  final FirebaseFirestore? _dbOverride;

  // google_sign_in はAndroid版だけで使う。
  // Web版はFirebase AuthのsignInWithPopupでログインする（origin_mismatch対策）。
  final GoogleSignIn? _googleSignIn;

  User? get user => _auth.currentUser;
  bool get isSignedIn => user != null;
  String? get uid => user?.uid;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // auth・googleSignIn・dbはテストで差し替えるための引数。通常は省略する。
  AuthProvider({FirebaseAuth? auth, GoogleSignIn? googleSignIn, FirebaseFirestore? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _dbOverride = db,
        _googleSignIn = googleSignIn ??
            (kIsWeb
                ? null
                : GoogleSignIn(
                    clientId: '975111715140-3sq20od27ck212g5r97isgn8t8ca9blr.apps.googleusercontent.com',
                  )) {
    _auth.authStateChanges().listen((_) => notifyListeners());
  }

  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  Future<void> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        // ログアウトするまでログイン状態を維持する
        await _auth.setPersistence(Persistence.LOCAL);
        final provider = GoogleAuthProvider()..addScope('email');
        await _auth.signInWithPopup(provider);
        return;
      }
      final googleUser = await _googleSignIn!.signIn();
      if (googleUser == null) return;
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken:     googleAuth.idToken,
      );
      await _auth.signInWithCredential(credential);
    } catch (e) {
      debugPrint('Google sign-in error: $e');
      rethrow;
    }
  }

  Future<void> signOut() async {
    await _googleSignIn?.signOut();
    await _auth.signOut();
  }

  /// アカウント削除：Googleで再認証 → users/{uid} 配下を全削除 → アカウント削除。
  /// 成功でtrue。再認証のキャンセルや失敗はfalse（データは消さない）。
  Future<bool> deleteAccount() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      // Firebaseのアカウント削除には直近のログインが必要なので、先に再認証する
      if (kIsWeb) {
        await user.reauthenticateWithPopup(GoogleAuthProvider());
      } else {
        final googleUser = await _googleSignIn!.signIn();
        if (googleUser == null) return false;
        final googleAuth = await googleUser.authentication;
        await user.reauthenticateWithCredential(GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken:     googleAuth.idToken,
        ));
      }

      await _deleteUserData(user.uid);
      await user.delete();
      await _googleSignIn?.signOut();
      return true;
    } catch (e) {
      debugPrint('アカウント削除エラー: $e');
      return false;
    }
  }

  // users/{uid} 配下のサブコレクションのドキュメントと、users/{uid} 自体を削除する。
  Future<void> _deleteUserData(String uid) async {
    final userDoc = _db.collection('users').doc(uid);
    const subCollections = ['gadgets', 'settings'];
    for (final name in subCollections) {
      final snap = await userDoc.collection(name).get();
      // バッチは1回500件までなので分割する
      for (var i = 0; i < snap.docs.length; i += 400) {
        final batch = _db.batch();
        for (final d in snap.docs.skip(i).take(400)) {
          batch.delete(d.reference);
        }
        await batch.commit();
      }
    }
    await userDoc.delete();
  }
}
