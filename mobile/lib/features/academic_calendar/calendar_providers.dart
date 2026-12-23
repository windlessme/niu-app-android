import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

import '../../core/time/campus_date.dart';
import 'calendar_repository.dart';

class AppCalendarRepository implements CalendarRepository {
  /// One per app, so screens outside the calendar share its cache.
  static final shared = AppCalendarRepository();
  Future<CalendarRepository>? _repository;
  Future<CalendarRepository> _get() => _repository ??= () async {
    try {
      final support = await getApplicationSupportDirectory();
      return CachedCalendarRepository(
        bundle: rootBundle,
        cacheDirectory: Directory('${support.path}/public_calendar'),
      );
    } catch (_) {
      return BundledCalendarRepository(rootBundle);
    }
  }();
  @override
  Future<List<int>> years() async => (await _get()).years();
  @override
  Future<CalendarSnapshot> load(int year) async => (await _get()).load(year);
}

final calendarRepositoryProvider = Provider<CalendarRepository>(
  (ref) => AppCalendarRepository(),
);
final calendarYearsProvider = FutureProvider<List<int>>(
  (ref) => ref.watch(calendarRepositoryProvider).years(),
);
final calendarProvider = FutureProvider.family<CalendarSnapshot, int>(
  (ref, year) => ref.watch(calendarRepositoryProvider).load(year),
);

/// The school week [day] falls in (第幾週), from that academic year's
/// calendar; null when the calendar cannot be read or has no such week.
Future<CalendarWeek?> academicWeek(
  CampusDate day, {
  CalendarRepository? repository,
}) async {
  try {
    final calendar = await (repository ?? AppCalendarRepository.shared).load(
      day.academicYear,
    );
    return calendar.weekOn(day);
  } catch (_) {
    return null;
  }
}
