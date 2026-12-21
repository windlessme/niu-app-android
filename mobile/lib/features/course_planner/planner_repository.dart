import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'planner_data.dart';

/// Reads the newest published term, keeping the last copy for offline use.
class PlannerRepository {
  PlannerRepository({Dio? http, Future<Directory> Function()? cache})
    : http =
          http ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              responseType: ResponseType.plain,
            ),
          ),
      _cache = cache ?? getApplicationSupportDirectory;
  final Dio http;
  final Future<Directory> Function() _cache;

  Future<File> _file() async =>
      File('${(await _cache()).path}/course_planner/latest.json');

  /// The newest term; the cached copy when offline. [fresh] says which.
  Future<({CourseCatalog catalog, bool fresh})> load() async {
    try {
      final index =
          jsonDecode(
                (await http.get<String>('${plannerDataRoot}index.json')).data!,
              )
              as Map<String, dynamic>;
      final terms = [
        for (final t in index['terms'] as List? ?? const [])
          if (t is Map && t['path'] is String) t,
      ]..sort((a, b) => '${b['term']}'.compareTo('${a['term']}'));
      if (terms.isEmpty) throw const FormatException('No terms');
      final path = '${terms.first['path']}';
      if (path.contains('..') || path.startsWith('/')) {
        throw const FormatException('Bad path');
      }
      final raw = (await http.get<String>('$plannerDataRoot$path')).data!;
      final catalog = CourseCatalog.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
      try {
        final file = await _file();
        await file.parent.create(recursive: true);
        await file.writeAsString(raw);
      } catch (_) {
        // Only the offline copy is lost.
      }
      return (catalog: catalog, fresh: true);
    } catch (error) {
      try {
        final raw = await (await _file()).readAsString();
        return (
          catalog: CourseCatalog.fromJson(
            jsonDecode(raw) as Map<String, dynamic>,
          ),
          fresh: false,
        );
      } catch (_) {
        throw error;
      }
    }
  }
}

/// The courses picked per term, on this device only.
class PlannerStore {
  const PlannerStore();
  static String _key(String term) => 'coursePlanner.$term';

  Future<List<String>> read(String term) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key(term)) ?? const [];
  }

  Future<void> write(String term, List<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key(term), ids);
  }
}
