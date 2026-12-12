// lib/firebase_options.dart
// Generated from google-services.json

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError('このプラットフォームはサポートされていません');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey:            'AIzaSyB2FkNUWhWi5FyL8KE3DcOknN7wzV_M5Lk',
    appId:             '1:975111715140:android:a384a9a097582486bdff11',
    messagingSenderId: '975111715140',
    projectId:         'gadget-manager',
    storageBucket:     'gadget-manager.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey:            'YOUR_IOS_API_KEY',
    appId:             'YOUR_IOS_APP_ID',
    messagingSenderId: '975111715140',
    projectId:         'gadget-manager',
    storageBucket:     'gadget-manager.firebasestorage.app',
    iosBundleId:       'com.example.gadgetApp',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey:            'AIzaSyBieqSXqbcztSV-zovcjc1SpVatUIBLnPk',
    appId:             '1:975111715140:web:6241a09d55f0c874bdff11',
    messagingSenderId: '975111715140',
    projectId:         'gadget-manager',
    storageBucket:     'gadget-manager.firebasestorage.app',
    authDomain:        'gadget-manager.firebaseapp.com',
    measurementId:     'G-2GYE6RYE0L',
  );
}