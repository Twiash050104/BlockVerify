import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../theme/app_theme.dart';
import '../../utils/qr_fingerprint.dart';
import 'shipment_details_screen.dart';

/// Scans a shipment's QR code (see ShipmentQrCode) — the "physical shipment
/// → digital record" link (product feature #1).
///
/// By default it opens the full (authenticated) shipment details screen.
/// Pass [onScanned] to redirect the scanned ID elsewhere instead — used by
/// the public, no-login verification flow. [payload] is non-null when the
/// scanned code was a fingerprinted BlockVerify QR (see QrFingerprint); it's
/// null for a legacy bare-ID code, in which case no mismatch check can run.
class ScanShipmentScreen extends StatefulWidget {
  const ScanShipmentScreen({super.key, this.onScanned});

  final void Function(BuildContext context, String shipmentId, QrPayload? payload)? onScanned;

  @override
  State<ScanShipmentScreen> createState() => _ScanShipmentScreenState();
}

class _ScanShipmentScreenState extends State<ScanShipmentScreen> with SingleTickerProviderStateMixin {
  final _controller = MobileScannerController();
  late final AnimationController _sweepController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..repeat(reverse: true);
  bool _handled = false;

  @override
  void dispose() {
    _controller.dispose();
    _sweepController.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final value = capture.barcodes.firstOrNull?.rawValue;
    if (value == null || value.trim().isEmpty) return;

    // Setting state removes MobileScanner from the tree on the next frame
    // (see build()), which tears down its camera platform view through
    // Flutter's normal element lifecycle. This is deliberate: the camera
    // can call onDetect several times per second while a code is in view,
    // and simply guarding navigation with a boolean still left the
    // platform view alive and able to fire again during the navigation
    // transition. Unmounting it outright closes that window entirely.
    setState(() => _handled = true);

    final raw = value.trim();
    final payload = QrFingerprint.decode(raw);
    final id = payload?.shipmentId ?? raw;

    if (widget.onScanned != null) {
      widget.onScanned!(context, id, payload);
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => ShipmentDetailsScreen(shipmentId: id, scannedPayload: payload)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Shipment QR'),
        actions: [
          if (!_handled)
            IconButton(
              icon: const Icon(Icons.flash_on),
              tooltip: 'Toggle flash',
              onPressed: () => _controller.toggleTorch(),
            ),
        ],
      ),
      body: _handled
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                MobileScanner(controller: _controller, onDetect: _onDetect),
                Center(
                  child: Container(
                    width: 240,
                    height: 240,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.primaryBlue, width: 3),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: AnimatedBuilder(
                      animation: _sweepController,
                      builder: (context, _) => Align(
                        alignment: Alignment(0, -1 + 2 * _sweepController.value),
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primaryBlue.withValues(alpha: 0),
                                AppColors.primaryBlue,
                                AppColors.primaryBlue.withValues(alpha: 0),
                              ],
                            ),
                            boxShadow: [
                              BoxShadow(color: AppColors.primaryBlue.withValues(alpha: 0.6), blurRadius: 6),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 32,
                  left: 24,
                  right: 24,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Point the camera at a BlockVerify shipment QR code',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
