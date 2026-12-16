import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user preferences (biometric lock, default export encryption,
/// and alarm ringtone mode) and wraps OS biometric authentication.
class SettingsService {
  static const String _keyBiometricLock = 'saki_biometric_lock_enabled';
  static const String _keyEncryptExport = 'saki_encrypt_export_default';
  static const String _keyUseSystemRingtone = 'saki_use_system_ringtone';

  final LocalAuthentication _auth = LocalAuthentication();

  Future<bool> getBiometricLockEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyBiometricLock) ?? false;
  }

  Future<void> setBiometricLockEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyBiometricLock, value);
  }

  Future<bool> getEncryptExportDefault() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyEncryptExport) ?? false;
  }

  Future<void> setEncryptExportDefault(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEncryptExport, value);
  }

  /// Defaults to false so both iOS and Android play our bundled sci-fi saki_alarm.wav
  /// directly via USAGE_MEDIA (works reliably even inside HarmonyOS containers).
  Future<bool> getUseSystemRingtone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyUseSystemRingtone) ?? false;
  }

  Future<void> setUseSystemRingtone(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyUseSystemRingtone, value);
  }

  Future<bool> isBiometricSupported() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final supported = await _auth.isDeviceSupported();
      return canCheck || supported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = '请验证身份以解锁 SAKI Mobile',
  }) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } catch (_) {
      return false;
    }
  }
}
