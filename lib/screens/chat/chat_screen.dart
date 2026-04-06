import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../core/extensions.dart';
import '../../models/group.dart';
import '../../models/split_entry.dart';
import '../../providers/group_provider.dart';
import '../../providers/split_provider.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  bool _isProcessing = false;

  final _stt = SpeechToText();
  bool _sttAvailable = false;
  bool _isListening = false;
  static const _silenceTimeout = Duration(milliseconds: 1500);

  @override
  void initState() {
    super.initState();
    _initStt();
  }

  Future<void> _initStt() async {
    final available = await _stt.initialize(onError: (_) => _stopListening());
    if (mounted) setState(() => _sttAvailable = available);
  }

  @override
  void dispose() {
    _stt.stop();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String get _currentUser {
    return ref.read(groupProvider).value?.members.first ?? 'Me';
  }

  double get _runningBalance {
    final messages = ref.read(groupProvider).value?.messages ?? [];
    for (final msg in messages.reversed) {
      if (msg.type == MessageType.splitAnnouncement && msg.splits != null) {
        final entry = msg.splits!.where((s) => s.personName == _currentUser);
        if (entry.isNotEmpty) return entry.first.amount;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final groupAsync = ref.watch(groupProvider);
    final cs = Theme.of(context).colorScheme;

    return groupAsync.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text(e.toString()))),
      data: (group) {
        final balance = _runningBalance;
        return Scaffold(
          appBar: AppBar(
            title: Text(group.name),
            actions: [
              if (balance > 0)
                Container(
                  margin: const EdgeInsets.only(right: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.errorContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'You owe ${balance.toRupeesConcise()}',
                    style: TextStyle(
                        color: cs.onErrorContainer,
                        fontSize: 12,
                        fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          body: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(12),
                  itemCount: group.messages.length,
                  itemBuilder: (ctx, i) =>
                      _buildMessage(group.messages[i], group, cs),
                ),
              ),
              if (_isProcessing)
                LinearProgressIndicator(
                  backgroundColor: cs.surfaceContainerHigh,
                  color: cs.primary,
                ),
              _buildInputBar(group, cs),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMessage(ChatMessage msg, Group group, ColorScheme cs) {
    switch (msg.type) {
      case MessageType.splitAnnouncement:
        return _buildSplitCard(msg, group, cs);
      case MessageType.conflict:
        return _buildConflictCard(msg, cs);
      case MessageType.resolution:
        return _buildResolutionBanner(msg, cs);
      default:
        return _buildBubble(msg, cs);
    }
  }

  Widget _buildBubble(ChatMessage msg, ColorScheme cs) {
    final isMe = msg.sender == _currentUser;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: cs.secondaryContainer,
              child: Text(msg.sender[0],
                  style: TextStyle(color: cs.onSecondaryContainer)),
            ),
            const SizedBox(width: 8),
          ],
          Container(
            constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.65),
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isMe ? cs.primary : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(isMe ? 18 : 4),
                bottomRight: Radius.circular(isMe ? 4 : 18),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isMe)
                  Text(msg.sender,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isMe
                              ? cs.onPrimary.withAlpha(180)
                              : cs.primary)),
                Text(msg.text,
                    style:
                        TextStyle(color: isMe ? cs.onPrimary : cs.onSurface)),
                const SizedBox(height: 2),
                Text(msg.createdAt.timeAgo,
                    style: TextStyle(
                        fontSize: 10,
                        color: isMe
                            ? cs.onPrimary.withAlpha(180)
                            : cs.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSplitCard(ChatMessage msg, Group group, ColorScheme cs) {
    final approvals = msg.approvals;
    final isFinalized = msg.isFinalized;

    return Card(
      color: isFinalized
          ? cs.primaryContainer.withAlpha(60)
          : cs.primaryContainer.withAlpha(100),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isFinalized ? Icons.check_circle : Icons.receipt_long,
                  color: cs.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Text(
                  isFinalized ? 'Split finalized' : 'Split proposed',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: cs.primary),
                ),
                const Spacer(),
                Text(msg.createdAt.timeAgo,
                    style: TextStyle(
                        fontSize: 11, color: cs.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 12),
            ...?msg.splits?.map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      CircleAvatar(
                          radius: 14,
                          backgroundColor: cs.secondaryContainer,
                          child: Text(s.personName[0],
                              style: TextStyle(
                                  color: cs.onSecondaryContainer,
                                  fontSize: 12))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(s.personName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w500))),
                      Text(s.amount.toRupees(),
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: cs.primary)),
                      if (approvals != null) ...[
                        const SizedBox(width: 8),
                        _approvalIcon(approvals[s.personName], cs),
                      ],
                    ],
                  ),
                )),
            // Approval buttons — only show if not yet finalized and this user hasn't voted
            if (approvals != null && !isFinalized) ...[
              const Divider(height: 20),
              if (approvals[_currentUser] == null) ...[
                Text('Do you approve this split?',
                    style: TextStyle(
                        fontSize: 13, color: cs.onSurfaceVariant)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => ref
                            .read(groupProvider.notifier)
                            .recordApproval(msg.id, _currentUser, true),
                        icon: const Icon(Icons.thumb_up_outlined, size: 16),
                        label: const Text('Approve'),
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _showObjectionSheet(msg.id, msg.splits ?? [], group),
                        icon: const Icon(Icons.thumb_down_outlined, size: 16),
                        label: const Text('Object'),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36)),
                      ),
                    ),
                  ],
                ),
              ] else
                Text(
                  approvals[_currentUser] == true
                      ? 'You approved this split'
                      : 'You objected to this split',
                  style: TextStyle(
                      fontSize: 13,
                      color: approvals[_currentUser] == true
                          ? cs.primary
                          : cs.error,
                      fontStyle: FontStyle.italic),
                ),
              const SizedBox(height: 4),
              _buildApprovalSummary(approvals, group.members, cs),
            ],
          ],
        ),
      ),
    );
  }

  Widget _approvalIcon(bool? approved, ColorScheme cs) {
    if (approved == null) {
      return Icon(Icons.hourglass_empty, size: 16, color: cs.onSurfaceVariant);
    }
    return Icon(
      approved ? Icons.check_circle : Icons.cancel,
      size: 16,
      color: approved ? cs.primary : cs.error,
    );
  }

  Widget _buildApprovalSummary(
      Map<String, bool?> approvals, List<String> members, ColorScheme cs) {
    final approved = approvals.values.where((v) => v == true).length;
    final objected = approvals.values.where((v) => v == false).length;
    final pending = approvals.values.where((v) => v == null).length;
    return Text(
      '$approved approved · $objected objected · $pending pending',
      style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
    );
  }

  void _showObjectionSheet(
      String messageId, List<SplitEntry> splits, Group group) {
    final controller = TextEditingController();
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('What\'s your objection?',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'e.g. "I didn\'t order the Prawn Masala"',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                await ref
                    .read(groupProvider.notifier)
                    .recordApproval(messageId, _currentUser, false);
                // Add objection as a user message and run conflict detection
                if (controller.text.trim().isNotEmpty) {
                  final objectionMsg = ChatMessage(
                    id: '${DateTime.now().millisecondsSinceEpoch}o',
                    sender: _currentUser,
                    text: controller.text.trim(),
                    type: MessageType.userMessage,
                    createdAt: DateTime.now(),
                  );
                  await ref
                      .read(groupProvider.notifier)
                      .addMessage(objectionMsg);
                  await _checkForConflict(controller.text.trim(), splits);
                }
              },
              style: FilledButton.styleFrom(
                  backgroundColor: cs.error,
                  minimumSize: const Size.fromHeight(48)),
              child: const Text('Submit objection'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResolutionBanner(ChatMessage msg, ColorScheme cs) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle, color: cs.primary, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(msg.text,
                style: TextStyle(
                    color: cs.onPrimaryContainer,
                    fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }

  Widget _buildConflictCard(ChatMessage msg, ColorScheme cs) {
    return Card(
      color: const Color(0xFFFFF9C4),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.warning_amber, color: Colors.orange, size: 20),
                SizedBox(width: 8),
                Text('Conflict detected',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: Colors.orange)),
              ],
            ),
            const SizedBox(height: 8),
            Text(msg.text),
            if (msg.conflictOptions != null) ...[
              const SizedBox(height: 12),
              ...msg.conflictOptions!.map((opt) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: OutlinedButton(
                      onPressed: () => _applyConflictResolution(opt.newSplits),
                      child: Text(opt.label),
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar(Group group, ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      decoration: BoxDecoration(
        color: cs.surface,
        boxShadow: const [
          BoxShadow(
              color: Colors.black12, blurRadius: 4, offset: Offset(0, -1))
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              decoration: InputDecoration(
                hintText: _isListening
                    ? 'Listening…'
                    : 'How to split? (e.g. "Split equally")',
                border: const OutlineInputBorder(),
              ),
              onSubmitted: (t) => _handleInstruction(t, group),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _isProcessing
                ? null
                : () {
                    if (_controller.text.trim().isNotEmpty) {
                      _handleInstruction(_controller.text, group);
                    }
                  },
            icon: const Icon(Icons.send),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onLongPressStart: (_) => _startListening(),
            onLongPressEnd: (_) => _stopListening(),
            child: IconButton.filledTonal(
              onPressed:
                  _isProcessing || !_sttAvailable ? null : _toggleListening,
              icon: Icon(_isListening ? Icons.mic : Icons.mic_none),
              tooltip: _sttAvailable ? 'Hold to speak' : 'Voice unavailable',
              style: _isListening
                  ? IconButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      foregroundColor:
                          Theme.of(context).colorScheme.onError,
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  void _toggleListening() {
    if (_isListening) {
      _stopListening();
    } else {
      _startListening();
    }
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
      pauseFor: _silenceTimeout,
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  Future<void> _stopListening() async {
    if (!_isListening) return;
    await _stt.stop();
    setState(() => _isListening = false);
    final group = ref.read(groupProvider).value;
    if (_controller.text.trim().isNotEmpty && group != null) {
      _handleInstruction(_controller.text, group);
    }
  }

  Future<void> _handleInstruction(String text, Group group) async {
    if (text.trim().isEmpty) return;
    _controller.clear();

    final userMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      sender: _currentUser,
      text: text.trim(),
      type: MessageType.userMessage,
      createdAt: DateTime.now(),
    );
    await ref.read(groupProvider.notifier).addMessage(userMsg);
    setState(() => _isProcessing = true);
    _scrollToBottom();

    try {
      await ref.read(splitProvider.notifier).applySplitInstruction(
            instruction: text,
            members: group.members,
            currentUser: _currentUser,
          );

      final splitState = ref.read(splitProvider).valueOrNull;
      if (splitState != null && splitState.splits.isNotEmpty) {
        // Find the latest non-finalized bill to attach this split to
        final activeBill = group.bills.lastWhere(
          (b) => !b.isFinalized,
          orElse: () => Bill(
            id: 'b${DateTime.now().millisecondsSinceEpoch}',
            restaurantName: splitState.restaurantName,
            paidBy: group.members.first,
            items: splitState.billItems,
            subtotal: splitState.subtotal,
            gstPercent: splitState.gstPercent,
            serviceChargePercent: splitState.serviceChargePercent,
            total: splitState.total,
            addedAt: DateTime.now(),
          ),
        );

        // Add bill if it was just created (not already in group)
        if (!group.bills.any((b) => b.id == activeBill.id)) {
          await ref.read(groupProvider.notifier).addBill(activeBill);
        }

        await ref.read(groupProvider.notifier).proposeSplit(
              activeBill.id,
              splitState.splits,
              splitState.splitExplanation ?? text,
              _currentUser,
            );
        _scrollToBottom();
        await _checkForConflict(text, splitState.splits);
      }
    } catch (e) {
      final errMsg = ChatMessage(
        id: '${DateTime.now().millisecondsSinceEpoch}e',
        sender: 'SplitSense',
        text: 'Could not process split: ${e.toString().replaceFirst('Exception: ', '')}',
        type: MessageType.userMessage,
        createdAt: DateTime.now(),
      );
      await ref.read(groupProvider.notifier).addMessage(errMsg);
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _checkForConflict(
      String userMessage, List<SplitEntry> splits) async {
    try {
      final claude = ref.read(claudeServiceProvider);
      // Pass bill context so conflict options are recomputed deterministically
      final splitState = ref.read(splitProvider).valueOrNull;
      final result = await claude.detectConflict(
        message: userMessage,
        currentSplit: splits,
        billItems: splitState?.billItems,
        subtotal: splitState?.subtotal ?? 0,
        gstPercent: splitState?.gstPercent ?? 0,
        serviceChargePercent: splitState?.serviceChargePercent ?? 0,
        vatPercent: splitState?.vatPercent ?? 0,
        billTotal: splitState?.total ?? 0,
      );
      if (result.isConflict && result.options != null) {
        final conflictMsg = ChatMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}c',
          sender: 'SplitSense',
          text:
              'Conflict about "${result.disputedItem ?? 'an item'}" detected. Choose a resolution:',
          type: MessageType.conflict,
          createdAt: DateTime.now(),
          conflictOptions: result.options,
        );
        await ref.read(groupProvider.notifier).addMessage(conflictMsg);
        _scrollToBottom();
      }
    } catch (_) {
      // best-effort
    }
  }

  void _applyConflictResolution(List<SplitEntry> newSplits) {
    // Validate: new splits should have a non-zero sum
    final sum = newSplits.fold(0.0, (s, e) => s + e.amount);
    if (sum <= 0) return; // discard empty/invalid resolution

    final resolvedMsg = ChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}r',
      sender: 'SplitSense',
      text: 'Split updated — new total: ₹${sum.toStringAsFixed(2)}.',
      type: MessageType.splitAnnouncement,
      createdAt: DateTime.now(),
      splits: newSplits,
    );
    ref.read(groupProvider.notifier).addMessage(resolvedMsg);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }
}
