import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/demo/demo_data.dart';
import '../../core/session/campus_session.dart';
import '../../shared/shared.dart';
import 'parking_client.dart';
import 'parking_data.dart';

/// 停車位申請: the student's scooter and car spaces, application periods,
/// rates and notes, read natively. Applying, renewing and the rest happen on
/// the school's own page, opened signed in.
class ParkingScreen extends StatefulWidget {
  const ParkingScreen({super.key, this.session, this.load, this.now});
  final CampusSession? session;

  /// Test seam.
  final Future<ParkingOverview> Function()? load;
  final DateTime? now;
  @override
  State<ParkingScreen> createState() => _ParkingScreenState();
}

class _ParkingScreenState extends State<ParkingScreen> {
  late final session = widget.session ?? CampusSession.instance;
  late Future<ParkingOverview> overview = _load();
  ParkingKind? kind;

  Future<ParkingOverview> _load() async {
    if (widget.load != null) return widget.load!();
    if (session.isDemo) return ParkingOverview(DemoData.parking);
    final epoch = session.coordinator.epoch;
    final client = ParkingClient();
    try {
      await client.signIn(await session.grantedGuid(parkingAddress));
      session.coordinator.requireCurrent(epoch);
      final result = await client.overview();
      session.coordinator.requireCurrent(epoch);
      return result;
    } finally {
      client.close();
    }
  }

  Future<void> reload() async {
    final next = _load();
    setState(() => overview = next);
    try {
      await next;
    } catch (_) {
      // The error is on screen.
    }
  }

  Future<void> openWeb(String path, String title) async {
    if (session.isDemo) {
      showNiuMessage(context, '示範模式不開啟學校停車系統');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ParkingWebScreen(session: session, path: path, title: title),
      ),
    );
    // Whatever was done there shows on return.
    if (mounted) reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<ParkingOverview>(
    future: overview,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (snapshot.connectionState != ConnectionState.done) {
        return const NiuScrollPage(
          title: '停車位申請',
          children: [NiuLoading(message: '正在讀取停車系統')],
        );
      }
      if (data == null) {
        final error = snapshot.error;
        return NiuScrollPage(
          title: '停車位申請',
          children: [
            NiuError(
              title: error is ParkingException ? error.message : '暫時無法讀取停車系統',
              message: error is ParkingException
                  ? '可以到學校停車系統網頁確認，或洽總務處事務組。'
                  : '檢查網路連線後再試一次。',
              onRetry: reload,
            ),
          ],
        );
      }
      final scooter = data.of(ParkingKind.scooter);
      final car = data.of(ParkingKind.car);
      // Open on the kind the student already has, scooter otherwise.
      final shown =
          kind ??
          (car.vehicles.isNotEmpty && scooter.vehicles.isEmpty
              ? ParkingKind.car
              : ParkingKind.scooter);
      return NiuScrollPage(
        title: '停車位申請',
        onRefresh: reload,
        children: [
          NiuSegmented<ParkingKind>(
            segments: [for (final k in ParkingKind.values) (k, k.label)],
            value: shown,
            onChanged: (k) => setState(() => kind = k),
          ),
          const SizedBox(height: NiuSpacing.lg),
          ParkingDashboardView(
            key: ValueKey(shown),
            dashboard: shown == ParkingKind.scooter ? scooter : car,
            now: widget.now ?? DateTime.now(),
            onOpen: openWeb,
          ),
        ],
      );
    },
  );
}

