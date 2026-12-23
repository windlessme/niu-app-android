export 'registration_scripts.dart';

class RegistrationData {
  RegistrationData.fromJson(Map<String, dynamic> json)
    : student = json['student']?.toString().trim() ?? '',
      printable = json['printable'] == true,
      rows = (json['rows'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  final String student;
  final bool printable;
  final List<Map<String, dynamic>> rows;

  bool belongsTo(String? account) =>
      account != null &&
      student.isNotEmpty &&
      student.toLowerCase() == account.trim().toLowerCase() &&
      rows.isNotEmpty &&
      rows.every(
        (r) =>
            r['學號']?.toString().trim().toLowerCase() == student.toLowerCase(),
      );

  static String display(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text.toLowerCase() == 'null' ? '-' : text;
  }
}

// Verified ENR5020_01 DOM: #DataGrid and its actual TH labels.
// PAY1..PAY5 occur only in columnCodeAry1 on the inspected student page;
// that array describes a different grid layout and is NOT row data.
// Since 2026-12 the page lists only the signed-in student, without the
// #Q_STNO query field or the GoToPrint button; printing moved to the
// menu's 列印在學證明 (see CertificateService).
