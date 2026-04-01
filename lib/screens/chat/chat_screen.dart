import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../../core/seed_data.dart';
import '../../core/extensions.dart';
import '../../models/group.dart';
import '../../models/split_entry.dart';
import '../../providers/split_provider.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  late Group _group;
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  bool _isProcessing = false;

  // Voice input
  final _stt = SpeechToText();
  bool _sttAvailable = false;
  bool _isListening = false;
  static const _silenceTimeout = Duration(milliseconds: 1500);

  static const String _currentUser = 'Rahul';

  @override
  void initState() {
    super.initState();
    _group = SeedData.buildGroup();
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

  double get _runningBalance {
    final splits = _group.messages
        .where((m) => m.type == MessageType.splitAnnouncement && m.splits != null)
        .expand((m) => m.splits!)
        .toList();
    if (splits.isEmpty) return 0;
    final mySplit = splits.lastWhere(
      (s) => s.personName == _currentUser,
      orElse: () => const SplitEntry(personName: '', amount: 0, items: []),
    );
    return mySplit.amount;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final balance = _runningBalance;
    return Scaffold(
      appBar: AppBar(
        title: Text(_group.name),
        actions: [
          if (balance > 0)
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
              itemCount: _group.messages.length,
              itemBuilder: (ctx, i) => _buildMessage(_group.messages[i], cs),
            ),
          ),
          if (_isProcessing)
            LinearProgressIndicator(
              backgroundColor: cs.surfaceContainerHigh,
              color: cs.primary,
            ),
          _buildInputBar(cs),
        ],
      ),
    );
  }

  Widget _buildMessage(ChatMessage msg, ColorScheme cs) {
    switch (msg.type) {
      case MessageType.splitAnnouncement:
        return _buildSplitCard(msg, cs);
      case MessageType.conflict:
        return _buildConflictCard(msg, cs);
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

  Widget _buildSplitCard(ChatMessage msg, ColorScheme cs) {
    return Card(
      color: cs.primaryContainer.withAlpha(100),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.receipt_long, color: cs.primary, size: 20),
                const SizedBox(width: 8),
                Text('Split created',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: cs.primary)),
                const Spacer(),
                Text(msg.createdAt.timeAgo,
                    style:
                        TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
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
                    ],
                  ),
                )),
          ],
        ),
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

  Widget _buildInputBar(ColorScheme cs) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      decoration: BoxDecoration(
        color: cs.surface,
        boxShadow: const [
          BoxShadow(
              color: Colors.black12,
              blurRadius: 4,
              offset: Offset(0, -1))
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
              onSubmitted: _handleInstruction,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _isProcessing
                ? null
                : () {
                    if (_controller.text.trim().isNotEmpty) {
                      _handleInstruction(_controller.text);
                    }
                  },
            icon: const Icon(Icons.send),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onLongPressStart: (_) => _startListening(),
            onLongPressEnd: (_) => _stopListening(),
            child: IconButton.filledTonal(
              onPressed: _isProcessing || !_sttAvailable ? null : _toggleListening,
              icon: Icon(_isListening ? Icons.mic : Icons.mic_none),
              tooltip: _sttAvailable ? 'Hold to speak' : 'Voice unavailable',
              style: _isListening
                  ? IconButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      foregroundColor: Theme.of(context).colorScheme.onError,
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
        if (result.finalResult) {
          _stopListening();
        }
      },
      pauseFor: _silenceTimeout,
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  Future<void> _stopListening() async {
    if (!_isListening) return;
    await _stt.stop();
    setState(() => _isListening = false);
    if (_controller.text.trim().isNotEmpty) {
      _handleInstruction(_controller.text);
    }
  }

  Future<void> _handleInstruction(String text) async {
    if (text.trim().isEmpty) return;
    _controller.clear();

    final userMsg = ChatMessage(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      sender: _currentUser,
      text: text.trim(),
      type: MessageType.userMessage,
      createdAt: DateTime.now(),
    );

    setState(() {
      _group = _group.copyWith(messages: [..._group.messages, userMsg]);
      _isProcessing = true;
    });
    _scrollToBottom();

    try {
      await ref.read(splitProvider.notifier).applySplitInstruction(
            instruction: text,
            members: _group.members,
            currentUser: _currentUser,
          );

      final splitState = ref.read(splitProvider).valueOrNull;
      if (splitState != null && splitState.splits.isNotEmpty) {
        final explanation = splitState.splitExplanation ?? text;
        final splitMsg = ChatMessage(
          id: '${DateTime.now().millisecondsSinceEpoch}s',
          sender: 'SplitSense',
          text: explanation,
          type: MessageType.splitAnnouncement,
          createdAt: DateTime.now(),
          splits: splitState.splits,
        );
        setState(() {
          _group = _group.copyWith(messages: [..._group.messages, splitMsg]);
        });
        _scrollToBottom();

        // Conflict detection
        await _checkForConflict(text, splitState.splits);
      }
    } catch (e) {
      final errMsg = ChatMessage(
        id: '${DateTime.now().millisecondsSinceEpoch}e',
        sender: 'SplitSense',
        text: 'Could not process split: ${e.toString().split(':').last.trim()}',
        type: MessageType.userMessage,
        createdAt: DateTime.now(),
      );
      setState(() {
        _group = _group.copyWith(messages: [..._group.messages, errMsg]);
      });
    } finally {
      setState(() => _isProcessing = false);
    }
  }

  Future<void> _checkForConflict(
      String userMessage, List<SplitEntry> splits) async {
    try {
      final claude = ref.read(claudeServiceProvider);
      final result = await claude.detectConflict(
          message: userMessage, currentSplit: splits);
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
        setState(() {
          _group =
              _group.copyWith(messages: [..._group.messages, conflictMsg]);
        });
        _scrollToBottom();
      }
    } catch (_) {
      // Conflict detection is best-effort
    }
  }

  void _applyConflictResolution(List<SplitEntry> newSplits) {
    final resolvedMsg = ChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}r',
      sender: 'SplitSense',
      text: 'Split updated based on resolution.',
      type: MessageType.splitAnnouncement,
      createdAt: DateTime.now(),
      splits: newSplits,
    );
    setState(() {
      _group = _group.copyWith(messages: [..._group.messages, resolvedMsg]);
    });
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
