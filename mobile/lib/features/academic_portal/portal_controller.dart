import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/analytics/app_analytics.dart';
import '../../core/session/campus_session.dart';
import '../../core/session/portal_snapshot_cache.dart';
import '../../core/web/portal_policy.dart';
import 'academic_portal_scripts.dart';
import 'portal_session_bridge.dart';

/// The hidden browser a portal page runs in, as far as [PortalController]
/// needs one; tests drive the controller with a scripted fake.
abstract interface class PortalWeb {
  Future<Object?> run(String script);
  Future<void> open(Uri uri, {Uri? referer});
  Future<void> stop();
}

/// Which school page to read, and how: see [AcademicPortalScreen] for what
/// each part does on screen.
class PortalPage {
  const PortalPage({
    required this.title,
    this.target,
    this.referer,
    this.menuLabel,
    this.extractScript,
    this.prepareScript,
    this.navigationScript,
    this.bridge = true,
    this.signInAgain,
    this.entryBuilder,
    this.onSnapshot,
    this.loadTimeout = const Duration(seconds: 60),
    this.demoSnapshot,
    this.cacheKey,
  });
  final String title;
  final Uri? target, referer;
  final String? menuLabel, extractScript, prepareScript, navigationScript;
  final bool bridge;
  final Future<bool> Function(
    CampusSession session,
    String account,
    String password,
    int epoch,
  )?
  signInAgain;
  final Future<Uri> Function(CampusSession session)? entryBuilder;
  final Future<void> Function(dynamic value, int epoch)? onSnapshot;
  final Duration loadTimeout;
  final Object? Function()? demoSnapshot;
  final String? cacheKey;

  /// The page acade expects [target] to be opened from.
  Uri get from =>
      referer ?? Uri.parse('https://acade.niu.edu.tw/NIU/MainFrame.aspx');
}

/// Reads one school page: gets in through SSO, follows the site's frames to
/// the target, runs the extraction script until it answers, and keeps the
/// result. It knows nothing of widgets; [AcademicPortalScreen] shows it.
///
/// Work happens only while the page is in the [foreground] and on top
/// ([routeActive]); [loadTimeout][PortalPage.loadTimeout] counts that time.
class PortalController extends ChangeNotifier {
  PortalController({
    required this.session,
    required PortalPage Function() page,
    void Function(String page, String reason)? report,
    this.foreground = true,
  }) : _page = page,
       _report = report ?? AppAnalytics.instance.error {
    session.addListener(sessionChanged);
    session.registerCleanup(clearWebData);
  }
  final CampusSession session;
  late final bridge = PortalSessionBridge(session);
  final PortalPage Function() _page;
  final void Function(String page, String reason) _report;
  PortalPage get page => _page();
  bool _disposed = false;

  PortalWeb? web;
  Uri? entry;
  dynamic snapshot;
  String? error;
  bool schoolPage = false;
  int? pollingGeneration;
  bool menuClicked = false;
  bool loading = true;
  int generation = 0;
  int epoch = 0;
  Timer? timer;
  Timer? deadline;
  final loadWatch = Stopwatch();
  bool foreground;
  bool routeActive = true;
  bool reusedAcademicSession = false;
  bool reconnecting = false;
  bool interactionRequired = false;
  final navigated = PageRequests();
  bool targetReady = false;
  bool eventLoginRequired = false;
  bool eventRecoveryAttempted = false;
  late String readRun;
  CachedSnapshot? cached;
  DateTime? snapshotAt;

  void syncWork() {
    final active =
        foreground &&
        routeActive &&
        error == null &&
        snapshot == null &&
        !(targetReady && page.extractScript == null);
    if (active) {
      timer ??= Timer.periodic(
        const Duration(milliseconds: 750),
        (_) => poll(),
      );
    } else {
      timer?.cancel();
      timer = null;
    }
    if (active && loading) {
      loadWatch.start();
      deadline ??= Timer(page.loadTimeout - loadWatch.elapsed, () {
        if (_disposed) return;
        _update(() {
          loading = false;
          error = '學校系統回應逾時。可以再試一次，或直接開啟學校網頁。';
          report('timeout');
        });
        syncWork();
      });
    } else {
      loadWatch.stop();
      deadline?.cancel();
      deadline = null;
    }
  }

  void sessionChanged() {
    if (session.coordinator.epoch != epoch && !_disposed) {
      timer?.cancel();
      deadline?.cancel();
      generation++;
      _update(() {
        snapshot = null;
        cached = null;
        entry = null;
        error = '已登出，請重新登入。';
        loading = false;
      });
      syncWork();
    }
  }

