import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  MobileScannerController? _controller;
  bool _scanned = false;
  bool _hasPermission = false;
  bool _checking = true;
  String? _errorMsg;
  final _manualCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initScanner();
  }

  Future<void> _initScanner() async {
    setState(() {
      _checking = true;
      _errorMsg = null;
    });

    final status = await Permission.camera.request();
    if (!mounted) return;

    if (status.isGranted) {
      _controller?.dispose();
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        facing: CameraFacing.back,
      );
      setState(() {
        _hasPermission = true;
        _checking = false;
      });
    } else {
      setState(() {
        _hasPermission = false;
        _checking = false;
        _errorMsg = status.isPermanentlyDenied
            ? 'Camera permission is permanently denied. Please enable Camera in App Settings.'
            : 'Camera permission is required to scan barcodes.';
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  void _submitManual() {
    final code = _manualCtrl.text.trim();
    if (code.isNotEmpty) {
      Navigator.pop(context, code);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Product Barcode'),
        backgroundColor: const Color(0xFF1B3B6F),
        foregroundColor: Colors.white,
        actions: [
          if (_hasPermission && _controller != null) ...[
            IconButton(
              icon: const Icon(Icons.flash_on),
              onPressed: () => _controller!.toggleTorch(),
              tooltip: 'Toggle Flash',
            ),
            IconButton(
              icon: const Icon(Icons.cameraswitch),
              onPressed: () => _controller!.switchCamera(),
              tooltip: 'Switch Camera',
            ),
          ],
        ],
      ),
      body: _checking
          ? const Center(child: CircularProgressIndicator())
          : !_hasPermission || _controller == null
              ? _buildPermissionFallback()
              : Stack(
                  children: [
                    MobileScanner(
                      controller: _controller!,
                      onDetect: (capture) {
                        if (_scanned) return;
                        final barcodes = capture.barcodes;
                        if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                          _scanned = true;
                          Navigator.pop(context, barcodes.first.rawValue);
                        }
                      },
                      errorBuilder: (context, error, child) {
                        return _buildErrorFallback(
                          'Camera Error (${error.errorCode.name}): ${error.errorDetails?.message ?? 'Unable to start camera'}',
                        );
                      },
                    ),
                    Center(
                      child: Container(
                        width: 260,
                        height: 160,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.greenAccent, width: 3),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 20,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _manualCtrl,
                                  decoration: const InputDecoration(
                                    hintText: 'Or type barcode / SKU manually...',
                                    border: InputBorder.none,
                                    isDense: true,
                                  ),
                                  onSubmitted: (_) => _submitManual(),
                                ),
                              ),
                              FilledButton(onPressed: _submitManual, child: const Text('Add')),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildPermissionFallback() {
    return _buildErrorFallback(_errorMsg ?? 'Camera permission required.');
  }

  Widget _buildErrorFallback(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_off, size: 64, color: Colors.redAccent),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: _initScanner,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry Camera'),
                ),
                OutlinedButton.icon(
                  onPressed: openAppSettings,
                  icon: const Icon(Icons.settings),
                  label: const Text('App Settings'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _manualCtrl,
              decoration: InputDecoration(
                labelText: 'Enter Barcode / SKU Manually',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(icon: const Icon(Icons.check), onPressed: _submitManual),
              ),
              onSubmitted: (_) => _submitManual(),
            ),
          ],
        ),
      ),
    );
  }
}
