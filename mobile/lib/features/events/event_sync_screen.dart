import 'package:flutter/material.dart';
import '../academic_portal/academic_portal_screen.dart';
import 'event_portal.dart';
import 'event_login_service.dart';
import 'event_models.dart';
import 'events_demo.dart';

/// The school portal owns authentication and extraction. A successful snapshot
/// returns to the native list; failure/back leaves the previous snapshot intact.
class EventSyncScreen extends StatelessWidget {
  const EventSyncScreen({super.key, required this.applied});
  final bool applied;
  @override
  Widget build(BuildContext context) {
    final target = Uri.parse(
      'https://ccsys.niu.edu.tw/MvcTeam/Act${applied ? '/ApplyMe' : ''}',
    );
    return AcademicPortalScreen(
      title: '活動報名',
      target: target,
      bridge: false,
      signInAgain: EventLoginService.signInAgain,
      entryBuilder: (session) => eventPortalEntry(session, target: target),
      navigationScript: eventNavigationScript(target),
      extractScript: eventsExtractScript,
      demoSnapshot: () => DemoEvents.list(applied: applied),
      onSnapshot: (value, _) async {
        final events = (value as List)
            .map(
              (e) => CampusEvent.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
        if (context.mounted) Navigator.of(context).pop(events);
      },
    );
  }
}
