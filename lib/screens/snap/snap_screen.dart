import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import '../../core/constants.dart';
import '../../providers/split_provider.dart';
import 'bill_preview_card.dart';

class SnapScreen extends ConsumerStatefulWidget {
  const SnapScreen({super.key});

  @override
  ConsumerState<SnapScreen> createState() => _SnapScreenState();
}

class _SnapScreenState extends ConsumerState<SnapScreen> {
  CameraController? _cameraController;
  bool _cameraReady = false;
  bool _isScanning = false;
  String? _scanError;

  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return;
      _cameraController = CameraController(
        cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await _cameraController!.initialize();
      if (mounted) setState(() => _cameraReady = true);
    } catch (_) {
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
          data: (s) =>
              Text(s.billItems.isEmpty ? 'Snap Bill' : s.restaurantName),
          loading: () => const Text('Scanning…'),
          error: (_, __) => const Text('Snap Bill'),
        ),
        actions: [
          splitAsync.when(
            data: (s) => s.billItems.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => ref.invalidate(splitProvider),
                    tooltip: 'Scan new bill',
                  )
                : const SizedBox.shrink(),
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
        ],
      ),
      body: splitAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _buildError(e.toString().replaceFirst('Exception: ', '')),
        data: (state) {
          if (state.isLoading) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Reading your bill…'),
                ],
              ),
            );
          }
          return state.billItems.isEmpty
              ? _buildUploadView()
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
                );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Upload view — shown when no bill is loaded
  // ---------------------------------------------------------------------------

  Widget _buildUploadView() {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 32),
            Icon(Icons.receipt_long, size: 80, color: cs.primary),
            const SizedBox(height: 16),
            Text(
              'Add a bill to split',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Take a photo or upload from your gallery',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 40),

            // Camera option
            if (_cameraReady) ...[
              _buildUploadOption(
                icon: Icons.camera_alt,
                label: 'Take a photo',
                subtitle: 'Point at any restaurant bill',
                onTap: _captureFromCamera,
                cs: cs,
                filled: true,
              ),
              const SizedBox(height: 12),
            ],

            // Gallery option
            _buildUploadOption(
              icon: Icons.photo_library,
              label: 'Upload from gallery',
              subtitle: 'Pick a bill photo or screenshot',
              onTap: _pickFromGallery,
              cs: cs,
              filled: _cameraReady ? false : true,
            ),

            if (_scanError != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cs.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: cs.error, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _scanError!,
                        style: TextStyle(color: cs.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 16),

            // Demo bill
            TextButton.icon(
              onPressed: () => ref.read(splitProvider.notifier).loadSeedBill(),
              icon: Icon(Icons.science_outlined, color: cs.onSurfaceVariant),
              label: Text(
                'Use demo bill (Goa Trip)',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUploadOption({
    required IconData icon,
    required String label,
    required String subtitle,
    required VoidCallback onTap,
    required ColorScheme cs,
    required bool filled,
  }) {
    if (filled) {
      return FilledButton.icon(
        onPressed: _isScanning ? null : onTap,
        icon: _isScanning
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(icon),
        label: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        style: FilledButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: _isScanning ? null : onTap,
      icon: Icon(icon),
      label: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.normal,
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Camera capture
  // ---------------------------------------------------------------------------

  Future<void> _captureFromCamera() async {
    dev.log('[SnapScreen] captureFromCamera started', name: 'SnapScreen');
    setState(() { _isScanning = true; _scanError = null; });
    try {
      final file = await _cameraController!.takePicture();
      dev.log('[SnapScreen] photo captured: ${file.path}', name: 'SnapScreen');
      final base64 = await _compressAndEncode(file.path);
      await ref.read(splitProvider.notifier).parseBillImage(base64);
    } catch (e, st) {
      dev.log('[SnapScreen] captureFromCamera ERROR: $e',
          name: 'SnapScreen', level: 1000, error: e, stackTrace: st);
      setState(() => _scanError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Gallery picker
  // ---------------------------------------------------------------------------

  Future<void> _pickFromGallery() async {
    dev.log('[SnapScreen] pickFromGallery started', name: 'SnapScreen');
    setState(() { _isScanning = true; _scanError = null; });
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
      if (picked == null) {
        dev.log('[SnapScreen] gallery picker cancelled by user', name: 'SnapScreen');
        setState(() => _isScanning = false);
        return;
      }
      dev.log('[SnapScreen] image picked: ${picked.path}', name: 'SnapScreen');
      final base64 = await _compressAndEncode(picked.path);
      await ref.read(splitProvider.notifier).parseBillImage(base64);
    } catch (e, st) {
      dev.log('[SnapScreen] pickFromGallery ERROR: $e',
          name: 'SnapScreen', level: 1000, error: e, stackTrace: st);
      setState(() => _scanError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Image compression
  // ---------------------------------------------------------------------------

  Future<String> _compressAndEncode(String path) async {
    final file = File(path);
    if (!await file.exists()) throw Exception('Image file not found: $path');
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw Exception('Image file is empty');
    dev.log('[SnapScreen] raw image size: ${bytes.length} bytes', name: 'SnapScreen');

    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw Exception('Could not decode image');

    final compressed = img.encodeJpg(decoded, quality: AppConstants.imageJpegQuality);
    dev.log('[SnapScreen] compressed size: ${compressed.length} bytes '
        '(limit=${AppConstants.imageMaxSizeBytes})', name: 'SnapScreen');

    if (compressed.length > AppConstants.imageMaxSizeBytes) {
      final scale = AppConstants.imageMaxSizeBytes / compressed.length;
      final resized = img.copyResize(decoded,
          width: (decoded.width * scale).round(),
          height: (decoded.height * scale).round());
      final recompressed = img.encodeJpg(resized, quality: 75);
      dev.log('[SnapScreen] downsampled to ${recompressed.length} bytes', name: 'SnapScreen');
      return base64Encode(recompressed);
    }
    return base64Encode(compressed);
  }

  // ---------------------------------------------------------------------------
  // Error state
  // ---------------------------------------------------------------------------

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
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.error),
            ),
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
