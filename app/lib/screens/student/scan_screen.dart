import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../services/api_service.dart';
import '../../services/location_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// Scans the session QR (Google ML Kit barcode scanning via mobile_scanner on
/// Android), reads GPS, and asks our API to verify and record attendance.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _busy = false;
  String _status = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy) return;
    final raw = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (raw == null) return;
    if (!raw.contains('"app":"checktick"')) {
      showSnack(context, 'That is not a Check&Tick attendance QR code.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Getting your location…';
    });
    await _controller.stop();
    try {
      final pos = await LocationService.current();
      setState(() => _status = 'Verifying with server…');
      final res = await ApiService.verifyAttendance(qrData: raw, lat: pos.latitude, lng: pos.longitude);
      if (!mounted) return;
      await _showResult(
        success: true,
        title: 'You are marked present',
        message: '${res['className'] ?? ''}\n${formatMs(DateTime.now().millisecondsSinceEpoch)}\n'
            '${(res['distance'] as num).toStringAsFixed(0)} m from the classroom',
      );
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (!mounted) return;
      final done = e.code == 'already_marked';
      await _showResult(success: done, title: _titleFor(e.code), message: e.message);
      if (!mounted) return;
      if (done) {
        Navigator.pop(context);
      } else {
        _resume();
      }
    } catch (e) {
      if (!mounted) return;
      await _showResult(success: false, title: 'Could not check in', message: errorText(e));
      if (mounted) _resume();
    }
  }

  String _titleFor(String code) => switch (code) {
        'already_marked' => 'Already checked in',
        'expired' => 'QR code expired',
        'out_of_range' => 'Too far from class',
        'not_enrolled' => 'Not in this class',
        'invalid_qr' => 'Invalid QR code',
        _ => 'Could not check in',
      };

  void _resume() {
    setState(() {
      _busy = false;
      _status = '';
    });
    _controller.start();
  }

  Future<void> _showResult({required bool success, required String title, required String message}) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(success ? Icons.check_circle : Icons.error,
            size: 56, color: success ? Colors.green.shade700 : Colors.red.shade700),
        title: Text(title),
        content: Text(message, textAlign: TextAlign.center),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(success ? 'Done' : 'Try again')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Scan attendance QR'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Torch',
            onPressed: () => _controller.toggleTorch(),
            icon: const Icon(Icons.flashlight_on_outlined),
          ),
        ],
      ),
      body: Stack(fit: StackFit.expand, children: [
        MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Camera unavailable: ${error.errorDetails?.message ?? error.errorCode.name}',
                  style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
            ),
          ),
        ),
        // Viewfinder frame.
        Center(
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.gold, width: 3),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 48,
          child: Text(
            'Point the camera at the QR code on your lecturer\'s screen.\nYour location is checked when you scan.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
        ),
        if (_busy)
          Container(
            color: Colors.black54,
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(color: Colors.white),
                const SizedBox(height: 16),
                Text(_status, style: const TextStyle(color: Colors.white, fontSize: 16)),
              ]),
            ),
          ),
      ]),
    );
  }
}
