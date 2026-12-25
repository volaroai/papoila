import 'package:flutter/widgets.dart';
import 'package:qr_code_scanner_plus/qr_code_scanner_plus.dart';

/// The camera behind the scan screen. It reads codes on the phone itself, with
/// nothing from Google, so phones without its services can scan too.
Widget cameraViewfinder(
  BuildContext context, {
  required ValueChanged<String> onCode,
  required VoidCallback onRefused,
}) => QRView(
  key: const ValueKey('viewfinder'),
  formatsAllowed: const [BarcodeFormat.qrcode],
  onQRViewCreated: (controller) => controller.scannedDataStream.listen((scan) {
    if (scan.code case final code?) onCode(code);
  }),
  onPermissionSet: (_, allowed) {
    if (!allowed) onRefused();
  },
);