class ParkingDashboardView extends StatelessWidget {
  const ParkingDashboardView({
    super.key,
    required this.dashboard,
    required this.now,
    required this.onOpen,
  });
  final ParkingDashboard dashboard;
  final DateTime now;
  final void Function(String path, String title) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = dashboard;
    final label = d.kind.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NiuCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  NiuIconTile(
                    icon: d.kind == ParkingKind.scooter
                        ? Icons.two_wheeler_rounded
                        : Icons.directions_car_rounded,
                    hue: NiuHue.blue,
                  ),
                  const SizedBox(width: NiuSpacing.md),
                  Expanded(
                    child: Text(
                      '$label停車位',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  NiuBadge(
                    label: d.status,
                    tone: d.status == '受理中'
                        ? NiuTone.success
                        : d.status == '申請已截止' || d.status == '未開放申請'
                        ? NiuTone.neutral
                        : NiuTone.accent,
                  ),
                ],
              ),
              const SizedBox(height: NiuSpacing.sm),
              for (final w in d.windows)
                NiuKeyValue(label: w.label, value: w.period),
              if (d.limit > 0)
                NiuKeyValue(label: '已申請', value: '${d.used} / ${d.limit} 個車位'),
              if (d.notice.isNotEmpty) ...[
                const SizedBox(height: NiuSpacing.sm),
                Text(d.notice, style: theme.textTheme.bodySmall),
              ],
              if (!d.canApplyNew && d.reason.isNotEmpty) ...[
                const SizedBox(height: NiuSpacing.sm),
                NiuBanner(tone: NiuTone.neutral, message: d.reason),
              ],
              if (d.canApplyNew) ...[
                const SizedBox(height: NiuSpacing.md),
                FilledButton.icon(
                  icon: const Icon(NiuIcons.add),
                  label: Text('申請$label停車位'),
                  onPressed: () => onOpen(
                    d.kind.throughRules(d.kind.application),
                    '申請$label停車位',
                  ),
                ),
                const SizedBox(height: NiuSpacing.xs),
                Text(
                  '在學校停車系統填寫，需上傳駕照與行照照片。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        NiuSection(
          title: '我的$label車位',
          child: d.vehicles.isEmpty
              ? NiuCard(
                  child: Text(
                    '目前沒有$label車位或審核中的申請。',
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              : Column(
                  children: [
                    for (final v in d.vehicles)
                      Padding(
                        padding: const EdgeInsets.only(bottom: NiuSpacing.md),
                        child: ParkingVehicleCard(
                          vehicle: v,
                          now: now,
                          onOpen: onOpen,
                        ),
                      ),
                  ],
                ),
        ),
        if (d.history.isNotEmpty)
          NiuSection(
            title: '申請紀錄',
            child: NiuGroup(
              insetDividers: NiuSpacing.lg,
              children: [
                for (final r in d.history)
                  NiuRow(
                    title: [
                      r.plate,
                      r.rentType,
                    ].where((t) => t.isNotEmpty).join(' · '),
                    subtitle: r.period.isEmpty ? null : r.period,
                    value: r.result,
                  ),
              ],
            ),
          ),
        if (d.rates.isNotEmpty)
          NiuSection(
            title: '停車清潔費',
            child: NiuCard(
              child: Column(
                children: [
                  for (final r in d.rates)
                    NiuKeyValue(label: r.label, value: '${_money(r.amount)} 元'),
                ],
              ),
            ),
          ),
        if (d.memo.isNotEmpty)
          NiuSection(
            title: '申請須知',
            child: NiuCard(child: SelectableText(d.memo)),
          ),
        const SizedBox(height: NiuSpacing.lg),
        NiuGroup(
          children: [
            NiuRow(
              icon: NiuIcons.external,
              hue: NiuHue.blue,
              title: '在停車系統網頁管理',
              subtitle: '修改或取消申請、查看完整紀錄',
              onTap: () => onOpen(d.kind.home, '$label承租'),
            ),
          ],
        ),
      ],
    );
  }
}

class ParkingVehicleCard extends StatelessWidget {
  const ParkingVehicleCard({
    super.key,
    required this.vehicle,
    required this.now,
    required this.onOpen,
  });
  final ParkingVehicle vehicle;
  final DateTime now;
  final void Function(String path, String title) onOpen;