  Future<void> clearWebData() async {
    await web?.stop();
    await web?.run('sessionStorage.clear(); localStorage.clear();');
  }

  Future<void> start({bool preferCache = false}) async {
    final current = ++generation;
    readRun = '$current-${DateTime.now().microsecondsSinceEpoch}';
    epoch = session.coordinator.epoch;
    timer?.cancel();
    timer = null;
    deadline?.cancel();
    deadline = null;
    loadWatch
      ..stop()
      ..reset();
    try {
      await web?.stop();
    } catch (_) {
      // A platform view may already have been torn down during navigation.
    }
    if (_disposed || current != generation) return;
    web = null;
    navigated.clear();
    targetReady = false;
    eventLoginRequired = false;
    eventRecoveryAttempted = false;
    interactionRequired = false;
    reconnecting = false;
    schoolPage = false;
    reusedAcademicSession = bridge.canReuse(
      bridge: page.bridge,
      target: page.target,
      customEntry: page.entryBuilder != null,
    );
    if (!_disposed) {
      _update(() {
        error = null;
        loading = true;
        snapshot = null;
        entry = null;
      });
    }
    if (session.isDemo) {
      await showDemo(current);
      return;
    }
    if (preferCache && await showCached(current)) return;
    if (_disposed || current != generation) return;
    unawaited(restoreCache(current));
    syncWork();
    menuClicked = false;
    try {
      final uri = await bridge.entry(
        bridge: page.bridge,
        reuse: reusedAcademicSession,
        target: page.target,
        entryBuilder: page.entryBuilder,
      );
      if (_disposed || current != generation || error != null) return;
      if (!loading) return;
      session.coordinator.requireCurrent(epoch);
      _update(() => entry = uri);
    } catch (_) {
      if (!_disposed && current == generation) {
        deadline?.cancel();
        _update(() {
          error = '沒有連上校務系統，請重新登入後再試。';
          report('no_session');
          loading = false;
        });
        syncWork();
      }
    }
  }

  /// Why this page could not be read, as a fixed kind (see [AppAnalytics]).
  void report(String reason) => _report(page.title, reason);

  Future<void> restoreCache(int current) async {
    final key = page.cacheKey;
    if (key == null || cached != null) return;
    final owner = session.account;
    final value = await PortalSnapshotCache.of(session).read(key);
    if (_disposed ||
        current != generation ||
        value == null ||
        session.account != owner) {
      return;
    }
    _update(() => cached = value);
  }

  /// Shows the cached snapshot as the page; false when there is none.
  Future<bool> showCached(int current) async {
    final key = page.cacheKey;
    final owner = session.account;
    if (key == null) return false;
    final value = await PortalSnapshotCache.of(session).read(key);
    if (_disposed ||
        current != generation ||
        value == null ||
        session.account != owner) {
      return false;
    }
    _update(() {
      cached = value;
      snapshot = value.data;
      snapshotAt = value.updatedAt;
      loading = false;
    });
    syncWork();
    return true;
  }

