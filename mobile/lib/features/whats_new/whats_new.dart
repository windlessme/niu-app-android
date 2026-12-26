import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/demo/demo_account.dart';
import '../../core/platform/app_version.dart';
import '../../shared/shared.dart';

/// User-facing notes for one release, like iOS's `ReleaseNotes`. Every
/// release adds an entry at the top of [catalog] for its pubspec version; a
/// test fails when the newest entry is not the version being built.
class ReleaseNotes {
  const ReleaseNotes(this.version, this.items);
  final String version;
  final List<ReleaseNote> items;

  /// Newest first.
  static const catalog = [
    ReleaseNotes('2.0.1', [
      ReleaseNote(
        Icons.map_rounded,
        NiuHue.green,
        '校園地圖自動更新',
        '有新的大樓或教室資料時，地圖會自己更新，不用等 App 改版。沒有網路時也能照常使用。',
      ),
    ]),
    ReleaseNotes('2.0.0', [
      ReleaseNote(
        Icons.auto_awesome_rounded,
        NiuHue.blue,
        '全新外觀',
        '整個 App 換上新的形狀、字體層次與動畫。選取的項目和按鈕統一用藍色，一眼就看得出來。',
      ),
      ReleaseNote(
        Icons.home_rounded,
        NiuHue.orange,
        '首頁更好用',
        '下一堂課放到最大，連堂的課合併成一筆。每天要用的點名放大在課表下方，旁邊就是圖書館入館碼。',
      ),
      ReleaseNote(
        Icons.view_agenda_rounded,
        NiuHue.green,
        '清單更精簡',
        '活動報名、M 園區待繳作業和設定重新整理過，更新時間統一放在頁面最上方。',
      ),
      ReleaseNote(
        NiuIcons.library,
        NiuHue.indigo,
        '入館碼自動恢復登入',
        '學校登入過期時，圖書館頁會自己重新登入並取得圖碼，不用再退回首頁。',
      ),
      ReleaseNote(
        NiuIcons.notifications,
        NiuHue.red,
        'M 園區通知更好讀',
        '通知只顯示老師寫的內容，去掉課程路徑、取消訂閱等郵件格式。',
      ),
    ]),
    ReleaseNotes('1.12.2', [
      ReleaseNote(
        Icons.qr_code_scanner_rounded,
        NiuHue.green,
        '掃描書本條碼找書',
        '「館藏查詢」的搜尋欄可以掃描封底的 ISBN 或圖書館貼的條碼，直接看這本書在不在館、放在哪裡。',
      ),
      ReleaseNote(
        Icons.date_range_rounded,
        NiuHue.orange,
        '設定每門課上到什麼時候',
        '有的課會提早結束。到「課表設定 → 上課週數」選第幾週或最後上課日，上完的課不會再出現在課表、小工具和提醒。',
      ),
      ReleaseNote(
        NiuIcons.calendar,
        NiuHue.red,
        '學期日期跟著行事曆',
        '上課提醒和小工具會在第 18 週結束，新學期也會自動換成新的日期。',
      ),
    ]),
    ReleaseNotes('1.10.1', [
      ReleaseNote(
        Icons.calendar_view_week_rounded,
        NiuHue.indigo,
        '課表顯示第幾週',
        '課表上方會顯示現在是學期的第幾週，寒暑假和預備週也會標出來，週次依學校行事曆。',
      ),
      ReleaseNote(
        Icons.photo_library_rounded,
        NiuHue.blue,
        '從照片匯入試排',
        '選課試排的掃描可以「從照片選取」，同學傳來的 QR Code 截圖也能直接匯入。',
      ),
    ]),
    ReleaseNotes('1.10.0', [
      ReleaseNote(
        Icons.campaign_rounded,
        NiuHue.blue,
        'App 公告推播',
        '重要消息和學校系統異動會直接推播到手機，可以在「設定 → 通知設定」關閉。',
      ),
    ]),
    ReleaseNotes('1.9.5', [
      ReleaseNote(
        Icons.edit_calendar_rounded,
        NiuHue.indigo,
        '選課試排',
        '首頁新增「選課試排」：查下學期每門課的時間、教室、學分與人數，加進試排就排在週課表上，衝堂一眼看出來。',
      ),
      ReleaseNote(
        Icons.qr_code_rounded,
        NiuHue.blue,
        '分享試排',
        '試排可以用 QR Code 或連結分享，同學掃描或點開就能匯入。',
      ),
    ]),
    ReleaseNotes('1.9.1', [
      ReleaseNote(
        Icons.rate_review_rounded,
        NiuHue.green,
        '在 App 裡填教學評量',
        '教師教學評量和教學助理問卷改成 App 原生畫面：列出每門課填了沒，題目直接在 App 裡作答送出。',
      ),
      ReleaseNote(
        Icons.support_agent_rounded,
        NiuHue.teal,
        '教學助理問卷免再登入',
        '登入 App 時有勾「記住登入」就會自動登入；沒有的話輸入一次密碼即可，密碼不會保存。',
      ),
    ]),
    ReleaseNotes('1.9.0', [
      ReleaseNote(
        Icons.rate_review_rounded,
        NiuHue.green,
        '教學評量',
        '首頁新增「教學評量」，顯示填答期間，教師教學評量免再登入就能填，教學助理問卷也能直接開啟。',
      ),
      ReleaseNote(
        Icons.widgets_rounded,
        NiuHue.purple,
        '郵件包裹移到小工具',
        '郵件包裹和停車位申請都在首頁的「小工具」裡。',
      ),
      ReleaseNote(
        Icons.local_parking_rounded,
        NiuHue.blue,
        '快捷列加入停車位',
        '桌面小工具「快捷列」多了「停車位」，一鍵查看自己的車位與申請進度。',
      ),
    ]),
    ReleaseNotes('1.8.2', [
      ReleaseNote(
        Icons.widgets_rounded,
        NiuHue.purple,
        '停車位申請在小工具裡',
        '停車位申請放在首頁的「小工具」裡，和館藏查詢、校園地圖放在一起。',
      ),
    ]),
    ReleaseNotes('1.8.0', [
      ReleaseNote(
        Icons.local_parking_rounded,
        NiuHue.blue,
        '停車位申請',
        '新增「停車位申請」，查看自己的機車、汽車車位與申請進度，以及申請期間、停車清潔費與申請須知。',
      ),
      ReleaseNote(
        Icons.receipt_long_rounded,
        NiuHue.green,
        '申請、續約與繳費單',
        '申請車位、續約、車籍變更和繳費單，直接在 App 裡開啟學校停車系統，不用另外登入。',
      ),
    ]),
    ReleaseNotes('1.7.0', [
      ReleaseNote(
        Icons.workspace_premium_rounded,
        NiuHue.amber,
        '獎助學金',
        '首頁新增「獎助學金」，列出學校公告的獎助學金，受理中的依截止日排序，可以搜尋資格與身分條件，辦法和申請表直接開啟。',
      ),
      ReleaseNote(
        Icons.account_balance_rounded,
        NiuHue.indigo,
        '我的申請與補助紀錄',
        '在同一個地方查看自己的獎助學金申請、學雜費減免與就學貸款紀錄。',
      ),
    ]),
    ReleaseNotes('1.6.1', [
      ReleaseNote(
        Icons.link_rounded,
        NiuHue.blue,
        '公告與通知的連結可以點了',
        '公告和通知內文裡的網址，例如問卷、講義連結，點一下就能開啟；通知也能看完整內容。',
      ),
    ]),
    ReleaseNotes('1.6.0', [
      ReleaseNote(
        Icons.campaign_rounded,
        NiuHue.orange,
        '所有課程公告一次看',
        'M 園區新增「所有課程公告」，各門課的公告依時間排在一起，新的會標成未讀，可以只看某一門課。',
      ),
      ReleaseNote(
        Icons.description_rounded,
        NiuHue.blue,
        '最近的教材',
        '課程頁直接列出最近上傳的檔案，資料夾裡的檔案也會攤開，一週內的新檔案標 NEW。',
      ),
      ReleaseNote(
        Icons.assignment_turned_in_rounded,
        NiuHue.green,
        '交作業前先確認',
        '上傳前會檢查檔案格式、數量與大小；正式繳交前列出要交的檔案，遲交也會先提醒。',
      ),
      ReleaseNote(
        Icons.class_rounded,
        NiuHue.purple,
        '課程卡片標出要交幾份',
        '課程列表直接顯示每門課還有幾份作業要交。',
      ),
    ]),
    ReleaseNotes('1.5.12', [
      ReleaseNote(
        Icons.login_rounded,
        NiuHue.purple,
        '恢復校務系統登入',
        '學校最近開始限制 App 的連線，登入時會出現「登入驗證未完成」。這一版已經恢復登入。',
      ),
      ReleaseNote(
        Icons.schedule_rounded,
        NiuHue.orange,
        '截止時間一看就懂',
        'M 園區的待繳作業寫出星期和幾點截止，旁邊標出還剩多久；午夜截止寫成前一天 24:00。',
      ),
      ReleaseNote(
        Icons.assignment_late_rounded,
        NiuHue.red,
        '分清楚還能不能補交',
        '逾期的作業分成「還能補交」和「已截止」，並依今天、明天、本週分組。',
      ),
    ]),
    ReleaseNotes('1.5.6', [
      ReleaseNote(
        Icons.qr_code_2_rounded,
        NiuHue.purple,
        '修正登入與圖書館通行碼',
        '配合學校系統更新，恢復登入與校務資料讀取，圖書館入館 QR Code 和借書條碼也能正常顯示。',
      ),
      ReleaseNote(
        Icons.warning_amber_rounded,
        NiuHue.orange,
        '期中預警預設收合',
        '期中預警卡片平常只顯示科目名稱，點標題就能看每一科被預警的原因。',
      ),
    ]),
  ];
}

