import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../sync/household_code.dart';

/// Scanning needs a phone camera.
bool get canScanHouseholdCode =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Shows [code] as a QR code for the other phone to scan.
Future<void> showHouseholdCodeQr(BuildContext context, String code) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Scan to join'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'When they first open Remember You, they tap Scan their '
              'household code. Already using it? Settings → Personal mode → '
              'Open household → Scan a household code.',
            ),
            const SizedBox(height: 16),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: SizedBox.square(
                dimension: 240,
                child: QrImageView(
                  key: const ValueKey('household-qr'),
                  data: code,
                  backgroundColor: Colors.white,
                  semanticsLabel: 'Household code QR',
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Only show this to people in your household. Anyone who scans '
              'it can see and change your shared plans.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );

/// Opens the camera and returns the first household code it reads, or null
/// if the person goes back.
Future<String?> scanHouseholdCode(BuildContext context) =>
    Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const _HouseholdCodeScanner(),
      ),
    );

class _HouseholdCodeScanner extends StatefulWidget {
  const _HouseholdCodeScanner();

  @override
  State<_HouseholdCodeScanner> createState() => _HouseholdCodeScannerState();
}

class _HouseholdCodeScannerState extends State<_HouseholdCodeScanner> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;
  bool _wrongCode = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _detected(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value == null) continue;
      if (decodeHouseholdCode(value) != null) {
        _done = true;
        Navigator.pop(context, value);
        return;
      }
      if (!_wrongCode && mounted) setState(() => _wrongCode = true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      title: const Text('Scan a household code'),
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
    ),
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _controller,
          onDetect: _detected,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Remember You needs the camera to scan the code. Allow '
                          'camera access in your phone’s settings, or go back '
                          'and paste the code instead.'
                    : 'The camera couldn’t start. Go back and paste the code '
                          'instead.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 48,
          child: Text(
            _wrongCode
                ? 'That QR code isn’t a household code. Open Invite a '
                      'household member on the other phone and tap Show QR '
                      'code.'
                : 'Point the camera at the QR code on the other phone.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 16),
          ),
        ),
      ],
    ),
  );
}
