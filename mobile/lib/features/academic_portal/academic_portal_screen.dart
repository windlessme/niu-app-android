import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';

import '../../shared/shared.dart';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../authentication/login_screen.dart';
import '../../core/session/campus_session.dart';
import '../../core/session/portal_snapshot_cache.dart';
import '../../core/web/portal_policy.dart';
import 'academic_portal_scripts.dart';
import 'portal_controller.dart';
export 'portal_controller.dart' show PageRequests, isAcademicSessionExpired;
export 'academic_portal_scripts.dart';

/// Visible school-page fallback and an optional native presentation of its DOM.
/// All frames use the platform's shared cookie store, including SSO and Moodle.
class AcademicPortalScreen extends StatefulWidget {
  const AcademicPortalScreen({
    super.key,
    required this.title,
    this.target,
    this.menuLabel,
    this.extractScript,
    this.snapshotBuilder,
    this.prepareScript,
    this.session,
    this.bridge = true,
    this.signInAgain,
    this.entryBuilder,
    this.navigationScript,
    this.onSnapshot,
    this.referer,
    this.webViewBuilder,
    this.loadTimeout = const Duration(seconds: 60),
    this.header,
    this.demoSnapshot,
    this.cacheKey,
    this.cacheFirst = false,
  });

  /// Keeps the last snapshot under this key (see [PortalSnapshotCache]) and
  /// shows it while a fresh one loads, or instead of an error.
  final String? cacheKey;

  /// Opens on the cached snapshot without reading the school page; pull
  /// down or the refresh button reads it again.
  final bool cacheFirst;

  /// Review demo: the value this page's extraction would return. Without it,
  /// the page is unavailable in demo mode; no WebView is ever created.
  final Object? Function()? demoSnapshot;

  /// Persistent control under the top bar (e.g. a view switcher).
  final Widget? header;

  /// Shown in the top bar and reported with load errors: keep it a fixed
  /// page name, never school or student text.
  final String title;
  final Uri? target;
  final Uri? referer;

  /// Test seam; lazily creates the platform view only on supported platforms.
  final Widget Function(Widget Function() create)? webViewBuilder;
  final Duration loadTimeout;
  final String? menuLabel;
  final String? extractScript;
  final String? prepareScript;
  final Widget Function(BuildContext, dynamic)? snapshotBuilder;
  final CampusSession? session;
  final bool bridge;

  /// For a site with its own sign-in ([bridge] false): signs in again with
  /// the remembered school password when the site asks, once per visit.
  /// Returns whether it worked.
  final Future<bool> Function(
    CampusSession session,
    String account,
    String password,
    int epoch,
  )?
  signInAgain;
  final Future<Uri> Function(CampusSession session)? entryBuilder;
  final String? navigationScript;
  final Future<void> Function(dynamic value, int epoch)? onSnapshot;

  PortalPage get page => PortalPage(
    title: title,
    target: target,
    referer: referer,
    menuLabel: menuLabel,
    extractScript: extractScript,
    prepareScript: prepareScript,
    navigationScript: navigationScript,
    bridge: bridge,
    signInAgain: signInAgain,
    entryBuilder: entryBuilder,
    onSnapshot: onSnapshot,
    loadTimeout: loadTimeout,
    demoSnapshot: demoSnapshot,
    cacheKey: cacheKey,
  );

  @override
  State<AcademicPortalScreen> createState() => _AcademicPortalScreenState();
}

