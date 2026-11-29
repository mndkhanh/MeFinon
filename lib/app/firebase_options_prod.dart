// Production Firebase options for project "mefinon-app" (equivalent to `flutterfire configure`).
// Firebase client API keys identify the app; access is enforced by security rules and App Check.
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => Platform.isIOS ? ios : android;

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyAGlh0AQU5Vl8vMnV_byyjvqQZc1giO_mY',
    appId: '1:777198086158:android:894571a229d2976e6d345f',
    messagingSenderId: '777198086158',
    projectId: 'mefinon-app',
    storageBucket: 'mefinon-app.firebasestorage.app',
  );

  static const ios = FirebaseOptions(
    apiKey: 'AIzaSyAUPg8DXSjGj0kFQVrKHS5KMeEbc8ixpv0',
    appId: '1:777198086158:ios:b9bdb13e61fc98086d345f',
    messagingSenderId: '777198086158',
    projectId: 'mefinon-app',
    storageBucket: 'mefinon-app.firebasestorage.app',
    iosBundleId: 'com.mefinon.mefinon',
  );
}
