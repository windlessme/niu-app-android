import 'package:flutter/services.dart';

/// A weekly, already-grouped course block. ISO weekday: Monday=1, Sunday=7.
class ScheduleBlock {
  const ScheduleBlock({
    required this.id,
    required this.title,
    required this.weekday,
    required this.startMinute,
    required this.endMinute,
    this.room = '',
    this.teacher = '',
    this.lastDay = '',
    this.color = '',
    this.colorDark = '',
  });
  final String id, title, room, teacher;

  /// A custom course's chosen colour as `#RRGGBB` for light and dark
  /// widgets; empty colours the block by its title.
  final String color, colorDark;
  final int weekday, startMinute, endMinute;

  /// The course's last day (`2026-12-31`), after which the device stops
  /// showing it without the app being opened; empty when it runs to the end
  /// of the semester.
  final String lastDay;
  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'weekday': weekday,
    'startMinute': startMinute,
    'endMinute': endMinute,
    'room': room,
    'teacher': teacher,
    if (lastDay.isNotEmpty) 'lastDay': lastDay,
    if (color.isNotEmpty) 'color': color,
    if (colorDark.isNotEmpty) 'colorDark': colorDark,
  };
}

class ScheduleSnapshot {
  const ScheduleSnapshot({
    required this.semesterStart,
    required this.semesterEnd,
    required this.blocks,
  });

  /// Inclusive ISO civil dates, e.g. 2026-09-14. Never inferred from today's date.
  final String semesterStart, semesterEnd;
  final List<ScheduleBlock> blocks;
  Map<String, Object> toJson() => {
    'version': 1,
    'timeZone': 'Asia/Taipei',
    'semesterStart': semesterStart,
    'semesterEnd': semesterEnd,
    'blocks': blocks.map((b) => b.toJson()).toList(),
  };
}

class ScheduleGateway {
  const ScheduleGateway();
  static const channel = MethodChannel('niulife/schedule');
  Future<void> saveSnapshot(ScheduleSnapshot snapshot) =>
      channel.invokeMethod<void>('saveSnapshot', snapshot.toJson());

  /// The academic calendar for the 行事曆 widget: `{title, start, end}`
  /// with ISO dates. It is public school data and survives sign-out.
  Future<void> saveCalendar(List<Map<String, String>> events) =>
      channel.invokeMethod<void>('saveCalendar', {'events': events});

  /// Call on logout/account switch, including failed or expired sessions.
  Future<void> clear() => channel.invokeMethod<void>('clear');
  Future<bool> requestNotificationPermission() async =>
      await channel.invokeMethod<bool>('requestNotificationPermission') ??
      false;
  Future<bool> setReminders({
    required bool enabled,
    int minutesBefore = 10,
  }) async =>
      await channel.invokeMethod<bool>('setReminders', {
        'enabled': enabled,
        'minutesBefore': minutesBefore,
      }) ??
      false;

  /// The ongoing notification while a class is under way.
  Future<bool> setClassNow({required bool enabled}) async =>
      await channel.invokeMethod<bool>('setClassNow', {'enabled': enabled}) ??
      false;

  /// Class reminder switch and the semester dates saved on this device.
  Future<ReminderStatus> reminderStatus() async {
    final data =
        await channel.invokeMapMethod<String, Object?>('reminderStatus') ??
        const {};
    return ReminderStatus(
      enabled: data['enabled'] == true,
      classNow: data['classNow'] == true,
      permitted: data['permitted'] == true,
      semesterStart: data['semesterStart'] as String?,
      semesterEnd: data['semesterEnd'] as String?,
    );
  }

  /// What Android accepts (CampusNotifications.kt; a test keeps the two in
  /// step). Android rejects a whole kind for one bad item, so items are
  /// checked here first.
  static const noticeKinds = {'assignments', 'calendar', 'events'};
  static const noticeLinks = {
    'niulife://moodle',
    'niulife://calendar',
    'niulife://schedule',
    'niulife://events',
  };
  static const maxNotices = 50;

  /// Replaces every pending notification of [kind] (one of [noticeKinds])
  /// with the earliest [maxNotices] valid [items].
  Future<void> setNotifications(String kind, List<CampusNotice> items) {
    if (!noticeKinds.contains(kind)) {
      throw ArgumentError.value(kind, 'kind', 'Android has no such channel');
    }
    final valid =
        items
            .where(
              (n) =>
                  n.id.trim().isNotEmpty &&
                  n.title.trim().isNotEmpty &&
                  n.at.millisecondsSinceEpoch > 0 &&
                  noticeLinks.contains(n.link),
            )
            .toList()
          ..sort((a, b) => a.at.compareTo(b.at));
    return channel.invokeMethod<void>('setNotifications', {
      'kind': kind,
      'items': valid.take(maxNotices).map((item) => item.toJson()).toList(),
    });
  }

  /// The kinds of home screen widget placed, e.g. `['schedule', 'week']`.
  Future<List<String>> widgetsInUse() async =>
      (await channel.invokeListMethod<String>('widgetsInUse')) ?? const [];
  Future<void> shareCalendar(String ics) =>
      channel.invokeMethod<void>('shareCalendar', {'ics': ics});
}

class ReminderStatus {
  const ReminderStatus({
    required this.enabled,
    required this.permitted,
    this.classNow = false,
    this.semesterStart,
    this.semesterEnd,
  });
  final bool enabled, permitted, classNow;
  final String? semesterStart, semesterEnd;
}

/// A one-shot local notification. [link] is a niulife:// app destination.
class CampusNotice {
  const CampusNotice({
    required this.id,
    required this.title,
    required this.body,
    required this.at,
    required this.link,
  });
  final String id, title, body, link;
  final DateTime at;
  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'at': at.millisecondsSinceEpoch,
    'link': link,
  };
}
