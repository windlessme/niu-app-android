import 'package:flutter/material.dart';
import '../../shared/shared.dart';
import 'moodle_attachment_screen.dart';
import 'moodle_links.dart';
import 'moodle_repository.dart';
import '../../core/time/taipei.dart';

/// One file a teacher put up, whether as its own material or inside a
/// folder. Most folders hold a single deck of slides, so students look for
/// the file, not the folder.
class CourseFile {
  const CourseFile({
    required this.name,
    required this.url,
    required this.material,
    required this.size,
    required this.modified,
    required this.mimetype,
  });
  final String name, url, material, mimetype;
  final int size;
  final DateTime? modified;

  /// Put up in the last week.
  bool isNew(DateTime now) =>
      modified != null && now.difference(modified!).inDays < 7;

  /// Every file in the course's materials and folders, newest first.
  static List<CourseFile> from(List<Json> sections) {
    final files = <CourseFile>[];
    for (final section in sections) {
      for (final module in objects(section['modules'] ?? [])) {
        if (!const {'resource', 'folder'}.contains('${module['modname']}')) {
          continue;
        }
        for (final content in objects(module['contents'] ?? [])) {
          final url = content['fileurl'];
          // Real Moodle marks files with type file; links in folders are not.
          if ((content['type'] ?? 'file') != 'file' || url is! String) continue;
          final seconds = int.tryParse(
            '${content['timemodified'] ?? content['timecreated']}',
          );
          files.add(
            CourseFile(
              name: plain(content['filename']),
              url: url,
              material: plain(module['name']),
              size: int.tryParse('${content['filesize']}') ?? 0,
              modified: seconds == null || seconds <= 0
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
              mimetype: '${content['mimetype'] ?? ''}',
            ),
          );
        }
      }
    }
    files.sort((a, b) {
      final x = a.modified, y = b.modified;
      if (x == null || y == null) return x == null ? (y == null ? 0 : 1) : -1;
      return y.compareTo(x);
    });
    return files;
  }

  static String sizeLabel(int bytes) => bytes >= 1048576
      ? '${(bytes / 1048576).toStringAsFixed(1)} MB'
      : '${(bytes / 1024).ceil()} KB';

  /// 今天, 昨天, or the date, in Taipei.
  static String dayLabel(DateTime when, DateTime now) {
    DateTime day(DateTime t) {
      final local = taipeiWallClock(t);
      return DateTime.utc(local.year, local.month, local.day);
    }

    final days = day(now).difference(day(when)).inDays;
    final local = day(when);
    return switch (days) {
      0 => '今天',
      1 => '昨天',
      _ when local.year != day(now).year =>
        '${local.year}/${local.month}/${local.day}',
      _ => '${local.month}/${local.day}',
    };
  }
}

class CourseFileRow extends StatelessWidget {
  const CourseFileRow({
    super.key,
    required this.file,
    required this.repository,
    required this.now,
  });
  final CourseFile file;
  final MoodleRepository repository;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final pdf =
        file.mimetype == 'application/pdf' ||
        file.name.toLowerCase().endsWith('.pdf');
    return NiuRow(
      icon: pdf ? Icons.picture_as_pdf_outlined : NiuIcons.file,
      hue: pdf ? NiuHue.red : NiuHue.blue,
      title: file.name,
      subtitle: [
        if (file.material.isNotEmpty && file.material != file.name)
          file.material,
        if (file.modified != null) CourseFile.dayLabel(file.modified!, now),
        if (file.size > 0) CourseFile.sizeLabel(file.size),
      ].join(' · '),
      trailing: file.isNew(now)
          ? const NiuBadge(label: 'NEW', tone: NiuTone.accent)
          : null,
      chevron: true,
      onTap: () => pushMoodle(
        context,
        MoodleAttachmentScreen(
          repository: repository,
          url: file.url,
          name: file.name,
        ),
      ),
    );
  }
}

/// Every file of one course, newest first.
class CourseFilesScreen extends StatefulWidget {
  const CourseFilesScreen({
    super.key,
    required this.repository,
    required this.files,
  });
  final MoodleRepository repository;
  final List<CourseFile> files;
  @override
  State<CourseFilesScreen> createState() => _CourseFilesScreenState();
}

class _CourseFilesScreenState extends State<CourseFilesScreen> {
  final query = TextEditingController();
  final now = DateTime.now();

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = query.text.trim().toLowerCase();
    final shown = [
      for (final f in widget.files)
        if (text.isEmpty ||
            f.name.toLowerCase().contains(text) ||
            f.material.toLowerCase().contains(text))
          f,
    ];
    return NiuScrollPage(
      title: '教材',
      children: [
        NiuSearchField(
          controller: query,
          hint: '搜尋檔名或教材名稱',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: NiuSpacing.md),
        if (shown.isEmpty)
          const NiuEmpty(
            icon: NiuIcons.file,
            title: '找不到檔案',
            message: '換個關鍵字試試。',
          )
        else
          NiuGroup(
            children: [
              for (final f in shown)
                CourseFileRow(file: f, repository: widget.repository, now: now),
            ],
          ),
      ],
    );
  }
}
