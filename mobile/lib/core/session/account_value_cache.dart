import 'dart:convert';

import '../storage/credential_vault.dart';

/// One value the signed-in account keeps on the device between launches (its
/// timetable, its graduation progress): in memory, in the vault under [key],
/// written one at a time. A damaged entry, or another account's, is absent.
class AccountValueCache<T extends Object> {
  AccountValueCache({
    required this.vault,
    required this.key,
    required this.decode,
    required this.encode,
    required this.accountOf,
  });
  final CredentialVault vault;
  final String key;
  final T Function(Map<String, dynamic> json) decode;
  final Map<String, dynamic> Function(T value) encode;
  final String Function(T value) accountOf;

  T? value;
  Future<void>? _write;
  int _revision = 0;

  /// Goes up with every [save], so a slow [read] never undoes a newer one.
  int get revision => _revision;

  Future<T?> read(String account) async {
    try {
      final raw = await vault.read(key);
      if (raw == null || raw.isEmpty) return null;
      final saved = decode(jsonDecode(raw) as Map<String, dynamic>);
      return accountOf(saved) == account ? saved : null;
    } catch (_) {
      return null;
    }
  }

  /// Takes what [read] found at [since], unless something was saved since.
  void restore(T? found, int since) {
    if (since == _revision) value = found;
  }

  /// [guard] throws once the session that owns [next] has ended.
  Future<void> save(T next, {required void Function() guard}) {
    guard();
    final previous = _write;
    return _write = () async {
      try {
        await previous;
      } catch (_) {}
      guard();
      await vault.write(key, jsonEncode(encode(next)));
      guard();
      value = next;
      _revision++;
    }();
  }

  /// Waits for a write in flight; logout clears the vault after it.
  Future<void> settle() async {
    try {
      await _write;
    } catch (_) {}
  }
}
