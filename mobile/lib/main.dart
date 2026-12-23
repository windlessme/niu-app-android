import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/service_sign_ins.dart';
import 'core/analytics/app_analytics.dart';
import 'core/demo/demo_account.dart';
import 'core/network/device_user_agent.dart';
import 'core/network/school_trust.dart';
import 'features/grades/grade_warnings.dart';
import 'features/home/name_mask.dart';
import 'features/whats_new/whats_new.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Before any request: the school's certificates need a newer root.
  SchoolTrust.install();
  DeviceUserAgent.load();
  registerServiceSignIns();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'NIU-Life',
    ], await rootBundle.loadString('assets/LICENSE'));
  });
  // Store screenshots show only the app: no clock, signal or navigation bar.
  if (storeScreenshots) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  // First to read preferences, before launch work writes to them.
  WhatsNew.load();
  // Read before the home screen needs it; the name stays hidden until then.
  NameMask.load();
  GradeWarningMemory.load();
  // Analytics starts alongside the app; nothing waits on it.
  AppAnalytics.instance.start();
  runApp(const ProviderScope(child: NiuApp()));
}