class ReleaseNote {
  const ReleaseNote(this.icon, this.hue, this.title, this.detail);
  final IconData icon;
  final NiuHue hue;
  final String title, detail;
}

/// Introduces the installed version once after an update. Fresh installs
/// are not prompted; only notes newer than the last seen version are shown.
class WhatsNew {
  const WhatsNew._();
  static const lastSeenKey = 'app.whatsNew.lastSeenVersion';

  /// Notes for every unseen version up to the installed one, newest first.
  static final pending = ValueNotifier<List<ReleaseNotes>>(const []);

  /// The installed version once read.
  static final version = ValueNotifier<String?>(null);
  static List<ReleaseNotes> _catalog = ReleaseNotes.catalog;

  /// Notes for the installed version, for re-reading from 設定.
  static ReleaseNotes? get currentNotes =>
      _catalog.where((n) => n.version == version.value).firstOrNull;

  /// Call first thing at launch: whether the app was used before is read
  /// from the saved preferences before anything else writes to them.
  static Future<void> load({
    Future<String?>? installed,
    List<ReleaseNotes> catalog = ReleaseNotes.catalog,
  }) async {
    _catalog = catalog;
    try {
      final prefs = await SharedPreferences.getInstance();
      // Versions before this record still left preferences behind.
      final used = prefs.getKeys().isNotEmpty;
      final lastSeen = prefs.getString(lastSeenKey);
      final current =
          await (installed ?? AppVersion.current().then((v) => v?.name));
      if (current == null || !isNewer(current, '0')) return;
      version.value = current;
      final List<ReleaseNotes> unseen;
      if (lastSeen != null) {
        unseen = isNewer(current, lastSeen)
            ? [
                for (final notes in catalog)
                  if (isNewer(notes.version, lastSeen) &&
                      !isNewer(notes.version, current))
                    notes,
              ]
            : const [];
      } else {
        // Updated from a version before this record: the latest notes
        // only, which may belong to an earlier version than this one.
        unseen = used
            ? catalog
                  .where((n) => !isNewer(n.version, current))
                  .take(1)
                  .toList()
            : const [];
      }
      pending.value = storeScreenshots ? const [] : unseen;
      // Fresh installs and versions without notes are recorded right away,
      // so a later update compares against this version.
      if (pending.value.isEmpty) await _record(prefs, current);
    } catch (_) {}
  }

