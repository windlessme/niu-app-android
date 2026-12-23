import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class CredentialVault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> clear();
}

/// Account-scoped secrets and caches in the device keystore, all under one
/// prefix so logout can remove every one of them without a list to keep in
/// sync. Features name their own keys; only `pendingCleanup` survives
/// [clear], because it records whether clearing finished.
class DeviceCredentialVault implements CredentialVault {
  DeviceCredentialVault(this.storage);
  final FlutterSecureStorage storage;
  static const _prefix = 'niu.session.';
  static const _pendingCleanup = 'pendingCleanup';

  /// Keys written before 1.10 — removed by name if the keystore cannot be
  /// listed.
  static const _knownKeys = [
    'ssoToken',
    'ssoAccount',
    'ssoProfile',
    'moodleToken',
    'moodlePrivateToken',
    'moodleSession',
    'eventSession',
    'librarySession',
    'mailSession',
    'scheduleCache',
    'graduationCache',
    'leaveCache',
    'portalCache',
    'rememberedSchoolLogin',
    'eventFavorites',
    'learningHoursCache',
  ];

  static final _keyShape = RegExp(r'^[A-Za-z][A-Za-z0-9.]*$');

  void _validate(String key) {
    // A plain password must never be stored on its own key.
    if (!_keyShape.hasMatch(key) || key.toLowerCase().contains('password')) {
      throw ArgumentError.value(key, 'key');
    }
  }

  @override
  Future<String?> read(String key) {
    _validate(key);
    return storage.read(key: '$_prefix$key');
  }

  @override
  Future<void> write(String key, String value) {
    _validate(key);
    return storage.write(key: '$_prefix$key', value: value);
  }

  @override
  Future<void> clear() async {
    Iterable<String> keys;
    try {
      keys = (await storage.readAll()).keys
          .where((k) => k.startsWith(_prefix))
          .map((k) => k.substring(_prefix.length));
    } catch (_) {
      keys = _knownKeys;
    }
    Object? failure;
    for (final key in {...keys, ..._knownKeys}) {
      if (key == _pendingCleanup) continue;
      try {
        await storage.delete(key: '$_prefix$key');
      } catch (error) {
        failure ??= error;
      }
    }
    if (failure != null) throw failure;
  }
}
