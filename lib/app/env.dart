/// Build environment, chosen with `--dart-define=ENV=dev|prod` (default: dev).
///
/// dev  -> Firebase Emulator Suite (project demo-mefinon), no real cloud resources.
/// prod -> the real Firebase project configured by `flutterfire configure`.
enum AppEnv { dev, prod }

class Env {
  Env._();

  static const String _raw = String.fromEnvironment('ENV', defaultValue: 'dev');
  static AppEnv get current => _raw == 'prod' ? AppEnv.prod : AppEnv.dev;
  static bool get isDev => current == AppEnv.dev;

  /// Host of the emulators. 10.0.2.2 reaches the host machine from the Android emulator;
  /// override for a physical device: --dart-define=EMULATOR_HOST=192.168.1.10
  static const String emulatorHost = String.fromEnvironment('EMULATOR_HOST', defaultValue: '');

  static const String functionsRegion = 'asia-southeast1';
}
