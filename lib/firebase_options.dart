import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// PLACEHOLDER. Do not fill this in by hand.
///
/// Run `flutterfire configure` from the project root (see README.md, step 3)
/// and it will overwrite this entire file with the real, correct values for
/// every platform you select. Committing hand-typed API keys here is a
/// common source of "it works on my machine" bugs — let the CLI generate it.
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
      default:
        return android;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyB283cBKw78p8fBndRSYZICh2Vre11BVJk',
    appId: '1:902290548386:web:aac034f0f980e237aa19fb',
    messagingSenderId: '902290548386',
    projectId: 'debatetabsoftware',
    authDomain: 'debatetabsoftware.firebaseapp.com',
    storageBucket: 'debatetabsoftware.firebasestorage.app',
    measurementId: 'G-TZ87EVEV01',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCov87zDLXbkT2wcp3McHRdm__oZnGKhwY',
    appId: '1:902290548386:android:3876300563299f7eaa19fb',
    messagingSenderId: '902290548386',
    projectId: 'debatetabsoftware',
    storageBucket: 'debatetabsoftware.firebasestorage.app',
  );
}
