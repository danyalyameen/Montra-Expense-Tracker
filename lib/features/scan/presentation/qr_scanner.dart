import 'dart:async';

import 'package:expense_tracker/core/design_system/components/glass_controls.dart';
import 'package:expense_tracker/core/design_system/feedback/app_haptics.dart';
import 'package:expense_tracker/core/design_system/icons/app_icons.dart';
import 'package:expense_tracker/core/design_system/theme/app_theme.dart';
import 'package:expense_tracker/core/design_system/tokens/app_spacing.dart';
import 'package:expense_tracker/features/scan/domain/qr_payment.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Opens the camera to read one QR code. Injected so tests can fake it.
abstract interface class QrScanner {
  /// The decoded result, or null if the user closed the scanner.
  Future<ScanResult?> scan(BuildContext context, {required String hint});
}

final class CameraQrScanner implements QrScanner {
  const CameraQrScanner();

  @override
  Future<ScanResult?> scan(BuildContext context, {required String hint}) async {
    final raw = await Navigator.of(context, rootNavigator: true).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _ScannerPage(hint: hint),
      ),
    );
    return raw == null ? null : QrPayment.parse(raw);
  }
}

/// Reads [QrScanner] from the tree; `null` result means cancelled.
Future<ScanResult?> scanQr(BuildContext context, {required String hint}) =>
    context.read<QrScanner>().scan(context, hint: hint);

class _ScannerPage extends StatefulWidget {
  const _ScannerPage({required this.hint});
  final String hint;

  @override
  State<_ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<_ScannerPage> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (_done) return;
              final value = capture.barcodes
                  .map((b) => b.rawValue)
                  .whereType<String>()
                  .firstOrNull;
              if (value == null) return;
              _done = true;
              unawaited(AppHaptics.success());
              Navigator.of(context).pop(value);
            },
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  'The camera is not available. Allow camera access for '
                  'Tilly in your phone settings.',
                  textAlign: TextAlign.center,
                  style: styles.body.copyWith(color: const Color(0xFFFFFFFF)),
                ),
              ),
            ),
          ),
          // A frame to aim with.
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFFFFFFF), width: 3),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.topLeft,
                    child: GlassIconButton(
                      icon: AppIcons.close,
                      semanticLabel: 'Close scanner',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    widget.hint,
                    textAlign: TextAlign.center,
                    style: styles.callout.copyWith(
                      color: const Color(0xFFFFFFFF),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
