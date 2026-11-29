// Placeholder. Generate the real file with:
//   dart pub global activate flutterfire_cli
//   flutterfire configure --project=<your-prod-project> --platforms=android,ios \
//     --out=lib/app/firebase_options_prod.dart
// The generated file defines `DefaultFirebaseOptions.currentPlatform`.
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
        'Production Firebase is not configured yet. Run `flutterfire configure` '
        '(see README) or build with --dart-define=ENV=dev to use the emulators.',
      );
}
