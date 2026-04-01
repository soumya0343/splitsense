import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import '../../core/constants.dart';
import '../../providers/split_provider.dart';
import 'bill_preview_card.dart';
import 'scan_overlay.dart';

class SnapScreen extends ConsumerStatefulWidget {
  const SnapScreen({super.key});

  @override
  ConsumerState<SnapScreen> createState() => _SnapScreenState();
}

class _SnapScreenState extends ConsumerState<SnapScreen> {
  CameraController? _cameraController;
  List<CameraDescription> _cameras = [];
  bool _cameraReady = false;
  bool _isScanning = false;
  String? _scanError;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      _cameraController = CameraController(
        _cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await _cameraController!.initialize();
      if (mounted) setState(() => _cameraReady = true);
    } catch (_) {
      // Camera unavailable on simulator — handled gracefully
      if (mounted) setState(() => _cameraReady = false);
    }
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final splitAsync = ref.watch(splitProvider);

    return Scaffold(
      appBar: AppBar(
        title: splitAsync.when(
          data: (s) => Text(s.billItems.isEmpty ? 'Snap Bill' : s.restaurantName),
          loading: () => const Text('Scanning…'),
          error: (_, __) => const Text('Snap Bill'),
        ),
        actions: [
          splitAsync.when(
            data: (s) => s.billItems.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => ref.invalidate(splitProvider),
                    tooltip: 'Clear bill',
                  )
                : const SizedBox.shrink(),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
      body: splitAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _buildError(e.toString()),
        data: (state) => state.billItems.isEmpty
            ? _buildCameraView(state.isLoading)
            : BillPreviewCard(
                items: state.billItems,
                subtotal: state.subtotal,
                gstPercent: state.gstPercent,
                serviceChargePercent: state.serviceChargePercent,
                total: state.total,
                restaurantName: state.restaurantName,
                onRemove: (id) =>
                    ref.read(splitProvider.notifier).removeItem(id),
                onSplitTap: () {},
              ),
      ),
    );
  }

  Widget _buildCameraView(bool isLoading) {
    final cs = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_cameraReady && _cameraController != null)
          CameraPreview(_cameraController!)
        else
          Container(
            color: Colors.black87,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.camera_alt_outlined, size: 80, color: cs.primary),
                  const SizedBox(height: 12),
                  Text('Camera unavailable on simulator',
                      style: TextStyle(color: cs.onSurface)),
                  const SizedBox(height: 8),
                  Text('Tap below to use demo bill',
                      style: TextStyle(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ScanOverlay(isScanning: _isScanning),
        if (_scanError != null)
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Material(
              color: cs.errorContainer,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_scanError!,
                    style: TextStyle(color: cs.onErrorContainer)),
              ),
            ),
          ),
        Positioned(
          bottom: 40,
          left: 0,
          right: 0,
          child: Column(
            children: [
              if (isLoading)
                const CircularProgressIndicator(color: Colors.white)
              else ...[
                GestureDetector(
                  onTap: _captureAndScan,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      color: Colors.white24,
                    ),
                    child:
                        const Icon(Icons.camera, color: Colors.white, size: 36),
                  ),
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: _useDemoBill,
                  child: const Text('Use demo bill',
                      style: TextStyle(color: Colors.white70)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _captureAndScan() async {
    setState(() {
      _isScanning = true;
      _scanError = null;
    });

    try {
      String imageBase64;

      if (_cameraReady && _cameraController != null) {
        final file = await _cameraController!.takePicture();
        imageBase64 = await _compressAndEncode(file.path);
      } else {
        // Simulator: use a placeholder (OCR will still run)
        _useDemoBill();
        return;
      }

      await ref.read(splitProvider.notifier).parseBillImage(imageBase64);
    } catch (e) {
      setState(() => _scanError = 'Scan failed: ${e.toString().split(':').last.trim()}');
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<String> _compressAndEncode(String path) async {
    final bytes = await File(path).readAsBytes();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw Exception('Could not decode image');

    final compressed = img.encodeJpg(decoded, quality: AppConstants.imageJpegQuality);
    if (compressed.length > AppConstants.imageMaxSizeBytes) {
      // Downsample further
      final scale = AppConstants.imageMaxSizeBytes / compressed.length;
      final w = (decoded.width * scale).round();
      final h = (decoded.height * scale).round();
      final resized = img.copyResize(decoded, width: w, height: h);
      return base64Encode(img.encodeJpg(resized, quality: 75));
    }
    return base64Encode(compressed);
  }

  void _useDemoBill() {
    // Re-initialise provider with seed data (already done in build())
    ref.invalidate(splitProvider);
  }

  Widget _buildError(String message) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: cs.error),
            const SizedBox(height: 16),
            Text(message,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.error)),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => ref.invalidate(splitProvider),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
