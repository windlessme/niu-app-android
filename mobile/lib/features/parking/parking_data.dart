/// 停車場租賃管理系統 (ccsys1 /ParkingV2): the student's own scooter and car
/// spaces, read from the same API the school's page uses.
library;

/// The portal tile's address; its GUID is granted per app.
const parkingAddress = 'https://ccsys1.niu.edu.tw/ParkingV2/';

enum ParkingKind {
  scooter('機車', 'S', '/parking/scooter', '/parking/scooter/application'),
  car('汽車', 'C', '/parking/car', '/parking/car/application');

  const ParkingKind(this.label, this.code, this.home, this.application);
  final String label, code, home, application;

  /// New applications and renewals pass the rules page first, which hands
  /// the form its acceptance.
  String throughRules(String target) =>
      '/rules?type=$code&return=${Uri.encodeComponent(target)}';
}

/// What /parking/car/me, /parking/scooter-applications/me and the two
/// application init calls return, kept as the school sends it.
class ParkingOverview {
  const ParkingOverview(this.raw);
  final Map<String, dynamic> raw;

  ParkingDashboard of(ParkingKind kind) => ParkingDashboard.fromJson(
    kind,
    _map(raw[kind.name]),
    _map(raw['${kind.name}Init']),
  );
}

class ParkingDashboard {
  ParkingDashboard.fromJson(
    this.kind,
    Map<String, dynamic> me,
    Map<String, dynamic> init,
  ) : used = _int(_map(me['capacity'])['used']),
      limit = _int(_map(me['capacity'])['limit']),
      reason = _text(_map(me['capacity'])['disabledReason']).isNotEmpty
          ? _text(_map(me['capacity'])['disabledReason'])
          : _text(_map(me['openWindow'])['disabledReason']),
      canApplyNew = me['canApplyNew'] == true,
      isOpen = _map(me['openWindow'])['isOpen'] == true,
      phase = _text(_map(me['openWindow'])['phase']),
      notice = _text(_map(me['openWindow'])['notice']),
      windows = _windows(
        kind,
        _map(me['openWindow']),
        _map(init['openWindow']),
      ),
      vehicles = [
        for (final v in me['activeVehicles'] as List? ?? const [])
          if (v is Map) ParkingVehicle.fromJson(kind, _map(v)),
      ],
      history = [
        for (final r in me['history'] as List? ?? const [])
          if (r is Map) ParkingRecord.fromJson(_map(r)),
      ],
      rates = _rates(kind, _map(init['rates'])),
      memo = parkingMemoText(_text(init['applicationMemo']));

  final ParkingKind kind;
  final int used, limit;

  /// Why a new application is not possible, in the school's words.
  final String reason;
  final bool canApplyNew, isOpen;

  /// Car only: Open, BeforeOpen, AwaitingLottery or AfterLottery.
  final String phase;
  final String notice;
  final List<({String label, String period})> windows;
  final List<ParkingVehicle> vehicles;
  final List<ParkingRecord> history;
  final List<({String label, int amount})> rates;
  final String memo;

  /// A word on the application period, as the school's page puts it.
  String get status => switch (kind) {
    ParkingKind.scooter => isOpen ? '受理中' : '未開放申請',
    ParkingKind.car => switch (phase) {
      'Open' => '受理中',
      'BeforeOpen' => '即將開放',
      'AwaitingLottery' => '抽籤作業中',
      _ when isOpen => '受理中',
      _ => '申請已截止',
    },
  };

  static List<({String label, String period})> _windows(
    ParkingKind kind,
    Map<String, dynamic> me,
    Map<String, dynamic> init,
  ) {
    String? period(Object? from, Object? to) {
      final a = parkingDay(from), b = parkingDay(to);
      return a.isEmpty || b.isEmpty ? null : '$a～$b';
    }

    return switch (kind) {
      ParkingKind.scooter => [
        if (period(me['yearStartAt'], me['yearCloseAt']) case final p?)
          (label: '學年制', period: p),
        if (period(me['smsStartAt'], me['smsCloseAt']) case final p?)
          (label: '學期制', period: p),
      ],
      ParkingKind.car => [
        if (period(me['startAt'], me['closeAt']) case final p?)
          (label: '申請登記', period: p),
        if (parkingDay(me['lotteryAt']) case final d when d.isNotEmpty)
          (label: '抽籤', period: d),
        if (period(init['yearStartAt'], init['yearCloseAt']) case final p?)
          (label: '租用期間', period: p),
      ],
    };
  }

  static List<({String label, int amount})> _rates(
    ParkingKind kind,
    Map<String, dynamic> rates,
  ) => [
    for (final (key, label) in switch (kind) {
      ParkingKind.scooter => const [
        ('yearAmount', '學年制'),
        ('smsAmount', '學期制'),
        ('middleYearAmount', '學年制（中低收入戶）'),
        ('middleSmsAmount', '學期制（中低收入戶）'),
        ('lowYearAmount', '學年制（低收入戶）'),
        ('lowSmsAmount', '學期制（低收入戶）'),
      ],
      ParkingKind.car => const [('monthAmount', '月制'), ('yearAmount', '年制')],
    })
      if (rates[key] is num)
        (label: label, amount: (rates[key] as num).round()),
  ];
}

