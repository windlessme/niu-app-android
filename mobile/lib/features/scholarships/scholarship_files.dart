import 'dart:typed_data';

import '../../core/demo/demo_documents.dart';
import '../../core/network/http_client.dart';
import '../../core/network/school_download.dart';
import '../../core/session/campus_session.dart';
import '../registration/certificate_service.dart';

/// A file attached to a scholarship on acade, which needs the student's
/// school sign-in: bridged through SSO, checked to be a PDF. The demo gets a
/// sample PDF and never contacts the school.
Future<Uint8List> fetchScholarshipFile(
  CampusSession session,
  Uri uri, {
  required String label,
}) async {
  final epoch = session.coordinator.epoch;
  void check() => session.coordinator.requireCurrent(epoch);
  if (session.isDemo) return demoPdf(label);
  final client = niuHttp(HttpProfile.download, followRedirects: true);
  try {
    final download = SchoolDownload(client, check: check);
    await download.get(await session.academicEntry());
    final response = await download.get(uri);
    final data = response.data ?? const <int>[];
    if (!isCertificatePdf(
      response.statusCode,
      response.headers.value('content-type'),
      data,
    )) {
      throw StateError('不是 PDF');
    }
    check();
    return Uint8List.fromList(data);
  } finally {
    client.close(force: true);
  }
}
