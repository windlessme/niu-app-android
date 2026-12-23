import 'package:flutter/services.dart';

import '../../core/network/school_clients.dart';
import 'library_repository.dart';
import '../../core/session/campus_session.dart';

class DemoLibraryRepository extends LibraryRepository {
  DemoLibraryRepository() : super(schoolClient('https://sso.niu.edu.tw'));

  @override
  Future<Uint8List> image(String account, LibraryCodeKind kind) async {
    final data = await rootBundle.load(
      kind == LibraryCodeKind.entrance
          ? 'assets/demo/qr_entrance.png'
          : 'assets/demo/qr_borrow.png',
    );
    return data.buffer.asUint8List();
  }
}

/// The library code repository for [session]: sample codes in the review
/// demo, the school's SSO library API otherwise.
LibraryRepository libraryRepositoryFor(CampusSession session) => session.isDemo
    ? DemoLibraryRepository()
    : LibraryRepository(
        schoolClient('https://sso.niu.edu.tw'),
        token: session.ssoTokenFor,
        ticket: session.sso.qrCodeTicket,
        onRejected: session.rejectSsoToken,
      );
