import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../shared/shared.dart';
import 'name_mask.dart';
import '../tools/campus_services.dart';
import '../../core/demo/demo_account.dart';
import '../../core/time/taipei.dart';

class HomeCourse {
  const HomeCourse({
    required this.name,
    required this.time,
    this.room = '',
    this.current = false,
  });
  final String name;
  final String time;
  final String room;
  final bool current;

  /// Start and end clock values when the school time text contains them.
  (String, String)? get range {
    final times = RegExp(
      r'\d{1,2}:\d{2}',
    ).allMatches(time).map((m) => m.group(0)!).toList();
    return times.length < 2 ? null : (times.first, times.last);
  }
}

/// Home answers "what's next today?" first, then offers one-tap services.
class CampusHomeScreen extends StatelessWidget {
  const CampusHomeScreen({
    super.key,
    this.name,
    this.department,
    this.courses = const [],
    this.onRefresh,
    this.offline = false,
    this.ssoNeedsReauthentication = false,
    this.hasSchedule = false,
    this.onOpenCourse,
    this.demo = false,
    this.announcements,
    this.reminders,
  });

  /// Announcement cards under the greeting (see AnnouncementBoard).
  final Widget? announcements;

  /// The student's own reminders, above the announcements (期中預警).
  final Widget? reminders;

  /// Google Play review demo: everything shown is sample data.
  final bool demo;
  final String? name;
  final String? department;
  final List<HomeCourse> courses;
  final Future<void> Function()? onRefresh;
  final bool offline;
  final bool ssoNeedsReauthentication;
  final bool hasSchedule;

  /// Opens the matching M 園區 course for a timetable entry.
  final void Function(String course)? onOpenCourse;

  static String greeting(DateTime taipei) => switch (taipei.hour) {
    >= 5 && < 11 => '早安',
    >= 11 && < 18 => '午安',
    _ => '晚上好',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = NiuColors.of(context);
    final now = taipeiWallClock(DateTime.now());
    final date = '${now.month} 月 ${now.day} 日 星期${'一二三四五六日'[now.weekday - 1]}';
    // Two columns need more room than one readable column.
    final wide = NiuLayout.isWide(context);
    final gutter = NiuLayout.gutter(
      context,
      maxWidth: wide ? NiuLayout.spacious : NiuLayout.readable,
    );
    final today = <Widget>[
      const SizedBox(height: NiuSpacing.xl),
      Padding(
        padding: const EdgeInsets.only(
          left: NiuSpacing.xs,
          bottom: NiuSpacing.md,
        ),
        child: Semantics(
          header: true,
          child: Text.rich(
            TextSpan(
              text: '今天',
              children: [
                TextSpan(
                  text: '　$date',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.inkSecondary,
                  ),
                ),
              ],
            ),
            style: theme.textTheme.titleLarge,
          ),
        ),
      ),
      _Today(
        signedIn: name != null,
        courses: courses,
        hasSchedule: hasSchedule,
        onOpenCourse: onOpenCourse,
      ),
      const SizedBox(height: NiuSpacing.md),
      const _QuickActions(),
    ];
    final services = NiuSection(
      title: '校園服務',
      child: const CampusServiceGrid(
        services: CampusServices.home,
        compact: true,
      ),
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () async {
            try {
              await onRefresh?.call();
            } catch (_) {
              if (context.mounted) {
                showNiuMessage(context, '更新失敗，先顯示上次的資料');
              }
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, NiuSpacing.huge),
            children: [
              // The same bar as the other tabs: title left, actions right.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: kToolbarHeight),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: name == null
                            ? Text(
                                '歡迎使用 NIU-Life',
                                style: theme.textTheme.headlineSmall,
                              )
                            : MaskedName(
                                name: name!,
                                prefix: '${greeting(now)}，',
                                maxLines: 1,
                                style: theme.textTheme.headlineSmall,
                              ),
                      ),
                    ),
                    if (name != null) const NameMaskButton(),
                    NiuIconButton(
                      icon: NiuIcons.settings,
                      tooltip: '設定',
                      onPressed: () => context.push('/settings'),
                    ),
                  ],
                ),
              ),
              ?reminders,
              ?announcements,
              // Store screenshots show the app as students see it.
              if (demo && !storeScreenshots) ...[
                const SizedBox(height: NiuSpacing.lg),
                const NiuBanner(
                  tone: NiuTone.accent,
                  message: '示範模式：資料皆為示範，送出只會模擬。',
                ),
              ],
              if (ssoNeedsReauthentication) ...[
                const SizedBox(height: NiuSpacing.lg),
                NiuBanner(
                  tone: NiuTone.warning,
                  title: '校務系統需要重新登入',
                  message: '課表與個人資料仍保留在裝置上，M 園區等服務不受影響。',
                  actionLabel: '重新登入',
                  onAction: () => context.push('/login'),
                ),
              ],
              if (offline) ...[
                const SizedBox(height: NiuSpacing.lg),
                const NiuBanner(
                  tone: NiuTone.neutral,
                  icon: NiuIcons.offline,
                  message: '目前離線，顯示上次同步的課表。下拉即可重新連線。',
                ),
              ],
              // Tablets: today on the left, the services beside it.
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: today,
                      ),
                    ),
                    const SizedBox(width: NiuSpacing.xxl),
                    Expanded(child: services),
                  ],
                )
              else ...[
                ...today,
                services,
              ],
              const SizedBox(height: NiuSpacing.xxxl),
              Text(
                '非官方工具，校務資訊以學校系統為準。',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.inkTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Today extends StatelessWidget {
  const _Today({
    required this.signedIn,
    required this.courses,
    required this.hasSchedule,
    this.onOpenCourse,
  });
  final bool signedIn;
  final List<HomeCourse> courses;
  final bool hasSchedule;
  final void Function(String course)? onOpenCourse;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!signedIn) {
      return NiuCard(
        padding: const EdgeInsets.all(NiuSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('登入後查看今天的課', style: theme.textTheme.titleMedium),
            const SizedBox(height: NiuSpacing.xs),
            Text('使用學校帳號登入，同步課表、M 園區與校園服務。', style: theme.textTheme.bodySmall),
            const SizedBox(height: NiuSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => context.push('/login'),
                child: const Text('登入校務系統'),
              ),
            ),
          ],
        ),
      );
    }
    if (courses.isEmpty) {
      final (icon, title, message) = hasSchedule
          ? (NiuIcons.rest, '今天沒有接下來的課', '好好安排剩下的時間。')
          : (NiuIcons.schedule, '還沒有課表', '開啟課表同步一次，這裡就會顯示今天的課。');
      return NiuCard(
        onTap: hasSchedule ? null : () => context.go('/schedule'),
        child: Row(
          children: [
            NiuIconTile(icon: icon, hue: NiuHue.amber),
            const SizedBox(width: NiuSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(message, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, course) in courses.indexed) ...[
          if (i > 0) const SizedBox(height: NiuSpacing.joined),
          _CourseBlock(
            course: course,
            // Only the first class not yet started is 下一堂.
            label: course.current
                ? '上課中'
                : courses.take(i).every((c) => c.current)
                ? '下一堂'
                : '稍後',
            first: i == 0,
            last: i == courses.length - 1,
            onOpen: onOpenCourse,
          ),
        ],
      ],
    );
  }
}