  /// Pull to refresh: reads the page again and settles when it is done.
  Future<void> refresh() async {
    if (loading || reconnecting) return;
    await start();
    final until = DateTime.now().add(page.loadTimeout);
    while (!_disposed && loading && DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  void saveCache(dynamic value) {
    final key = page.cacheKey;
    final owner = session.account;
    if (key == null || owner == null || value is! Map<String, dynamic>) return;
    _update(() => cached = CachedSnapshot(DateTime.now(), value));
    unawaited(
      PortalSnapshotCache.of(
        session,
      ).write(key, value, epoch: epoch, owner: owner).catchError((_) {}),
    );
  }

  Future<void> showDemo(int current) async {
    timer?.cancel();
    timer = null;
    deadline?.cancel();
    deadline = null;
    final value = page.demoSnapshot?.call();
    if (value == null) {
      if (!_disposed && current == generation) {
        _update(() {
          error = '示範模式沒有提供這個學校頁面。';
          loading = false;
        });
      }
      return;
    }
    // Same JSON round trip as a school page, so parsers see the real shapes.
    final parsed = jsonDecode(jsonEncode(value));
    await page.onSnapshot?.call(parsed, epoch);
    if (_disposed || current != generation) return;
    _update(() {
      snapshot = parsed;
      snapshotAt = DateTime.now();
      loading = false;
      error = null;
    });
  }

  Future<void> expiredAcademicSession(int current) async {
    if (_disposed ||
        current != generation ||
        session.coordinator.epoch != epoch ||
        reconnecting) {
      return;
    }
    session.invalidateAcademicSession(epoch);
    if (!reusedAcademicSession) {
      _update(() {
        loading = false;
        error = '校務登入已過期，請重新登入。';
        report('session_expired');
        schoolPage = true;
      });
      syncWork();
      return;
    }
    // A reused Cookie can expire independently of SSO. Bridge once, never loop
    // or replay a school form when that bridge also requires user interaction.
    reusedAcademicSession = false;
    reconnecting = true;
    navigated.clear();
    targetReady = false;
    try {
      final uri = await session.academicEntry();
      if (_disposed ||
          current != generation ||
          error != null ||
          !foreground ||
          !routeActive) {
        return;
      }
      session.coordinator.requireCurrent(epoch);
      await web?.open(uri);
    } catch (_) {
      if (!_disposed && current == generation) {
        _update(() {
          loading = false;
          error = '沒有連上校務系統，請重新登入後再試。';
          report('no_session');
        });
        syncWork();
      }
    } finally {
      if (current == generation) reconnecting = false;
    }
  }

  Future<void> poll() async {
    if (pollingGeneration == generation ||
        web == null ||
        reconnecting ||
        !foreground ||
        !routeActive ||
        _disposed ||
        snapshot != null ||
        error != null) {
      return;
    }
    final current = generation;
    pollingGeneration = current;
    try {
      session.coordinator.requireCurrent(epoch);
      final web = this.web!;
      if (page.bridge || page.navigationScript != null) {
        final navigation = await web.run(
          page.navigationScript ?? academicNavigationScript(page.target),
        );
        if (_disposed ||
            current != generation ||
            error != null ||
            !foreground ||
            !routeActive) {
          return;
        }
        if (navigation == 'session-expired' && page.bridge) {
          await expiredAcademicSession(current);
          return;
        }
        if (navigation == 'interaction-required') {
          if (!interactionRequired) {
            _update(() {
              interactionRequired = true;
              report('interaction_required');
              loading = false;
              schoolPage = true;
            });
            syncWork();
          }
          return;
        }
        if (navigation == 'login-required') {
          final signInAgain = page.signInAgain;
          if (!eventRecoveryAttempted && !page.bridge && signInAgain != null) {
            eventRecoveryAttempted = true;
            final restored = await bridge.signInAgain(signInAgain, epoch);
            if (_disposed || current != generation || error != null) return;
            if (restored) {
              navigated.clear();
              await web.open(page.target!);
              return;
            }
          }
          deadline?.cancel();
          if (!eventLoginRequired) {
            // A prior attempt to visit ApplyMe may have redirected to login.
            // Permit that same destination once authentication has completed.
            navigated.clear();
            targetReady = false;
            _update(() {
              eventLoginRequired = true;
              report('login_required');
              loading = false;
              schoolPage = true;
            });
            syncWork();
          }
          return;
        }
        if ((eventLoginRequired || interactionRequired) && navigation != null) {
          _update(() {
            eventLoginRequired = false;
            interactionRequired = false;
            loading = true;
            schoolPage = false;
          });
          loadWatch.reset();
          syncWork();
        }
        if (navigation == 'ready') {
          targetReady = true;
          if (page.extractScript == null) {
            deadline?.cancel();
            timer?.cancel();
            _update(() => loading = false);
            syncWork();
          }
        } else if (navigation is String) {
          targetReady = false;
          final next = Uri.tryParse(navigation);
          if (next != null &&
              PortalPolicy.academic.allows(next) &&
              navigated.allow(next.toString())) {
            await web.open(
              next,
              referer: next == page.target && page.bridge ? page.from : null,
            );
            return;
          }
        } else {
          targetReady = false;
        }
      } else {
        targetReady = true;
      }
      if (page.menuLabel != null && !menuClicked) {
        final result = await web.run(academicMenuScript(page.menuLabel!));
        menuClicked = result == true;
      }
      if (page.extractScript == null) {
        syncWork();
        return;
      }
      if (page.target != null && !targetReady) return;
      final value = await web.run(
        academicReadScript(
          extract: page.extractScript!,
          prepare: page.prepareScript,
          run: readRun,
        ),
      );
      if (_disposed ||
          current != generation ||
          error != null ||
          !foreground ||
          !routeActive) {
        return;
      }
      if (value is String && value.isNotEmpty && value != 'null') {
        final envelope = jsonDecode(value) as Map<String, dynamic>;
        final identity = await web.run(academicDocumentIdentityScript(readRun));
        if (_disposed ||
            current != generation ||
            error != null ||
            !foreground ||
            !routeActive ||
            envelope['signature'] != identity) {
          return;
        }
        final parsed = jsonDecode(envelope['value'] as String);
        if (parsed != null &&
            !_disposed &&
            current == generation &&
            error == null) {
          session.coordinator.requireCurrent(epoch);
          if (page.bridge) session.confirmAcademicSession(epoch);
          await page.onSnapshot?.call(parsed, epoch);
          if (_disposed || current != generation || error != null) return;
          saveCache(parsed);
          _update(() {
            snapshot = parsed;
            snapshotAt = DateTime.now();
            loading = false;
            error = null;
          });
          timer?.cancel();
          deadline?.cancel();
          syncWork();
        }
      }
    } catch (_) {
      // Frames can navigate independently; bounded polling retries their DOM.
    } finally {
      if (pollingGeneration == current) pollingGeneration = null;
    }
  }

  /// The main frame finished loading [uri] in [from].
  Future<void> loaded(PortalWeb from, Uri uri) async {
    if (_disposed ||
        from != web ||
        error != null ||
        !foreground ||
        !routeActive) {
      return;
    }
    if (page.bridge && isAcademicSessionExpired(uri)) {
      await expiredAcademicSession(generation);
      return;
    }
    if (page.extractScript == null && page.navigationScript == null) {
      deadline?.cancel();
      _update(() => loading = false);
      syncWork();
    }
    await poll();
  }

  void attach(PortalWeb created, int viewGeneration) {
    if (_disposed || viewGeneration != generation) return;
    web = created;
  }

  void loadStarted(PortalWeb from) {
    if (from == web) targetReady = false;
  }

  /// A frame says its DOM changed. Only a wake-up, never data: a queued
  /// message may belong to an old page.
  Future<void> frameChanged(int viewGeneration) async {
    if (viewGeneration == generation && session.coordinator.epoch == epoch) {
      await poll();
    }
  }

  /// The main frame could not be loaded at all.
  void loadFailed(PortalWeb from) {
    if (_disposed || from != web) return;
    deadline?.cancel();
    timer?.cancel();
    _update(() {
      error = '學校網頁載入失敗，檢查網路後再試一次。';
      report('network');
      loading = false;
    });
    syncWork();
  }

  Future<void> httpFailed(
    PortalWeb from,
    int? status,
    int viewGeneration,
  ) async {
    if (_disposed || from != web) return;
    if (page.bridge && (status == 401 || status == 403)) {
      await expiredAcademicSession(viewGeneration);
      return;
    }
    _update(() {
      error = '學校系統暫時沒有回應，稍後再試。';
      report('http_error');
      loading = false;
    });
    syncWork();
  }

  void showSchoolPage(bool value) => _update(() => schoolPage = value);

  void setForeground(bool value) {
    foreground = value;
    syncWork();
    if (foreground && routeActive) unawaited(poll());
  }

  void setRouteActive(bool value) {
    routeActive = value;
    syncWork();
  }

  void _update(void Function() change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    generation++;
    timer?.cancel();
    deadline?.cancel();
    loadWatch.stop();
    session.removeListener(sessionChanged);
    session.unregisterCleanup(clearWebData);
    web?.stop();
    super.dispose();
  }
}

bool isAcademicSessionExpired(Uri uri) {
  if (!PortalPolicy.academic.allows(uri)) return false;
  final path = uri.path.toLowerCase();
  if (uri.host == 'ccsys1.niu.edu.tw' &&
      (path == '/sso' || path.startsWith('/sso/'))) {
    return true;
  }
  final guid = uri.queryParameters.entries.any(
    (e) => e.key.toLowerCase() == 'guid' && e.value.isNotEmpty,
  );
  return path.endsWith('/timeoutpage.aspx') ||
      path.endsWith('/default.aspx') ||
      (path.endsWith('/login.aspx') && !guid) ||
      path.endsWith('/account/login');
}

/// Each school page is asked for once, unless the WebView is still on the
/// page that asked for it a while later: Android can drop a load issued
/// while the school's frames are still settling, which left 在學證明 on the
/// acade home page.
class PageRequests {
  PageRequests({DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final DateTime Function() clock;
  static const retryAfter = Duration(seconds: 4);
  static const maxTries = 3;
  final _asked = <String, ({DateTime at, int tries})>{};

  bool allow(String url) {
    final now = clock();
    final last = _asked[url];
    if (last != null &&
        (last.tries >= maxTries || now.difference(last.at) < retryAfter)) {
      return false;
    }
    _asked[url] = (at: now, tries: (last?.tries ?? 0) + 1);
    return true;
  }

  void clear() => _asked.clear();
}
