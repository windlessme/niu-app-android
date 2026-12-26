import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/features/tools/campus_map_store.dart';

/// Serves the published maps, starting as the bundled ones.
class _Server {
  final files = {
    for (final f in Directory('assets/campus_map').listSync().cast<File>())
      f.uri.pathSegments.last.replaceAll('.json', ''): f.readAsStringSync(),
  };
  final asked = <String>[];
  final wrongHash = <String>{};
  bool offline = false;

  void rename(String id, String name) => files[id] = jsonEncode(
    (jsonDecode(files[id]!) as Map<String, dynamic>)..['name'] = name,
  );

  Future<List<int>> fetch(Uri url) async {
    if (offline) throw const SocketException('offline');
    expect('$url', startsWith('https://api.niu-life.app/v1/campus-map/'));
    final id = url.pathSegments.last.replaceAll('.json', '');
    asked.add(id);
    if (id != 'index') return utf8.encode(files[id]!);
    return utf8.encode(
      jsonEncode({
        'schemaVersion': 1,
        'buildings': [
          for (final MapEntry(:key, :value) in files.entries)
            {
              'id': key,
              'path': '$key.json',
              'sha256': wrongHash.contains(key)
                  ? '0' * 64
                  : '${sha256.convert(utf8.encode(value))}',
            },
        ],
      }),
    );
  }
}

/// Another app version: 教穡大樓's bundled plans differ.
class _NextVersion extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final data = await rootBundle.load(key);
    if (!key.endsWith('jiaose.json')) return data;
    final json = jsonDecode(utf8.decode(Uint8List.sublistView(data)));
    json['name'] = '新版內建';
    return ByteData.sublistView(utf8.encode(jsonEncode(json)));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late _Server server;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('campus_map');
    server = _Server();
  });
  tearDown(() => directory.deleteSync(recursive: true));

  CampusMapStore store([AssetBundle? bundle]) => CampusMapStore(
    bundle: bundle,
    directory: () async => directory,
    fetch: server.fetch,
  );
  Future<String?> name(CampusMapStore s, String id) async =>
      (await s.load()).rooms.building(id)?.name;

  test('every bundled map file is listed', () {
    expect(server.files.keys.toSet(), {
      'campus',
      ...CampusMapStore.buildingIds,
    });
  });

  test('downloads nothing but the index when the maps are current', () async {
    final s = store();
    expect(await s.refresh(), isFalse);
    expect(await s.refresh(), isFalse);
    expect(server.asked, ['index']);
    expect(directory.listSync(), isEmpty);
  });

  test('fetches only the changed file and keeps it for offline', () async {
    final s = store();
    final before = await s.load();
    server.rename('jiaose', '教穡新名');
    expect(await s.refresh(), isTrue);
    expect(server.asked, ['index', 'jiaose']);
    expect(await name(s, 'jiaose'), '教穡新名');
    // A screen that is already open keeps its own set.
    expect(before.rooms.building('jiaose')!.name, '教穡大樓');
    server.offline = true;
    final restarted = store();
    expect(await restarted.refresh(), isFalse);
    expect(await name(restarted, 'jiaose'), '教穡新名');
    expect((await restarted.load()).rooms.buildings.first.id, 'jiaose');
  });

  test('a new building needs no app update', () async {
    final plan = jsonDecode(server.files['yuyan']!) as Map<String, dynamic>;
    server.files['newhall'] = jsonEncode(
      plan
        ..['id'] = 'newhall'
        ..['name'] = '新大樓',
    );
    final s = store();
    expect(await s.refresh(), isTrue);
    expect((await s.load()).rooms.buildings.last.name, '新大樓');
  });

  test('a wrong hash, unreadable or missing plan changes nothing', () async {
    for (final spoil in <void Function(_Server)>[
      (s) => s.wrongHash.add('jiaose'),
      (s) => s.files['jiaose'] = '{"id":"jiaose","name":"x","floors":[]}',
      (s) => s.files['jiaose'] = '<html>',
      (s) => s.files.remove('jiaose'),
      (s) => s.offline = true,
    ]) {
      server = _Server()..rename('gongxue', '工學新名');
      spoil(server);
      final s = store();
      expect(await s.refresh(), isFalse);
      expect(await name(s, 'gongxue'), '工學院大樓');
      expect(await name(s, 'jiaose'), '教穡大樓');
      expect(directory.listSync(), isEmpty);
    }
  });

  test('a damaged download falls back to the bundled maps', () async {
    File('${directory.path}/maps.json').writeAsStringSync('{"bundled":');
    expect(await name(store(), 'jiaose'), '教穡大樓');
  });

  test('an app update with other maps drops the old download', () async {
    server.rename('jiaose', '舊下載');
    expect(await store().refresh(), isTrue);
    expect(await name(store(), 'jiaose'), '舊下載');
    expect(await name(store(_NextVersion()), 'jiaose'), '新版內建');
  });
}
