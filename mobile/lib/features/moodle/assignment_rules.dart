import 'moodle_repository.dart';
import 'moodle_upcoming.dart';

/// What an assignment accepts, from the `configs` of
/// `mod_assign_get_assignments`, so a wrong file is caught before it is
/// uploaded rather than by Moodle afterwards.
class AssignmentRules {
  AssignmentRules(Json assignment)
    : _configs = {
        for (final c in objects(assignment['configs'] ?? []))
          if (c['plugin'] == 'file' && c['subtype'] == 'assignsubmission')
            '${c['name']}': '${c['value'] ?? ''}',
      },
      due = _time(assignment['duedate']),
      cutoff = _time(assignment['cutoffdate']);

  final Map<String, String> _configs;
  final DateTime? due, cutoff;

  static DateTime? _time(Object? value) {
    final seconds = int.tryParse('$value') ?? 0;
    return seconds > 0
        ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000)
        : null;
  }

  /// File extensions such as `.pdf`. Empty when any type is accepted, or
  /// when the teacher chose a group (such as 文件) the app cannot expand.
  List<String> get extensions {
    final list = [
      for (final t in (_configs['filetypeslist'] ?? '').split(
        RegExp(r'[\s,;]+'),
      ))
        if (t.trim().isNotEmpty) t.trim().toLowerCase(),
    ];
    if (list.isEmpty || list.any((t) => !t.startsWith('.'))) return const [];
    return list;
  }

  int? get maxFiles {
    final n = int.tryParse(_configs['maxfilesubmissions'] ?? '');
    return n != null && n > 0 ? n : null;
  }

  int? get maxBytes {
    final n = int.tryParse(_configs['maxsubmissionsizebytes'] ?? '');
    return n != null && n > 0 ? n : null;
  }

  static String size(int bytes) => bytes >= 1048576
      ? '${(bytes / 1048576).toStringAsFixed(bytes % 1048576 == 0 ? 0 : 1)} MB'
      : '${(bytes / 1024).ceil()} KB';

  /// The line under the upload button, or null with no limits.
  String? get summary {
    final parts = [
      if (extensions.isNotEmpty) '可上傳 ${extensions.join('、')}',
      if (maxFiles != null) '最多 $maxFiles 個檔案',
      if (maxBytes != null) '每個檔案 ${size(maxBytes!)} 以內',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// Why these files cannot be uploaded, or null when they can.
  String? reject(List<({String name, int bytes})> files) {
    final wrong = [
      if (extensions.isNotEmpty)
        for (final f in files)
          if (!extensions.any((e) => f.name.toLowerCase().endsWith(e))) f.name,
    ];
    if (wrong.isNotEmpty) {
      return '${wrong.join('、')} 不是這份作業接受的格式（${extensions.join('、')}）。';
    }
    if (maxFiles != null && files.length > maxFiles!) {
      return '這份作業最多 $maxFiles 個檔案，你選了 ${files.length} 個。';
    }
    final large = [
      if (maxBytes != null)
        for (final f in files)
          if (f.bytes > maxBytes!) f.name,
    ];
    if (large.isNotEmpty) {
      return '${large.join('、')} 超過 ${size(maxBytes!)}。';
    }
    return null;
  }

  /// A warning before handing in late, or null when on time.
  String? lateNotice(DateTime now) {
    if (due == null || !now.isAfter(due!)) return null;
    final open = cutoff == null
        ? ''
        : '，${UpcomingRules.when(cutoff!, now)} 之後就不能再交';
    return '已經超過截止時間（${UpcomingRules.when(due!, now)}），'
        '這次會記為遲交$open。';
  }
}
