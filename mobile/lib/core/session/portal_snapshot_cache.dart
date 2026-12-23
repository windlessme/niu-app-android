import 'account_snapshot_store.dart';
import 'campus_session.dart';

/// A school page as last read, shown while a fresh copy loads.
class CachedSnapshot {
  const CachedSnapshot(this.updatedAt, this.data);
  final DateTime updatedAt;
  final Map<String, dynamic> data;
}

/// Last-read school pages (grades, registration), scoped to the account in
/// the vault and removed with it at logout. Keys name the page, e.g.
/// `grades.history`.
class PortalSnapshotCache {
  PortalSnapshotCache._(CampusSession session)
    : _store = AccountSnapshotStore(session, 'portalCache');

  static final _instances = Expando<PortalSnapshotCache>();

  /// One cache per session, so writes from different pages queue up.
  static PortalSnapshotCache of(CampusSession session) =>
      _instances[session] ??= PortalSnapshotCache._(session);

  final AccountSnapshotStore _store;

  Future<CachedSnapshot?> read(String key) async {
    try {
      final entry = (await _store.readAll())[key];
      if (entry is! Map) return null;
      final updatedAt = DateTime.tryParse('${entry['updatedAt']}');
      final data = entry['data'];
      if (updatedAt == null || data is! Map<String, dynamic>) return null;
      return CachedSnapshot(updatedAt, data);
    } catch (_) {
      return null;
    }
  }

  /// Saves [data] for [owner] unless the session moved on since [epoch].
  Future<void> write(
    String key,
    Map<String, dynamic> data, {
    required int epoch,
    required String owner,
    DateTime? now,
  }) => _store.put(key, data, epoch: epoch, owner: owner, now: now);
}
