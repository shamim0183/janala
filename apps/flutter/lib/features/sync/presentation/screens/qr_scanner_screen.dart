/// Upright live-camera QR code scanner powered by `mobile_scanner: ^7.5.0`.
library;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../ui/app.dart';

class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final MobileScannerController _ctrl = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
    autoZoom: true,
  );
  bool _handled = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final b in capture.barcodes) {
      final raw = b.rawValue?.trim();
      if (raw != null && raw.isNotEmpty) {
        _handled = true;
        Navigator.of(context).pop(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Text(t('Scan QR Code', 'QR কোড স্ক্যান করুন')),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _ctrl,
            builder: (_, st, __) {
              final on = st.torchState == TorchState.on;
              return IconButton(
                tooltip: t('Flashlight', 'ফ্ল্যাশলাইট'),
                icon: Icon(on ? Icons.flash_on_rounded : Icons.flash_off_rounded, color: on ? amber : Colors.white),
                onPressed: st.torchState == TorchState.unavailable ? null : _ctrl.toggleTorch,
              );
            },
          ),
          IconButton(
            tooltip: t('Switch camera', 'ক্যামেরা পরিবর্তন'),
            icon: const Icon(Icons.cameraswitch_rounded),
            onPressed: _ctrl.switchCamera,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _ctrl,
            onDetect: _onDetect,
            errorBuilder: (_, err, ) => Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.videocam_off_rounded, color: amber, size: 52),
                  const SizedBox(height: 14),
                  Text(
                    t(
                      'Camera unavailable (${err.errorCode.name}). Please allow camera permission or use the 4-digit Pair Code.',
                      'ক্যামেরা চালু করা যায়নি। ক্যামেরা পারমিশন দিন অথবা ৪ ডিজিটের পেয়ার কোড ব্যবহার করুন।',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                  ),
                ]),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: accent, width: 3),
                  boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.28), blurRadius: 24)],
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 42,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Colors.white12),
                ),
                child: Text(
                  t('Point camera at the QR code on PC or TV', 'PC বা TV-র QR কোডের দিকে ক্যামেরা ধরুন'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
