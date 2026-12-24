import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

enum UnlockResult {
  unlocked,
  cancelled,

  /// Too many wrong tries: Android refuses more for a while.
  tooManyTries,

  /// The phone has no fingerprint, face, PIN, pattern or password.
  noPhoneLock,
}

/// Asks for the phone's own fingerprint, face, PIN, pattern or password. The app
/// only learns whether it was right.
Future<UnlockResult> askPhoneLock() async {
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) return UnlockResult.noPhoneLock;
    return await auth.authenticate(localizedReason: 'Unlock FinPilot AI')
        ? UnlockResult.unlocked
        : UnlockResult.cancelled;
  } on LocalAuthException catch (e) {
    return switch (e.code) {
      LocalAuthExceptionCode.noCredentialsSet => UnlockResult.noPhoneLock,
      LocalAuthExceptionCode.temporaryLockout ||
      LocalAuthExceptionCode.biometricLockout =>
        UnlockResult.tooManyTries,
      _ => UnlockResult.cancelled,
    };
  } on PlatformException {
    return UnlockResult.cancelled;
  }
}

/// Hides the app's contents in Android's list of recent apps.
Future<void> hideFromRecents(bool hide) async {
  try {
    await const MethodChannel('finpilot/privacy').invokeMethod('hideFromRecents', hide);
  } on MissingPluginException {
    // Not on Android, such as in tests.
  } on PlatformException {
    // The lock itself still works.
  }
}
