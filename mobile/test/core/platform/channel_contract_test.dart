import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:niu_mobile/core/platform/app_version.dart';
import 'package:niu_mobile/core/platform/downloaded_files.dart';
import 'package:niu_mobile/core/platform/schedule_gateway.dart';
import 'package:niu_mobile/features/registration/certificate_service.dart';
import 'package:niu_mobile/features/schedule/schedule_wallpaper.dart';

/// The Dart and Kotlin sides of each platform channel are written by hand;
/// these checks read the Kotlin sources so the two cannot drift apart.
void main() {
  const kotlin = 'android/app/src/main/kotlin/me/windless/niulife';
  String source(String name) => File('$kotlin/$name').readAsStringSync();

  test('every Dart channel is registered by Android', () {
    final activity = [
      for (final f in Directory(kotlin).listSync())
        if (f is File && f.path.endsWith('.kt')) f.readAsStringSync(),
    ].join('\n');
    for (final name in [
      ScheduleGateway.channel.name,
      AppVersion.channel.name,
      DownloadedFiles.channel.name,
      CertificateService.channel.name,
      WallpaperGateway.channel.name,
    ]) {
      expect(activity, contains('"$name"'), reason: name);
    }
  });

  test('notification kinds and links match CampusNotifications.kt', () {
    final kt = source('CampusNotifications.kt');
    final kinds = RegExp(
      r'"(\w+)" to \("\w+_v1"',
    ).allMatches(kt).map((m) => m[1]).toSet();
    expect(kinds, ScheduleGateway.noticeKinds);
    final links = RegExp(
      r'private val links = setOf\(([^)]*)\)',
    ).firstMatch(kt)!;
    expect(
      RegExp(r'"([^"]+)"').allMatches(links[1]!).map((m) => m[1]).toSet(),
      ScheduleGateway.noticeLinks,
    );
    expect(kt, contains('list.size <= ${ScheduleGateway.maxNotices}'));
  });
}