  static const _actions = [
    ('voucher', '繳費單', Icons.receipt_long_outlined),
    ('renew', '續約', Icons.autorenew_rounded),
    ('vehicleChange', '車籍變更', Icons.swap_horiz_rounded),
    ('refund', '退租', Icons.logout_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = vehicle;
    final left = v.daysLeft(now);
    final actions = [
      for (final (key, label, icon) in _actions)
        if (v.actions[key] case final a? when a.usable) (key, label, icon, a),
    ];
    return NiuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  v.plate.isEmpty ? '（未填車牌）' : v.plate,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
              if (v.statusLabel.isNotEmpty)
                NiuBadge(label: v.statusLabel, tone: parkingTone(v.status)),
            ],
          ),
          const SizedBox(height: NiuSpacing.xs),
          Text(
            [
              if (v.color.isNotEmpty) v.color,
              if (v.rentKind.isNotEmpty) v.rentKind,
              if (v.rentType.isNotEmpty) v.rentType,
            ].join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: NiuSpacing.sm),
          if (v.period.isNotEmpty)
            NiuKeyValue(
              label: '期間',
              value: left.isEmpty ? v.period : '${v.period}\n$left',
            ),
          if (v.amount != null)
            NiuKeyValue(
              label: '金額',
              value: [
                '${_money(v.amount!)} 元',
                if (v.payment.isNotEmpty) v.payment,
              ].join(' · '),
            ),
          if (v.paidAt.isNotEmpty) NiuKeyValue(label: '繳費日', value: v.paidAt),
          for (final c in v.changes)
            NiuKeyValue(label: c.label, value: c.status),
          if (v.rejection.isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.sm),
            NiuBanner(tone: NiuTone.error, message: '退件原因：${v.rejection}'),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: NiuSpacing.md),
            Wrap(
              spacing: NiuSpacing.sm,
              runSpacing: NiuSpacing.sm,
              children: [
                for (final (key, label, icon, a) in actions)
                  OutlinedButton.icon(
                    icon: Icon(icon, size: 18),
                    label: Text(label),
                    onPressed: () => onOpen(
                      key == 'renew' ? v.kind.throughRules(a.url) : a.url,
                      '${v.kind.label}$label',
                    ),
                  ),
              ],
            ),
          ],
          if (v.canModify || v.canCancel) ...[
            const SizedBox(height: NiuSpacing.sm),
            TextButton(
              onPressed: () => onOpen(v.kind.home, '${v.kind.label}承租'),
              child: Text(
                v.canModify && v.canCancel
                    ? '修改或取消申請'
                    : v.canModify
                    ? '修改申請'
                    : '取消申請',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

NiuTone parkingTone(String status) => switch (status) {
  'active' => NiuTone.success,
  'expiring' || 'pending-payment' => NiuTone.warning,
  'pending-start' || 'pending-lottery' || 'reviewing' => NiuTone.accent,
  'rejected' => NiuTone.error,
  _ => NiuTone.neutral,
};

String _money(int amount) => amount.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

/// The school's parking page at [path], signed in through a freshly
/// granted GUID: its login page trades the GUID and then goes to returnUrl.
class ParkingWebScreen extends StatefulWidget {
  const ParkingWebScreen({
    super.key,
    required this.session,
    required this.path,
    required this.title,
  });
  final CampusSession session;
  final String path;
  final String title;
  @override
  State<ParkingWebScreen> createState() => _ParkingWebScreenState();
}

class _ParkingWebScreenState extends State<ParkingWebScreen> {
  late final Future<Uri> entry = _entry();
  Future<Uri> _entry() async =>
      Uri.https('ccsys1.niu.edu.tw', '/ParkingV2/login', {
        'guid': await widget.session.grantedGuid(parkingAddress),
        'returnUrl': widget.path,
      });
  double progress = 0;
  bool failed = false;

  static bool allowed(Uri u) =>
      u.scheme == 'https' &&
      u.port == 443 &&
      u.userInfo.isEmpty &&
      u.host == 'ccsys1.niu.edu.tw' &&
      u.path.startsWith('/ParkingV2/');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: NiuAppBar(title: widget.title),
    body: SafeArea(
      top: false,
      child: FutureBuilder<Uri>(
        future: entry,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: SingleChildScrollView(
                child: NiuError(
                  title: '無法開啟停車系統',
                  message: '返回後再試一次；若仍無法開啟，請重新登入校務帳號。',
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: NiuLoading(message: '正在連線'));
          }
          return Column(
            children: [
              SizedBox(
                height: 2,
                child: progress < 1
                    ? LinearProgressIndicator(
                        value: progress,
                        minHeight: 2,
                        borderRadius: BorderRadius.zero,
                      )
                    : null,
              ),
              if (failed)
                const Padding(
                  padding: EdgeInsets.all(NiuSpacing.gutter),
                  child: NiuBanner(
                    tone: NiuTone.error,
                    message: '網頁載入失敗，返回後再試一次。',
                  ),
                ),
              Expanded(
                child: InAppWebView(
                  initialUrlRequest: URLRequest(
                    url: WebUri('${snapshot.data}'),
                  ),
                  initialSettings: InAppWebViewSettings(
                    useShouldOverrideUrlLoading: true,
                    javaScriptEnabled: true,
                    domStorageEnabled: true,
                    allowFileAccess: false,
                    allowContentAccess: true,
                    supportMultipleWindows: false,
                  ),
                  shouldOverrideUrlLoading: (_, action) async =>
                      action.request.url != null &&
                          allowed(Uri.parse('${action.request.url}'))
                      ? NavigationActionPolicy.ALLOW
                      : NavigationActionPolicy.CANCEL,
                  onProgressChanged: (_, p) {
                    if (mounted) setState(() => progress = p / 100);
                  },
                  onReceivedError: (_, request, error) {
                    if (request.isForMainFrame == true && mounted) {
                      setState(() => failed = true);
                    }
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
