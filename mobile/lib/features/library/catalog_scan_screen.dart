import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../shared/shared.dart';
import 'catalog_client.dart';

/// What a barcode on a book is searched by: the publisher's ISBN, or the
/// number on the library's own label. Null for any other code, such as a
/// price or magazine barcode.
({CatalogField field, String code})? bookBarcode(String? raw) {
  final code = (raw ?? '').replaceAll(RegExp(r'[\s*-]'), '');
  if (RegExp(r'^97[89]\d{10}$').hasMatch(code)) {
    var sum = 0;
    for (var i = 0; i < 13; i++) {
      sum += int.parse(code[i]) * (i.isOdd ? 3 : 1);
    }
    return sum % 10 == 0 ? (field: CatalogField.isbn, code: code) : null;
  }
  // The library's labels carry ten digits, e.g. 0000170945.
  if (RegExp(r'^\d{10}$').hasMatch(code)) {
    return (field: CatalogField.barcode, code: code);
  }
  return null;
}

/// Reads the barcode of a book, from the camera or a photo.
class CatalogScanScreen extends StatefulWidget {
  const CatalogScanScreen({super.key});
  @override
  State<CatalogScanScreen> createState() => _CatalogScanScreenState();
}

class _CatalogScanScreenState extends State<CatalogScanScreen> {
  static const formats = [
    BarcodeFormat.ean13,
    BarcodeFormat.code39,
    BarcodeFormat.code128,
    BarcodeFormat.codabar,
    BarcodeFormat.itf14,
    BarcodeFormat.itf2of5,
  ];
  final controller = MobileScannerController(formats: formats);
  bool done = false, readingPhoto = false;
  String? message;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  /// Pops with the first book barcode in [codes].
  bool accept(Iterable<Barcode> codes) {
    if (done) return true;
    for (final code in codes) {
      if (bookBarcode(code.rawValue) case final found?) {
        done = true;
        Navigator.of(context).pop(found);
        return true;
      }
    }
    return false;
  }

  static const _notABook = '這不是書本的條碼，請對準 ISBN 或圖書館貼的條碼';

  void onDetect(BarcodeCapture capture) {
    if (!accept(capture.barcodes) && message != _notABook) {
      setState(() => message = _notABook);
    }
  }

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
        formats: formats,
      );
      if (!mounted) return;
      final codes = capture?.barcodes ?? const <Barcode>[];
      if (accept(codes)) return;
      setState(() => message = codes.isEmpty ? '照片裡找不到條碼' : _notABook);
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
      title: const Text('掃描書本條碼'),
      actions: [
        ValueListenableBuilder<MobileScannerState>(
          valueListenable: controller,
          builder: (context, state, _) {
            if (state.torchState == TorchState.unavailable) {
              return const SizedBox.shrink();
            }
            final on = state.torchState == TorchState.on;
            return IconButton(
              tooltip: on ? '關閉手電筒' : '開啟手電筒',
              onPressed: controller.toggleTorch,
              icon: Icon(
                on ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
              ),
            );
          },
        ),
      ],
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
                    message ?? '對準封底的 ISBN，或圖書館貼的條碼',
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
