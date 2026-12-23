import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../shared/shared.dart';
import 'planner_data.dart';

/// Reads a classmate's plan QR code, from the camera or a photo (a
/// screenshot someone sent), and hands back its term and courses.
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
  bool readingPhoto = false;
  String? message;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  /// The plan in [codes], if one is a plan link; pops with it.
  bool accept(Iterable<Barcode> codes) {
    if (done) return true;
    for (final code in codes) {
      final uri = Uri.tryParse(code.rawValue ?? '');
      final plan = uri == null ? null : parsePlannerLink(uri);
      if (plan != null) {
        done = true;
        Navigator.of(context).pop(plan);
        return true;
      }
    }
    return false;
  }

  void onDetect(BarcodeCapture capture) {
    if (accept(capture.barcodes)) return;
    if (message == null) setState(() => message = '這不是 NIU-Life 的試排 QR Code');
  }

  /// A QR code in a photo: the screenshot a classmate shared.
  Future<void> pickPhoto() async {
    if (readingPhoto) return;
    setState(() => readingPhoto = true);
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: '照片',
            extensions: ['jpg', 'jpeg', 'png', 'webp', 'heic'],
            mimeTypes: ['image/*'],
          ),
        ],
      );
      if (file == null || !mounted) return;
      final capture = await controller.analyzeImage(
        file.path,
        formats: const [BarcodeFormat.qrCode],
      );
      if (!mounted) return;
      final codes = capture?.barcodes ?? const <Barcode>[];
      if (accept(codes)) return;
      setState(
        () => message = codes.isEmpty
            ? '照片裡找不到 QR Code'
            : '這不是 NIU-Life 的試排 QR Code',
      );
    } catch (_) {
      if (mounted) setState(() => message = '讀不到這張照片，請換一張試試');
    } finally {
      if (mounted) setState(() => readingPhoto = false);
    }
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
                    ? '需要相機權限。請到系統設定允許 NIU-Life 使用相機，或改用「從照片選取」。'
                    : '相機啟動失敗，可以改用「從照片選取」。',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(NiuSpacing.xl),
            child: Column(
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message ?? '對準同學的試排 QR Code',
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(color: Colors.white),
                  ),
                ),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: readingPhoto ? null : pickPhoto,
                  icon: readingPhoto
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_library_rounded),
                  label: const Text('從照片選取'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