class _AcademicPortalScreenState extends State<AcademicPortalScreen>
    with WidgetsBindingObserver {
  late final session = widget.session ?? CampusSession.instance;
  late final portal = PortalController(
    session: session,
    page: () => widget.page,
    foreground:
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    portal.start(preferCache: widget.cacheFirst);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    portal.setRouteActive(ModalRoute.of(context)?.isCurrent ?? true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      portal.setForeground(state == AppLifecycleState.resumed);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    portal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: portal,
    builder: (context, _) => buildPortal(context),
  );

  Widget buildPortal(BuildContext context) {
    final PortalController(
      :snapshot,
      :cached,
      :schoolPage,
      :error,
      :interactionRequired,
      :eventLoginRequired,
      :loading,
      :reconnecting,
      :entry,
      :snapshotAt,
    ) = portal;
    final viewGeneration = portal.generation;
    // A fresh snapshot, or the cached one while that loads or fails.
    final shown = snapshot ?? cached?.data;
    final showContent =
        shown != null && !schoolPage && widget.snapshotBuilder != null;
    final nativeCover =
        !schoolPage && widget.extractScript != null && !showContent;
    final stale = snapshot == null && cached != null;
    final blocked = error != null || interactionRequired || eventLoginRequired;
    return Scaffold(
      appBar: NiuAppBar(
        title: widget.title,
        actions: [
          if (widget.extractScript != null && !session.isDemo)
            NiuIconButton(
              tooltip: schoolPage ? '回到 App 檢視' : '查看學校網頁',
              icon: schoolPage
                  ? Icons.dashboard_rounded
                  : Icons.language_rounded,
              onPressed: () => portal.showSchoolPage(!schoolPage),
            ),
          NiuIconButton(
            tooltip: '重新整理',
            icon: NiuIcons.refresh,
            onPressed: loading || reconnecting ? null : () => portal.start(),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (widget.header != null)
              Padding(
                padding: NiuLayout.page(
                  context,
                  top: NiuSpacing.xs,
                  bottom: NiuSpacing.md,
                ),
                child: widget.header,
              ),
            if (eventLoginRequired)
              banner(
                NiuBanner(
                  tone: NiuTone.warning,
                  message: '活動報名的登入已過期。重新登入後會回到這個頁面。',
                  actionLabel: '重新登入活動報名',
                  onAction: signIn,
                ),
              ),
            if (interactionRequired)
              banner(
                const NiuBanner(
                  tone: NiuTone.warning,
                  message: '請在學校網頁完成驗證或登入，完成後會自動繼續。',
                ),
              ),
            if (loading && !nativeCover)
              const SizedBox(
                height: 2,
                child: LinearProgressIndicator(
                  minHeight: 2,
                  borderRadius: BorderRadius.zero,
                ),
              ),
            if (error != null && !nativeCover)
              banner(
                NiuBanner(
                  tone: NiuTone.error,
                  message: error,
                  actionLabel: '重新登入',
                  onAction: signIn,
                ),
              ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (entry != null)
                    ExcludeSemantics(
                      excluding: nativeCover || showContent,
                      child: IgnorePointer(
                        ignoring: nativeCover || showContent,
                        child: Offstage(
                          offstage:
                              snapshot != null &&
                              !schoolPage &&
                              widget.snapshotBuilder != null,
                          child: buildWebView(
                            () => _PortalWebView(
                              key: ValueKey(portal.generation),
                              portal: portal,
                              generation: viewGeneration,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (showContent)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.cacheKey != null)
                              Padding(
                                padding: NiuLayout.page(
                                  context,
                                  top: NiuSpacing.xs,
                                  bottom: NiuSpacing.xs,
                                ),
                                child: NiuSyncStatus(
                                  updatedAt: stale
                                      ? cached.updatedAt
                                      : snapshotAt,
                                  refreshing: stale && !blocked,
                                  failed: stale && blocked,
                                  offline: stale && session.isOffline,
                                  onRetry: stale && error != null
                                      ? () => portal.start()
                                      : null,
                                ),
                              ),
                            Expanded(
                              child: widget.cacheFirst
                                  ? RefreshIndicator(
                                      onRefresh: portal.refresh,
                                      child: widget.snapshotBuilder!(
                                        context,
                                        shown,
                                      ),
                                    )
                                  : widget.snapshotBuilder!(context, shown),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (nativeCover)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: Center(
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (interactionRequired || eventLoginRequired)
                                  NiuEmpty(
                                    icon: NiuIcons.lock,
                                    tone: NiuTone.accent,
                                    title: '需要在學校網頁完成驗證',
                                    message: '開啟學校網頁完成登入或驗證後，資料會自動讀取。',
                                    action: FilledButton(
                                      onPressed: entry == null
                                          ? null
                                          : () => portal.showSchoolPage(true),
                                      child: const Text('開啟學校網頁'),
                                    ),
                                  )
                                else if (error == null) ...[
                                  const NiuLoading(message: '正在向學校系統讀取資料'),
                                  TextButton(
                                    onPressed: entry == null
                                        ? null
                                        : () => portal.showSchoolPage(true),
                                    child: const Text('開啟學校網頁'),
                                  ),
                                ] else
                                  NiuError(
                                    title: '無法取得資料',
                                    message: error,
                                    onRetry: () => portal.start(),
                                    secondaryAction: Wrap(
                                      alignment: WrapAlignment.center,
                                      children: [
                                        TextButton(
                                          onPressed: signIn,
                                          child: const Text('重新登入'),
                                        ),
                                        TextButton(
                                          onPressed: entry == null
                                              ? null
                                              : () =>
                                                    portal.showSchoolPage(true),
                                          child: const Text('開啟學校網頁'),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (entry == null &&
                      error == null &&
                      snapshot == null &&
                      !nativeCover)
                    const Center(child: NiuLoading(message: '正在連線')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildWebView(Widget Function() create) =>
      widget.webViewBuilder?.call(create) ?? create();

  Widget banner(Widget child) => Flexible(
    child: SingleChildScrollView(
      padding: NiuLayout.page(
        context,
        top: NiuSpacing.xs,
        bottom: NiuSpacing.md,
      ),
      child: child,
    ),
  );

  Future<void> signIn() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => LoginScreen(session: session)),
    );
    if (ok == true && mounted) portal.start();
  }
}

/// The school page itself, wired to a [PortalController].
class _PortalWebView extends StatelessWidget {
  const _PortalWebView({
    super.key,
    required this.portal,
    required this.generation,
  });
  final PortalController portal;

  /// The read this view belongs to; its events after a restart are ignored.
  final int generation;

  @override
  Widget build(BuildContext context) => InAppWebView(
    initialUrlRequest: URLRequest(
      url: WebUri('${portal.entry}'),
      headers: portal.reusedAcademicSession
          ? {'Referer': '${portal.page.from}'}
          : null,
    ),
    initialSettings: InAppWebViewSettings(
      javaScriptEnabled: true,
      sharedCookiesEnabled: true,
      useShouldOverrideUrlLoading: true,
      supportMultipleWindows: true,
      javaScriptCanOpenWindowsAutomatically: true,
      allowFileAccess: false,
    ),
    initialUserScripts: UnmodifiableListView([
      UserScript(
        source: academicNavigationWakeupScript,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: false,
      ),
    ]),
    onWebViewCreated: (web) {
      portal.attach(_InAppPortalWeb(web), generation);
      web.addJavaScriptHandler(
        handlerName: 'academicSnapshot',
        callback: (_) => portal.frameChanged(generation),
      );
    },
    onLoadStart: (web, _) => portal.loadStarted(_InAppPortalWeb(web)),
    onLoadStop: (web, url) async {
      if (url != null) {
        await portal.loaded(_InAppPortalWeb(web), Uri.parse('$url'));
      }
    },
    onCreateWindow: (web, action) async {
      final from = _InAppPortalWeb(web);
      if (from != portal.web || generation != portal.generation) return false;
      final uri = Uri.tryParse('${action.request.url ?? ''}');
      if (uri != null && PortalPolicy.academic.allows(uri)) {
        await from.open(uri);
      }
      return false;
    },
    shouldOverrideUrlLoading: (_, action) async {
      if (action.isForMainFrame == false) return NavigationActionPolicy.ALLOW;
      final uri = Uri.tryParse('${action.request.url ?? ''}');
      return uri != null &&
              ('$uri' == 'about:blank' || PortalPolicy.academic.allows(uri))
          ? NavigationActionPolicy.ALLOW
          : NavigationActionPolicy.CANCEL;
    },
    onReceivedError: (web, request, _) {
      if (request.isForMainFrame == true) {
        portal.loadFailed(_InAppPortalWeb(web));
      }
    },
    onReceivedHttpError: (web, request, response) async {
      if (request.isForMainFrame == true) {
        await portal.httpFailed(
          _InAppPortalWeb(web),
          response.statusCode,
          generation,
        );
      }
    },
  );
}

/// Equal when it is the same browser, so callbacks can be matched up.
class _InAppPortalWeb implements PortalWeb {
  const _InAppPortalWeb(this.web);
  final InAppWebViewController web;
  @override
  Future<Object?> run(String script) async =>
      web.evaluateJavascript(source: script);
  @override
  Future<void> open(Uri uri, {Uri? referer}) => web.loadUrl(
    urlRequest: URLRequest(
      url: WebUri('$uri'),
      headers: referer == null ? null : {'Referer': '$referer'},
    ),
  );
  @override
  Future<void> stop() => web.stopLoading();
  @override
  bool operator ==(Object other) =>
      other is _InAppPortalWeb && identical(other.web, web);
  @override
  int get hashCode => identityHashCode(web);
}