/// One button on a space: voucher, renew, refund or vehicleChange.
class ParkingAction {
  ParkingAction.fromJson(Map<String, dynamic> json)
    : enabled = json['enabled'] == true,
      reason = _text(json['reason']),
      url = _text(json['url']);
  final bool enabled;
  final String reason, url;

  /// Only paths inside the parking site.
  bool get usable => enabled && url.startsWith('/') && !url.startsWith('//');
}

class ParkingVehicle {
  ParkingVehicle.fromJson(this.kind, Map<String, dynamic> json)
    : plate = _text(json['carNumber']),
      color = _text(json['carColor']),
      rentKind = _rentKind(kind, _text(json['rentKind'])),
      rentType = _text(json['rentType']),
      starts = _text(json['rentStartAt']),
      closes = _text(json['rentCloseAt']),
      status = _text(json['status']),
      statusLabel = _text(json['statusLabel']),
      amount = json['amount'] is num ? (json['amount'] as num).round() : null,
      payment = [
        _text(json['discountName']),
        _text(json['paymentLabel']),
      ].firstWhere((t) => t.isNotEmpty, orElse: () => ''),
      paidAt = parkingDay(json['paymentTime']),
      memo = _text(json['memo']),
      canModify = json['canModifyApplication'] == true,
      canCancel = json['canCancelApplication'] == true,
      actions = {
        for (final e in _map(json['actions']).entries)
          if (e.value is Map) e.key: ParkingAction.fromJson(_map(e.value)),
      },
      changes = [
        for (final e in _map(json['subApplications']).entries)
          if (e.value is Map)
            (
              label: e.key == 'refund' ? '退租申請' : '車籍變更',
              status: _text(_map(e.value)['statusLabel']),
            ),
      ];

  final ParkingKind kind;
  final String plate, color, rentKind, rentType, starts, closes;
  final String status, statusLabel, payment, paidAt, memo;
  final int? amount;
  final bool canModify, canCancel;
  final Map<String, ParkingAction> actions;
  final List<({String label, String status})> changes;

  String get period {
    final a = parkingDay(starts), b = parkingDay(closes);
    return a.isEmpty && b.isEmpty ? '' : '$a～$b';
  }

  /// 還剩 N 天 while in use, as the school's card says.
  String daysLeft(DateTime now) {
    if (status == 'pending-start') return '待生效';
    final end = parkingInstant(closes);
    if (!{'active', 'expiring'}.contains(status) || end == null) return '';
    final left = end.difference(now);
    return left.isNegative ? '' : '還剩 ${(left.inHours / 24).ceil()} 天';
  }

  /// Rejected applications carry the reason in memo.
  String get rejection => status == 'rejected' ? memo : '';

  static String _rentKind(ParkingKind kind, String value) =>
      (kind == ParkingKind.scooter
          ? const {'年': '學年制', '學期': '學期制'}
          : const {'年': '年制', '月': '月制'})[value] ??
      value;
}

class ParkingRecord {
  ParkingRecord.fromJson(Map<String, dynamic> json)
    : plate = _text(json['carNumber']),
      rentType = _text(json['rentType']),
      result = _text(json['verifyStatusLabel']).isNotEmpty
          ? _text(json['verifyStatusLabel'])
          : _text(json['statusLabel']),
      period = [
        parkingDay(json['rentStartAt']),
        parkingDay(json['rentCloseAt']),
      ].where((d) => d.isNotEmpty).join('～');
  final String plate, rentType, result, period;
}

/// 2026-08-05T00:00:00 (Taipei, no zone) → 2026/08/05.
String parkingDay(Object? value) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(_text(value));
  return m == null ? '' : '${m[1]}/${m[2]}/${m[3]}';
}

/// The school's zone-less Taipei time as an instant.
DateTime? parkingInstant(String value) {
  final m = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2})(?::(\d{2}))?)?',
  ).firstMatch(value);
  if (m == null) return null;
  int at(int i) => int.tryParse(m[i] ?? '') ?? 0;
  return DateTime.utc(
    at(1),
    at(2),
    at(3),
    at(4),
    at(5),
    at(6),
  ).subtract(const Duration(hours: 8));
}

/// The application notes: the car one is rich-text HTML, the scooter one
/// plain text with 一、二、 running on.
String parkingMemoText(String html) {
  var n = 0;
  var text = html
      .replaceAllMapped(RegExp(r'<li[^>]*>', caseSensitive: false), (_) {
        n++;
        return '\n$n. ';
      })
      .replaceAll(RegExp(r'<br\s*/?>|</p>|</div>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  const entities = {
    '&nbsp;': ' ',
    '&quot;': '"',
    '&#39;': "'",
    '&lt;': '<',
    '&gt;': '>',
    '&amp;': '&',
  };
  for (final e in entities.entries) {
    text = text.replaceAll(e.key, e.value);
  }
  text = text.replaceAllMapped(
    RegExp(r'(?<=[^\n])(?=[二三四五六七八九十]、)'),
    (_) => '\n',
  );
  return text
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r'[ \t　]+'), ' ').trim())
      .where((l) => l.isNotEmpty)
      .join('\n');
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

int _int(Object? value) => value is num ? value.round() : 0;

String _text(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.toLowerCase() == 'null' ? '' : text;
}
