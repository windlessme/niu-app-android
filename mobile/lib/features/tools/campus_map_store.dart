import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/network/public_content.dart';
import 'campus_map_data.dart';
import 'campus_overview_data.dart';

/// The overview and every building's floor plans, from one set of files.
typedef CampusMaps = ({CampusOverview overview, CampusMap rooms});

/// The campus maps: bundled with the app, replaced by a downloaded set once
/// NIU-Life/data publishes a newer one. A set changes as a whole and only
/// after every file matched its SHA-256 and parsed, so a bad or half-finished
/// download never shows.
class CampusMapStore {
  CampusMapStore({
    AssetBundle? bundle,
    Future<Directory?> Function()? directory,
    PublicContentFetch? fetch,
  }) : _bundle = bundle ?? rootBundle,
       _findDirectory = directory ?? _support,
       _fetch = fetch ?? fetchPublicContent;

  static final instance = CampusMapStore();

  /// Buildings in the order search and timetable lookups go through them;
  /// ones added since this version follow.
  static const buildingIds = [
    'jiaose',
    'gongxue',
    'shixi',
    'dianzi',
    'shihua',
    'gezhi',
    'zonghe',
    'tuzi',
    'dongwu',
    'shengzi',
    'tiyu',
    'xingzheng',
    'jingde',
    'tongshi',
    'yuyan',
    'huodong',
    'shipin',
    'renguan',
  ];
  static const _overviewId = 'campus';
  static const _recheck = Duration(hours: 1);

  final AssetBundle _bundle;
  final Future<Directory?> Function() _findDirectory;
  final PublicContentFetch _fetch;

  late final Future<Map<String, Uint8List>> _bundled = _readBundled();
  late final Future<Directory?> _directory = _findDirectory();
  Future<Map<String, Uint8List>>? _files;
  Future<CampusMaps>? _maps;
  Future<bool>? _refreshing;
  DateTime? _checkedAt;

  static Future<Directory?> _support() async {
    try {
      final support = await getApplicationSupportDirectory();
      return Directory('${support.path}/campus_map');
    } catch (_) {
      return null;
    }
  }

  /// The maps on the phone, without waiting for the network. Parsed once per
  /// set; screens keep the set they opened with.
  Future<CampusMaps> load() => _maps ??= _load();

  Future<CampusMaps> _load() async {
    final files = await (_files ??= _readLocal());
    try {
      return _parse(files);
    } catch (_) {
      // Stored by another app version that read the format differently.
      final bundled = await _bundled;
      _files = Future.value(bundled);
      return _parse(bundled);
    }
  }

  /// Downloads what changed; true when there is a newer set. Failures leave
  /// the current maps, and calls within the hour of a check do nothing.
  Future<bool> refresh() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<bool> _refresh() async {
    final checked = _checkedAt;
    if (checked != null && DateTime.now().difference(checked) < _recheck) {
      return false;
    }
    try {
      final directory = await _directory;
      if (directory == null) return false;
      final current = await (_files ??= _readLocal());
      final root = PublicData.campusMap;
      final index = _decodeIndex(await _fetch(root.resolve('index.json')));
      final next = <String, Uint8List>{};
      await Future.wait([
        for (final MapEntry(key: id, value: hash) in index.entries)
          () async {
            var bytes = current[id];
            if (bytes == null || _hash(bytes) != hash) {
              bytes = Uint8List.fromList(
                await _fetch(root.resolve('$id.json')),
              );
              if (_hash(bytes) != hash) {
                throw FormatException('Map hash: $id');
              }
              next[id] = bytes;
            }
          }(),
      ]);
      _checkedAt = DateTime.now();
      if (next.isEmpty && index.length == current.length) return false;
      final files = {for (final id in index.keys) id: next[id] ?? current[id]!};
      final maps = _parse(files);
      _files = Future.value(files);
      _maps = Future.value(maps);
      await _save(directory, files);
      return true;
    } catch (_) {
      return false;
    }
  }

  static Map<String, String> _decodeIndex(List<int> bytes) {
    final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    if (json['schemaVersion'] != 1) throw const FormatException('Map index');
    final index = <String, String>{};
    for (final entry in json['buildings'] as List) {
      final id = entry['id'] as String, hash = entry['sha256'] as String;
      if (!RegExp(r'^[a-z0-9_-]+$').hasMatch(id) ||
          entry['path'] != '$id.json' ||
          index.containsKey(id)) {
        throw const FormatException('Map index entry');
      }
      index[id] = hash;
    }
    return index;
  }

  /// Throws unless the whole set can be drawn.
  static CampusMaps _parse(Map<String, Uint8List> files) {
    Map<String, dynamic> read(String id) =>
        jsonDecode(utf8.decode(files[id]!)) as Map<String, dynamic>;
    final overview = CampusOverview.fromJson(read(_overviewId));
    final rooms = CampusMap([
      for (final id in [
        ...buildingIds.where(files.containsKey),
        ...files.keys.where(
          (id) => id != _overviewId && !buildingIds.contains(id),
        ),
      ])
        MapBuilding.fromJson(read(id)),
    ]);
    for (final building in rooms.buildings) {
      if (building.bounds.isEmpty) throw FormatException(building.id);
    }
    for (final building in overview.buildings) {
      final plan = building.plan;
      if (plan != null && rooms.building(plan) == null) {
        throw FormatException('No plans: $plan');
      }
    }
    return (overview: overview, rooms: rooms);
  }

  Future<Map<String, Uint8List>> _readBundled() async => {
    for (final id in [_overviewId, ...buildingIds])
      id: Uint8List.sublistView(
        await _bundle.load('assets/campus_map/$id.json'),
      ),
  };

  /// The downloaded set, unless this app version came with other maps than
  /// the one that stored it: those are newer than an old download.
  Future<Map<String, Uint8List>> _readLocal() async {
    final bundled = await _bundled;
    try {
      final directory = await _directory;
      if (directory == null) return bundled;
      final file = File('${directory.path}/maps.json');
      if (!await file.exists()) return bundled;
      final json = jsonDecode(await file.readAsString());
      if (json['bundled'] != _fingerprint(bundled)) return bundled;
      return {
        for (final MapEntry(:key, :value)
            in (json['maps'] as Map<String, dynamic>).entries)
          key: utf8.encode(value as String),
      };
    } catch (_) {
      return bundled;
    }
  }

  Future<void> _save(Directory directory, Map<String, Uint8List> files) async {
    try {
      await directory.create(recursive: true);
      final file = File('${directory.path}/maps.json.tmp');
      await file.writeAsString(
        jsonEncode({
          'bundled': _fingerprint(await _bundled),
          'maps': {
            for (final MapEntry(:key, :value) in files.entries)
              key: utf8.decode(value),
          },
        }),
        flush: true,
      );
      await file.rename('${directory.path}/maps.json');
    } catch (_) {
      /* Shown for this run; downloaded again next time. */
    }
  }

  static String _hash(List<int> bytes) => sha256.convert(bytes).toString();

  static String _fingerprint(Map<String, Uint8List> files) =>
      _hash(utf8.encode([for (final f in files.values) _hash(f)].join()));
}
