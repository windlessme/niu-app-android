import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../shared/shared.dart';
import 'planner_data.dart';

/// Reads a classmate's plan QR code and hands back its term and courses.
class PlannerScanScreen extends StatefulWidget {
  const PlannerScanScreen({super.key});
  @override
  State<PlannerScanScreen> createState() => _PlannerScanScreenState();
}

class _PlannerScanScreenState extends State<PlannerScanScreen> {
  final controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool done = false;
  String? message;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void onDetect(BarcodeCapture capture) {
    if (done) return;
    for (final code in capture.barcodes) {
      final uri = Uri.tryParse(code.rawValue ?? '');
      final plan = uri == null ? null : parsePlannerLink(uri);
      if (plan != null) {
        done = true;
        Navigator.of(context).pop(plan);
        return;
      }
    }
    if (message == null) setState(() => message = '這不是 NIU-Life 的試排 QR Code');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    extendBodyBehindAppBar: true,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      systemOverlayStyle: NiuTheme.overlay(Brightness.dark, Colors.transparent),
      automaticallyImplyLeading: false,
      leading: const NiuBackButton(),
      title: const Text('掃描試排'),
    ),
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: controller,
          fit: BoxFit.cover,
          onDetect: onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(NiuSpacing.xxl),
              child: Text(
                error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? '需要相機權限。請到系統設定允許 NIU-Life 使用相機。'
                    : '相機啟動失敗',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(NiuSpacing.xl),
            child: Text(
              message ?? '對準同學的試排 QR Code',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: Colors.white),
            ),
          ),
        ),
      ],
    ),
  );
}
