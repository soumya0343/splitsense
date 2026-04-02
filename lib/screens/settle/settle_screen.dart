import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/extensions.dart';
import '../../core/seed_data.dart';
import '../../models/transaction.dart';
import '../../providers/group_provider.dart';
import '../../services/upi_service.dart';

class SettleScreen extends ConsumerStatefulWidget {
  const SettleScreen({super.key});

  @override
  ConsumerState<SettleScreen> createState() => _SettleScreenState();
}

class _SettleScreenState extends ConsumerState<SettleScreen> {
  // Local paid-state overlay — keyed by transaction id
  final Map<String, bool> _paidOverlay = {};
  final _upi = UpiService();
  bool _showConfetti = false;

  List<Transaction> get _transactions => ref.read(transactionsProvider);

  int get _paidCount =>
      _transactions.where((t) => _paidOverlay[t.id] ?? t.isPaid).length;
  bool get _allSettled =>
      _transactions.isNotEmpty && _paidCount == _transactions.length;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final transactions = ref.watch(transactionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settle Up'),
      ),
      body: Stack(
        children: [
          Column(
            children: [
              _buildProgressHeader(cs),
              Expanded(
                child: _allSettled
                    ? _buildAllSettledView(cs)
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: transactions.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) => _buildTransactionTile(
                                transactions[i], i, cs)
                            .animate()
                            .fadeIn(delay: Duration(milliseconds: i * 80))
                            .slideY(begin: 0.2, duration: 300.ms),
                      ),
              ),
            ],
          ),
          if (_showConfetti)
            const Center(
              child: Icon(Icons.celebration, size: 120, color: Colors.amber),
            ),
        ],
      ),
    );
  }

  Widget _buildProgressHeader(ColorScheme cs) {
    final remaining = _transactions
        .where((t) => !t.isPaid)
        .fold(0.0, (sum, t) => sum + t.amount);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$_paidCount of ${_transactions.length} settled',
                  style: Theme.of(context).textTheme.bodyMedium),
              if (remaining > 0)
                Text(remaining.toRupees(),
                    style: TextStyle(
                        color: cs.error, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: _transactions.isEmpty
                ? 0
                : _paidCount / _transactions.length,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildTransactionTile(Transaction txn, int index, ColorScheme cs) {
    final isPaid = _paidOverlay[txn.id] ?? txn.isPaid;
    return Card(
      color: isPaid ? cs.surfaceContainerLow : cs.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            _avatar(txn.from, cs),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward, size: 16, color: cs.onSurfaceVariant),
            const SizedBox(width: 8),
            _avatar(txn.to, cs),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${txn.from} → ${txn.to}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(txn.toVpa,
                      style: TextStyle(
                          fontSize: 12, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(txn.amount.toRupees(),
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color:
                            isPaid ? cs.onSurfaceVariant : cs.primary)),
                const SizedBox(height: 4),
                isPaid
                    ? Chip(
                        label: const Text('Paid'),
                        backgroundColor: cs.primaryContainer,
                        labelStyle: TextStyle(
                            color: cs.onPrimaryContainer, fontSize: 12),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      )
                    : FilledButton(
                        onPressed: () => _onPayTap(txn),
                        style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        child: const Text('Pay'),
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatar(String name, ColorScheme cs) => CircleAvatar(
        radius: 20,
        backgroundColor: cs.primaryContainer,
        child: Text(name[0],
            style: TextStyle(
                color: cs.onPrimaryContainer, fontWeight: FontWeight.bold)),
      );

  Future<void> _onPayTap(Transaction txn) async {
    final tripName = ref.read(groupProvider).value?.name ?? SeedData.groupName;
    final launched = await _upi.launchPayment(
      vpa: txn.toVpa,
      recipientName: txn.to,
      amount: txn.amount,
      tripName: tripName,
    );

    if (!mounted) return;

    if (!launched) {
      // Fallback: show deep link as QR-like dialog
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('No UPI app found'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Share this link manually:'),
              const SizedBox(height: 12),
              SelectableText(
                _upi.buildDeepLink(
                  vpa: txn.toVpa,
                  recipientName: txn.to,
                  amount: txn.amount,
                  tripName: tripName,
                ),
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close')),
          ],
        ),
      );
    }

    if (!mounted) return;
    _showMarkAsPaidSheet(txn);
  }

  void _showMarkAsPaidSheet(Transaction txn) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Did you pay ${txn.amount.toRupees()} to ${txn.to}?',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _markPaid(txn);
              },
              icon: const Icon(Icons.check),
              label: const Text('Yes, mark as paid'),
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Not yet'),
            ),
          ],
        ),
      ),
    );
  }

  void _markPaid(Transaction txn) {
    setState(() => _paidOverlay[txn.id] = true);

    if (_allSettled) {
      setState(() => _showConfetti = true);
      Future.delayed(const Duration(seconds: 3),
          () => mounted ? setState(() => _showConfetti = false) : null);
    }
  }

  Widget _buildAllSettledView(ColorScheme cs) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.celebration, size: 80, color: cs.primary),
          const SizedBox(height: 16),
          Text('All settled!',
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text('Everyone is even. Great trip!',
              style: Theme.of(context)
                  .textTheme
                  .bodyLarge
                  ?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}