/// One class today. The first is the page's biggest element, on the accent's
/// tint; the one after it is a plain line joined below.
class _CourseBlock extends StatelessWidget {
  const _CourseBlock({
    required this.course,
    required this.label,
    required this.first,
    required this.last,
    this.onOpen,
  });
  final HomeCourse course;
  final String label;
  final bool first, last;
  final void Function(String course)? onOpen;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = NiuColors.of(context);
    final range = course.range;
    const outer = Radius.circular(NiuRadius.sheet);
    const inner = Radius.circular(NiuRadius.joined);
    final time = range == null
        ? course.time
        : first
        ? range.$1
        : '${range.$1}–${range.$2}';
    final place = [
      if (first && range != null) '到 ${range.$2}',
      if (course.room.isNotEmpty) course.room,
    ].join('・');
    return Material(
      color: first ? colors.accentSoft : colors.surface,
      borderRadius: BorderRadius.vertical(
        top: first ? outer : inner,
        bottom: last ? outer : inner,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen == null
            ? () => context.go('/schedule')
            : () => onOpen!(course.name),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: NiuSpacing.xl,
            vertical: first ? NiuSpacing.lg : 14,
          ),
          child: first
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        NiuBadge(
                          label: label,
                          tone: NiuTone.accent,
                          solid: true,
                        ),
                        const Spacer(),
                        Icon(NiuIcons.forward, color: colors.accent),
                      ],
                    ),
                    const SizedBox(height: NiuSpacing.sm),
                    Wrap(
                      spacing: NiuSpacing.md,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Text(
                          time,
                          style: text.displaySmall?.copyWith(
                            color: colors.accent,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(course.name, style: text.headlineSmall),
                        ),
                      ],
                    ),
                    if (place.isNotEmpty)
                      Text(
                        place,
                        style: text.bodyMedium?.copyWith(
                          color: colors.inkSecondary,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(course.name, style: text.titleMedium),
                          Text(
                            [time, if (place.isNotEmpty) place].join('・'),
                            style: text.bodySmall?.copyWith(
                              fontFeatures: tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                    NiuBadge(label: label),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Check-in is what every student opens every day, so it takes the row; the
/// library's gate code sits beside it, smaller.
class _QuickActions extends StatelessWidget {
  const _QuickActions();
  @override
  Widget build(BuildContext context) {
    final colors = NiuColors.of(context);
    final text = Theme.of(context).textTheme;
    const outer = Radius.circular(NiuRadius.sheet);
    const inner = Radius.circular(NiuRadius.sm);
    Widget action({
      required String hint,
      required String route,
      required Color color,
      required BorderRadius shape,
      required Widget child,
    }) => Semantics(
      button: true,
      label: hint,
      excludeSemantics: true,
      onTap: () => context.push(route),
      child: Material(
        color: color,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(route),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: NiuSpacing.md,
              vertical: NiuSpacing.lg,
            ),
            child: child,
          ),
        ),
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 5,
            child: action(
              hint: 'M 園區快速點名，掃描課堂 QR Code 簽到',
              route: '/attendance',
              color: colors.accent,
              shape: const BorderRadius.horizontal(left: outer, right: inner),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(NiuIcons.attendance, size: 32, color: colors.onAccent),
                  const SizedBox(width: NiuSpacing.md),
                  Flexible(
                    child: Text(
                      '點名',
                      style: text.headlineSmall?.copyWith(
                        color: colors.onAccent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: NiuSpacing.joined),
          Expanded(
            flex: 2,
            child: action(
              hint: '圖書館入館 QR Code',
              route: '/library',
              color: colors.surface,
              shape: const BorderRadius.horizontal(left: inner, right: outer),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(NiuIcons.library, size: 24, color: colors.accent),
                  const SizedBox(height: NiuSpacing.xs),
                  Text(
                    '入館碼',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
