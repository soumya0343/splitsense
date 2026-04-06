import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../core/constants.dart';
import '../../core/seed_data.dart';
import '../../models/group.dart';
import '../../providers/group_provider.dart';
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

  /// Clears both the split state AND the group chat/bills, then returns to
  /// the upload view. Called when the user taps "Scan new bill" (X button).
  Future<void> _startFreshBill() async {
    // Only clear if no finalized bills (same guard as parseBillImage)
    final group = ref.read(groupProvider).valueOrNull;
    final hasFinalizedBills = group?.bills.any((b) => b.isFinalized) ?? false;
    if (!hasFinalizedBills) {
      await ref.read(groupProvider.notifier).clearForNewBill();
    }
    ref.invalidate(splitProvider);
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
                    onPressed: _startFreshBill,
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
        error: (e, _) =>
            _buildError(e.toString().replaceFirst('Exception: ', '')),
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
                  taxLines: state.taxLines,
                  subtotal: state.subtotal,
                  gstPercent: state.gstPercent,
                  serviceChargePercent: state.serviceChargePercent,
                  vatPercent: state.vatPercent,
                  total: state.total,
                  restaurantName: state.restaurantName,
                  onRemove: (id) =>
                      ref.read(splitProvider.notifier).removeItem(id),
                  onSplitTap: () => _showSplitSheet(state),
                  onUploadMore: () =>
                      ref.read(splitProvider.notifier).resetForNewBill(),
                  onTotalEdit: (newTotal) =>
                      ref.read(splitProvider.notifier).updateTotal(newTotal),
                );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Split bottom sheet
  // ---------------------------------------------------------------------------

  List<String> _buildAllContacts(Group group) {
    final seen = <String>{};
    final result = <String>[];
    for (final m in group.members) {
      if (seen.add(m)) result.add(m);
    }
    for (final m in SeedData.memberVpas.keys) {
      if (seen.add(m)) result.add(m);
    }
    result.sort();
    return result;
  }

  Future<void> _showSplitSheet(SplitState state) async {
    final group = ref.read(groupProvider).value;
    if (group == null) return;

    // Step 1: member picker
    final selectedMembers = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _MemberPickerSheet(
        recents: group.members,
        allContacts: _buildAllContacts(group),
      ),
    );

    if (selectedMembers == null || selectedMembers.isEmpty) return;
    if (!mounted) return;

    // Register bill after member selection confirmed
    final billId = 'b${DateTime.now().millisecondsSinceEpoch}';
    final newBill = Bill(
      id: billId,
      restaurantName: state.restaurantName,
      paidBy: group.members.first,
      items: state.billItems,
      subtotal: state.subtotal,
      gstPercent: state.gstPercent,
      serviceChargePercent: state.serviceChargePercent,
      total: state.total,
      addedAt: DateTime.now(),
    );
    await ref.read(groupProvider.notifier).addBill(newBill);

    if (!mounted) return;

    // Step 2: split instruction
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _SplitInstructionSheet(
        billId: billId,
        splitState: state,
        group: group,
        selectedMembers: selectedMembers,
      ),
    );

    if (!mounted) return;
    context.go('/chat');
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
    setState(() {
      _isScanning = true;
      _scanError = null;
    });
    try {
      final file = await _cameraController!.takePicture();
      dev.log('[SnapScreen] photo captured: ${file.path}', name: 'SnapScreen');
      final base64 = await _compressAndEncode(file.path);
      await ref.read(splitProvider.notifier).parseBillImage(base64);
    } catch (e, st) {
      dev.log(
        '[SnapScreen] captureFromCamera ERROR: $e',
        name: 'SnapScreen',
        level: 1000,
        error: e,
        stackTrace: st,
      );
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
    setState(() {
      _isScanning = true;
      _scanError = null;
    });
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (picked == null) {
        dev.log(
          '[SnapScreen] gallery picker cancelled by user',
          name: 'SnapScreen',
        );
        setState(() => _isScanning = false);
        return;
      }
      dev.log('[SnapScreen] image picked: ${picked.path}', name: 'SnapScreen');
      final base64 = await _compressAndEncode(picked.path);
      await ref.read(splitProvider.notifier).parseBillImage(base64);
    } catch (e, st) {
      dev.log(
        '[SnapScreen] pickFromGallery ERROR: $e',
        name: 'SnapScreen',
        level: 1000,
        error: e,
        stackTrace: st,
      );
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
    dev.log(
      '[SnapScreen] raw image size: ${bytes.length} bytes',
      name: 'SnapScreen',
    );

    final decoded = img.decodeImage(bytes);
    if (decoded == null) throw Exception('Could not decode image');

    final compressed = img.encodeJpg(
      decoded,
      quality: AppConstants.imageJpegQuality,
    );
    dev.log(
      '[SnapScreen] compressed size: ${compressed.length} bytes '
      '(limit=${AppConstants.imageMaxSizeBytes})',
      name: 'SnapScreen',
    );

    if (compressed.length > AppConstants.imageMaxSizeBytes) {
      final scale = AppConstants.imageMaxSizeBytes / compressed.length;
      final resized = img.copyResize(
        decoded,
        width: (decoded.width * scale).round(),
        height: (decoded.height * scale).round(),
      );
      final recompressed = img.encodeJpg(resized, quality: 75);
      dev.log(
        '[SnapScreen] downsampled to ${recompressed.length} bytes',
        name: 'SnapScreen',
      );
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

// ---------------------------------------------------------------------------
// Split instruction bottom sheet (text + voice)
// ---------------------------------------------------------------------------

class _SplitInstructionSheet extends ConsumerStatefulWidget {
  final String billId;
  final SplitState splitState;
  final Group group;
  final List<String> selectedMembers;

  const _SplitInstructionSheet({
    required this.billId,
    required this.splitState,
    required this.group,
    required this.selectedMembers,
  });

  @override
  ConsumerState<_SplitInstructionSheet> createState() =>
      _SplitInstructionSheetState();
}

class _SplitInstructionSheetState
    extends ConsumerState<_SplitInstructionSheet> {
  final _controller = TextEditingController();
  final _stt = SpeechToText();
  bool _sttAvailable = false;
  bool _isListening = false;
  bool _isProcessing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _stt.initialize(onError: (_) => _stopListening()).then((ok) {
      if (mounted) setState(() => _sttAvailable = ok);
    });
  }

  @override
  void dispose() {
    _stt.stop();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _startListening() async {
    if (!_sttAvailable || _isListening) return;
    setState(() => _isListening = true);
    await _stt.listen(
      onResult: (result) {
        setState(() {
          _controller.text = result.recognizedWords;
          _controller.selection = TextSelection.fromPosition(
            TextPosition(offset: _controller.text.length),
          );
        });
        if (result.finalResult) _stopListening();
      },
      pauseFor: const Duration(milliseconds: 1500),
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  Future<void> _stopListening() async {
    if (!_isListening) return;
    await _stt.stop();
    if (mounted) setState(() => _isListening = false);
  }

  Future<void> _submit() async {
    final instruction = _controller.text.trim();
    if (instruction.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _error = null;
    });
    try {
      await ref
          .read(splitProvider.notifier)
          .applySplitInstruction(
            instruction: instruction,
            members: widget.selectedMembers,
            currentUser: widget.group.members.first,
          );

      final splitState = ref.read(splitProvider).valueOrNull;
      if (splitState != null && splitState.splits.isNotEmpty) {
        await ref
            .read(groupProvider.notifier)
            .proposeSplit(
              widget.billId,
              splitState.splits,
              splitState.splitExplanation ?? instruction,
              widget.group.members.first,
            );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottomPad = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomPad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.people, color: cs.primary),
              const SizedBox(width: 8),
              Text(
                'How to split?',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'e.g. "Split equally", "Dev\'s Prawn Masala is separate"',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: widget.selectedMembers
                .map(
                  (m) => Chip(
                    label: Text(m, style: const TextStyle(fontSize: 12)),
                    avatar: CircleAvatar(
                      radius: 10,
                      child: Text(
                        m[0].toUpperCase(),
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: _isListening ? 'Listening…' : 'Split instruction',
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onLongPressStart: (_) => _startListening(),
                onLongPressEnd: (_) => _stopListening(),
                child: IconButton.filledTonal(
                  onPressed: _sttAvailable
                      ? () =>
                            _isListening ? _stopListening() : _startListening()
                      : null,
                  icon: Icon(_isListening ? Icons.mic : Icons.mic_none),
                  style: _isListening
                      ? IconButton.styleFrom(
                          backgroundColor: cs.error,
                          foregroundColor: cs.onError,
                        )
                      : null,
                  tooltip: _sttAvailable
                      ? 'Hold to speak'
                      : 'Voice unavailable',
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.wifi_off_rounded,
                    color: cs.onErrorContainer,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: cs.onErrorContainer,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: _isProcessing ? null : _submit,
                    child: Text(
                      'Retry',
                      style: TextStyle(
                        color: cs.onErrorContainer,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _isProcessing ? null : _submit,
            icon: _isProcessing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send),
            label: Text(_isProcessing ? 'Calculating…' : 'Propose split'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Member picker bottom sheet (Paytm-style)
// ---------------------------------------------------------------------------

class _MemberPickerSheet extends StatefulWidget {
  final List<String> recents;
  final List<String> allContacts;

  const _MemberPickerSheet({required this.recents, required this.allContacts});

  @override
  State<_MemberPickerSheet> createState() => _MemberPickerSheetState();
}

class _MemberPickerSheetState extends State<_MemberPickerSheet> {
  final _searchController = TextEditingController();
  final Set<String> _selected = {};
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selected.addAll(widget.recents);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> get _filteredContacts {
    if (_query.isEmpty) return widget.allContacts;
    return widget.allContacts
        .where((m) => m.toLowerCase().contains(_query.toLowerCase()))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final screenHeight = MediaQuery.of(context).size.height;

    return SizedBox(
      height: screenHeight * 0.82,
      child: Column(
        children: [
          // Drag handle
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          // Title row
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
            child: Row(
              children: [
                Text(
                  'Who was there?',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() {
                    _selected.length == widget.allContacts.length
                        ? _selected.clear()
                        : _selected.addAll(widget.allContacts);
                  }),
                  child: Text(
                    _selected.length == widget.allContacts.length
                        ? 'Deselect all'
                        : 'Select all',
                  ),
                ),
              ],
            ),
          ),
          // Search bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search name…',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                filled: true,
                fillColor: cs.surfaceContainerHighest,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(height: 12),
          // Recents horizontal scroll
          if (widget.recents.isNotEmpty && _query.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Recents',
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ),
            SizedBox(
              height: 84,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: widget.recents.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (context, i) {
                  final name = widget.recents[i];
                  final isSelected = _selected.contains(name);
                  return GestureDetector(
                    onTap: () => setState(
                      () => isSelected
                          ? _selected.remove(name)
                          : _selected.add(name),
                    ),
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            CircleAvatar(
                              radius: 26,
                              backgroundColor: isSelected
                                  ? cs.primary
                                  : cs.surfaceContainerHighest,
                              child: Text(
                                name[0].toUpperCase(),
                                style: TextStyle(
                                  color: isSelected
                                      ? cs.onPrimary
                                      : cs.onSurfaceVariant,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (isSelected)
                              Positioned(
                                bottom: -2,
                                right: -2,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: cs.primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: cs.surface,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.check,
                                    size: 14,
                                    color: cs.onPrimary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: 11,
                            color: isSelected ? cs.primary : cs.onSurface,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 16),
          ],
          // All contacts label
          Padding(
            padding: const EdgeInsets.only(left: 16, bottom: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _query.isEmpty ? 'All contacts' : 'Results',
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ),
          // Contacts list + floating Done button
          Expanded(
            child: Stack(
              children: [
                ListView.builder(
                  padding: const EdgeInsets.only(bottom: 72),
                  itemCount: _filteredContacts.length,
                  itemBuilder: (context, i) {
                    final name = _filteredContacts[i];
                    final isSelected = _selected.contains(name);
                    return CheckboxListTile(
                      value: isSelected,
                      onChanged: (_) => setState(
                        () => isSelected
                            ? _selected.remove(name)
                            : _selected.add(name),
                      ),
                      secondary: CircleAvatar(
                        backgroundColor: isSelected
                            ? cs.primaryContainer
                            : cs.surfaceContainerHighest,
                        child: Text(
                          name[0].toUpperCase(),
                          style: TextStyle(
                            color: isSelected
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      title: Text(name),
                      dense: true,
                      controlAffinity: ListTileControlAffinity.trailing,
                    );
                  },
                ),
                Positioned(
                  bottom: 12,
                  left: 16,
                  right: 16,
                  child: FilledButton(
                    onPressed: _selected.isEmpty
                        ? null
                        : () => Navigator.of(context).pop(_selected.toList()),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: Text(
                      _selected.isEmpty
                          ? 'Select at least one person'
                          : 'Done (${_selected.length} selected)',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
