import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../shared/shared.dart';

/// Home's service catalogue; one place for names, icons and colours.
class CampusService {
  const CampusService(
    this.title,
    this.subtitle,
    this.icon,
    this.hue,
    this.route,
  );
  final String title, subtitle;
  final IconData icon;
  final NiuHue hue;
  final String route;
}

abstract final class CampusServices {
  static const moodle = CampusService(
    'M 園區',
    '課程、公告與作業',
    NiuIcons.moodle,
    NiuHue.blue,
    '/moodle',
  );
  static const grades = CampusService(
    '成績',
    '歷年成績與 GPA',
    NiuIcons.grades,
    NiuHue.orange,
    '/grades',
  );
  static const graduation = CampusService(
    '畢業門檻',
    '英文、體適能與多元學習',
    NiuIcons.graduation,
    NiuHue.teal,
    '/graduation',
  );
  static const calendar = CampusService(
    '行事曆',
    '學期重要日程',
    NiuIcons.calendar,
    NiuHue.red,
    '/calendar',
  );
  static const mail = CampusService(
    '校園信箱',
    '收信、寫信與附件',
    Icons.mail_rounded,
    NiuHue.blue,
    '/mail',
  );
  static const library = CampusService(
    '圖書館',
    '入館碼與借書證',
    NiuIcons.library,
    NiuHue.indigo,
    '/library',
  );
  static const events = CampusService(
    '活動報名',
    '校園活動與我的報名',
    NiuIcons.events,
    NiuHue.green,
    '/events',
  );
  static const leave = CampusService(
    '請假',
    '請假紀錄與審核進度',
    NiuIcons.leave,
    NiuHue.pink,
    '/leave',
  );
  static const registration = CampusService(
    '在學證明',
    '註冊狀態與證明文件',
    NiuIcons.registration,
    NiuHue.cyan,
    '/registration',
  );

  static const scholarships = CampusService(
    '獎助學金',
    '可申請的獎助學金與我的紀錄',
    Icons.workspace_premium_rounded,
    NiuHue.amber,
    '/scholarships',
  );

  static const parking = CampusService(
    '停車位申請',
    '機車與汽車車位、申請與續約',
    Icons.local_parking_rounded,
    NiuHue.blue,
    '/parking',
  );

  static const coursePlanner = CampusService(
    '選課試排',
    '查下學期的課、排出不衝堂的課表',
    Icons.edit_calendar_rounded,
    NiuHue.indigo,
    '/course-planner',
  );

  static const questionnaires = CampusService(
    '教學評量',
    '期末教學評量與教學助理問卷',
    Icons.rate_review_rounded,
    NiuHue.green,
    '/questionnaires',
  );

  static const postal = CampusService(
    '郵件包裹',
    '收件與領取狀態',
    Icons.inventory_2_rounded,
    NiuHue.amber,
    '/postal',
  );

  static const scheduleExchange = CampusService(
    '課表交換',
    '看同學課表、找共同空堂',
    Icons.people_alt_rounded,
    NiuHue.pink,
    '/schedule-exchange',
  );

  static const campusMap = CampusService(
    '校園地圖',
    '大樓樓層與教室位置',
    Icons.map_rounded,
    NiuHue.indigo,
    '/tools/campus-map',
  );

  static const catalog = CampusService(
    '館藏查詢',
    '找書與架上位置',
    Icons.menu_book_rounded,
    NiuHue.purple,
    '/library/catalog',
  );

  static const lunch = CampusService(
    '午餐吃什麼',
    '隨機抽麵、飯或其他',
    Icons.restaurant_rounded,
    NiuHue.orange,
    '/tools/lunch',
  );

  static const tools = CampusService(
    '小工具',
    '包裹、停車位、館藏、地圖、午餐',
    Icons.widgets_rounded,
    NiuHue.purple,
    '/tools',
  );

  static const toolbox = [postal, parking, catalog, campusMap, lunch];

  /// Mail and the library's gate code sit above these on home.
  static const home = [
    coursePlanner,
    scheduleExchange,
    grades,
    library,
    calendar,
    graduation,
    leave,
    events,
    registration,
    scholarships,
    questionnaires,
    tools,
  ];
}

const _tabRoutes = {'/', '/schedule', '/moodle'};

/// Tabs switch in place; every other service is pushed above the shell.
void openCampusService(BuildContext context, CampusService service) =>
    _tabRoutes.contains(service.route)
    ? GoRouter.of(context).go(service.route)
    : GoRouter.of(context).push(service.route);

/// Service tiles, two per row on phones; used by home and 小工具.
class CampusServiceGrid extends StatelessWidget {
  const CampusServiceGrid({
    super.key,
    required this.services,
    this.compact = false,
  });
  final List<CampusService> services;

  /// One line a service, so home shows more of them at once.
  final bool compact;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final single =
          MediaQuery.textScalerOf(context).scale(16) > 26 ||
          constraints.maxWidth < 300;
      final gap = compact ? NiuSpacing.sm : NiuSpacing.md;
      // Two per row on phones; more where tiles stay at least 200 wide.
      final columns = single
          ? 1
          : ((constraints.maxWidth + gap) / (200 + gap)).floor().clamp(2, 4);
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final service in services)
            SizedBox(
              width: width,
              child: _ServiceTile(service: service, compact: compact),
            ),
        ],
      );
    },
  );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.service, required this.compact});
  final CampusService service;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NiuCard(
      semanticLabel: '${service.title}，${service.subtitle}',
      onTap: () => openCampusService(context, service),
      padding: compact
          ? const EdgeInsets.all(NiuSpacing.md)
          : const EdgeInsets.all(14),
      child: compact
          ? Row(
              children: [
                NiuIconTile(icon: service.icon, hue: service.hue, size: 36),
                const SizedBox(width: NiuSpacing.md),
                Expanded(
                  child: Text(service.title, style: theme.textTheme.titleSmall),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NiuIconTile(icon: service.icon, hue: service.hue),
                const SizedBox(height: NiuSpacing.md),
                Text(service.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  service.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
    );
  }
}
