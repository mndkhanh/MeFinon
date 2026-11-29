import 'package:firebase_core/firebase_core.dart';

/// Options for the local Emulator Suite. "demo-*" project ids never touch real
/// Firebase resources, so these values are intentionally fake.
const devFirebaseOptions = FirebaseOptions(
  apiKey: 'demo-api-key',
  appId: '1:000000000000:android:0000000000000000000000',
  messagingSenderId: '000000000000',
  projectId: 'demo-mefinon',
  storageBucket: 'demo-mefinon.appspot.com',
  iosBundleId: 'com.mefinon.mefinon',
);