  static Future<void> markSeen() async {
    pending.value = const [];
    final current = version.value;
    if (current == null) return;
    try {
      await _record(await SharedPreferences.getInstance(), current);
    } catch (_) {}
  }

  static Future<void> _record(SharedPreferences prefs, String current) async {
    final lastSeen = prefs.getString(lastSeenKey);
    // Never move backwards, e.g. after installing an older test build.
    if (lastSeen != null && !isNewer(current, lastSeen)) return;
    await prefs.setString(lastSeenKey, current);
  }

  /// Compares dotted numeric versions: 1.10.0 is newer than 1.9.2.
  static bool isNewer(String a, String b) {
    List<int> parts(String v) => [
      for (final p in v.split('.')) int.tryParse(p.trim()) ?? 0,
    ];
    final x = parts(a), y = parts(b);
    for (var i = 0; i < x.length || i < y.length; i++) {
      final l = i < x.length ? x[i] : 0, r = i < y.length ? y[i] : 0;
      if (l != r) return l > r;
    }
    return false;
  }
}

/// Wraps the home screen and shows the notes once it is on screen, never
/// over another tab or a page opened from a link.
class WhatsNewPrompt extends StatefulWidget {
  const WhatsNewPrompt({super.key, required this.child});
  final Widget child;
  @override
  State<WhatsNewPrompt> createState() => _WhatsNewPromptState();
}

