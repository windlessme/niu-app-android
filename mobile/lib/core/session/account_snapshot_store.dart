import 'dart:async';
import 'dart:convert';

import 'campus_session.dart';
import 'session_coordinator.dart';

/// Named snapshots of school pages for the signed-in account, kept together
/// in one vault entry: `{version, account, snapshots: {name: {updatedAt,
/// data}}}`. The shared rules for every such cache:
///
/// - readable only by the account that wrote it, not in demo mode unless
///   [inDemo];
/// - a damaged, foreign or older-version entry reads as empty, never as an
///   error;
/// - writes run one at a time, are refused once the session changed, and
///   logout waits for them (see [CampusSession.writeForAccount]).
class AccountSnapshotStore {
  AccountSnapshotStore(
    this.session,
    this.key, {
    this.version = 1,
    this.validate,
    this.inDemo = false,
  });
  final CampusSession session;

  /// Vault key, e.g. `portalCache`.
  final String key;
  final int version;

  /// Throws [FormatException] for snapshots this cache must not return.
  final void Function(Map<String, dynamic> snapshots)? validate;

  /// Whether the review demo may read and write it too.
  final bool inDemo;

  Future<void>? _write;

  /// Every snapshot of the current account, or `{}`.
  Future<Map<String, dynamic>> readAll() async {
    final owner = session.account;
    if (owner == null || (session.isDemo && !inDemo)) return {};
    final epoch = session.coordinator.epoch;
    final raw = await session.vault.read(key);
    _guard(epoch, owner);
    return _decode(raw, owner);
  }

  Map<String, dynamic> _decode(String? raw, String owner) {
    try {
      final json = jsonDecode(raw ?? '');
      if (json is! Map ||
          json['version'] != version ||
          json['account'] != owner ||
          json['snapshots'] is! Map) {
        return {};
      }
      final snapshots = Map<String, dynamic>.from(json['snapshots'] as Map);
      validate?.call(snapshots);
      return snapshots;
    } catch (_) {
      return {};
    }
  }

  /// Replaces all snapshots for [owner], as of [epoch].
  Future<void> writeAll(
    Map<String, dynamic> snapshots, {
    required int epoch,
    required String owner,
  }) => _enqueue(() async {
    validate?.call(snapshots);
    await session.writeForAccount(epoch, owner, key, _encode(snapshots, owner));
  });

  /// Sets one snapshot, keeping the others.
  Future<void> put(
    String name,
    Map<String, dynamic> data, {
    required int epoch,
    required String owner,
    DateTime? now,
  }) => _enqueue(() async {
    _guard(epoch, owner);
    final snapshots = _decode(await session.vault.read(key), owner);
    snapshots[name] = {
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
      'data': data,
    };
    await session.writeForAccount(epoch, owner, key, _encode(snapshots, owner));
  });

  String _encode(Map<String, dynamic> snapshots, String owner) => jsonEncode({
    'version': version,
    'account': owner,
    'snapshots': snapshots,
  });

  Future<void> _enqueue(Future<void> Function() action) {
    final previous = _write;
    final task = () async {
      try {
        await previous;
      } catch (_) {}
      await action();
    }();
    _write = task;
    return task;
  }

  /// Waits for a write in flight; for callers that must not race it.
  Future<void> settle() async {
    try {
      await _write;
    } catch (_) {}
  }

  void _guard(int epoch, String owner) {
    session.coordinator.requireCurrent(epoch);
    if (!session.hasLocalAccount || session.account != owner) {
      throw SessionChanged();
    }
  }
}
