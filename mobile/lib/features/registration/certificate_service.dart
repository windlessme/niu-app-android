import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import '../../core/network/school_download.dart';
import '../../core/session/campus_session.dart';
import 'registration_data.dart';
import '../../core/demo/demo_documents.dart';

bool isCertificatePdf(int? status, String? contentType, List<int> bytes) =>
    status == 200 &&
    contentType?.split(';').first.trim().toLowerCase() == 'application/pdf' &&
    bytes.length >= 5 &&
    bytes.length <= 20 * 1024 * 1024 &&
    bytes[0] == 37 &&
    bytes[1] == 80 &&
    bytes[2] == 68 &&
    bytes[3] == 70 &&
    bytes[4] == 45;

class CertificateService {
  CertificateService(this.session, {Dio? client})
    : client =
          client ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 40),
              followRedirects: false,
              responseType: ResponseType.bytes,
            ),
          ) {
    session.registerCleanup(clear);
  }

  final CampusSession session;
  final Dio client;
  static const channel = MethodChannel('niulife/registration');
  CancelToken? _request;
  bool _disposed = false;

  Future<bool> open(RegistrationData data, {required bool save}) async {
    final epoch = session.coordinator.epoch;
    final owner = session.account;
    void check() {
      session.coordinator.requireCurrent(epoch);
      if (_disposed ||
          !session.isSignedIn ||
          session.account != owner ||
          !data.belongsTo(owner) ||
          !data.printable) {
        throw StateError('無法確認目前登入身分或列印資格');
      }
    }

    check();
    if (session.isDemo) {
      final result = await channel.invokeMethod<bool>(
        save ? 'savePdf' : 'viewPdf',
        {'bytes': demoPdf('Enrollment certificate')},
      );
      check();
      return result ?? false;
    }
    _request?.cancel();
    final token = CancelToken();
    _request = token;
    final response = await download(
      client,
      await session.academicEntry(),
      token: token,
      check: check,
    );
    check();
    final bytes = response.data ?? const <int>[];
    if (!isCertificatePdf(
      response.statusCode,
      response.headers.value('content-type'),
      bytes,
    )) {
      throw StateError('校方未回傳有效的 PDF');
    }
    final result = await channel.invokeMethod<bool>(
      save ? 'savePdf' : 'viewPdf',
      {'bytes': Uint8List.fromList(bytes)},
    );
    check();
    return result ?? false;
  }

  /// The menu's 列印在學證明: the school encrypts the target, the same for
  /// every student. It answers with a one-time ccsys SSO link.
  static final menuRedirect = Uri.parse(
    'https://acade.niu.edu.tw/NIU/MenuRedirect.aspx?url=7IKSdWb1hdMFsJ2aLrgQDK3IEVveZFCSYf%2fuA7j7%2bZCmsoWmYp85PtR%2bMKTs7JXYbDCB5aMZyri04%2bt1CbpEqq%2b2x4YOQRKD',
  );
  static final _ssoLink = RegExp(
    r'''https://ccsys\.niu\.edu\.tw/MvcTeam/AcadeExport/StudyProvedSso\?GUID=[^'"\s<>]+''',
  );

  /// Since 2026-12 ccsys serves the certificate only to its own session,
  /// opened from that link: sign in to acade, open the menu entry, follow
  /// the link. Cookies stay with this one download and their own host.
  static Future<Response<List<int>>> download(
    Dio client,
    Uri academicEntry, {
    CancelToken? token,
    void Function()? check,
  }) async {
    final get = SchoolDownload(client, token: token, check: check).get;
    await get(academicEntry);
    final menu = await get(menuRedirect);
    final link = _ssoLink.firstMatch(
      utf8.decode(menu.data ?? const [], allowMalformed: true),
    );
    if (link == null) throw StateError('校方未提供在學證明連結');
    return get(Uri.parse(link.group(0)!));
  }

  Future<void> clear() async {
    _request?.cancel();
    await channel.invokeMethod<void>('clear');
  }

  Future<void> dispose() async {
    _disposed = true;
    session.unregisterCleanup(clear);
    client.close(force: true);
    try {
      await clear();
    } catch (_) {}
  }
}