class _WhatsNewPromptState extends State<WhatsNewPrompt> {
  bool showing = false;

  @override
  void initState() {
    super.initState();
    WhatsNew.pending.addListener(_maybeShow);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybeShow();
  }

  @override
  void dispose() {
    WhatsNew.pending.removeListener(_maybeShow);
    super.dispose();
  }

  void _maybeShow() {
    // Inactive shell tabs keep their tickers off.
    final visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (showing || !visible || WhatsNew.pending.value.isEmpty) return;
    showing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheet) => WhatsNewSheet(
          notes: WhatsNew.pending.value,
          onContinue: () => Navigator.of(sheet).pop(),
        ),
      );
      // Swiping it away counts as seen too.
      await WhatsNew.markSeen();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class WhatsNewSheet extends StatelessWidget {
  const WhatsNewSheet({super.key, required this.notes, this.onContinue});
  final List<ReleaseNotes> notes;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = NiuColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(
              NiuSpacing.xl,
              0,
              NiuSpacing.xl,
              NiuSpacing.lg,
            ),
            children: [
              Semantics(
                header: true,
                child: Text('本次更新內容', style: text.headlineSmall),
              ),
              if (notes.isNotEmpty)
                Text(
                  'NIU-Life ${notes.first.version}',
                  style: text.bodyMedium?.copyWith(color: colors.inkSecondary),
                ),
              const SizedBox(height: NiuSpacing.lg),
              WhatsNewList(notes: notes, showVersions: notes.length > 1),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              NiuSpacing.xl,
              0,
              NiuSpacing.xl,
              NiuSpacing.md,
            ),
            child: FilledButton(
              onPressed: onContinue,
              child: const Text('開始使用'),
            ),
          ),
        ),
      ],
    );
  }
}

/// The notes from 設定.
class WhatsNewScreen extends StatelessWidget {
  const WhatsNewScreen({super.key, required this.notes});
  final ReleaseNotes notes;
  @override
  Widget build(BuildContext context) => NiuScrollPage(
    title: '版本 ${notes.version} 更新內容',
    children: [
      WhatsNewList(notes: [notes]),
    ],
  );
}

class WhatsNewList extends StatelessWidget {
  const WhatsNewList({
    super.key,
    required this.notes,
    this.showVersions = false,
  });
  final List<ReleaseNotes> notes;
  final bool showVersions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = NiuColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final release in notes) ...[
          if (showVersions) NiuSection(title: '版本 ${release.version}'),
          for (final item in release.items)
            Padding(
              padding: const EdgeInsets.only(bottom: NiuSpacing.lg),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NiuIconTile(icon: item.icon, hue: item.hue),
                    const SizedBox(width: NiuSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.title, style: text.titleMedium),
                          const SizedBox(height: NiuSpacing.xs),
                          Text(
                            item.detail,
                            style: text.bodyMedium?.copyWith(
                              color: colors.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
