import 'dart:developer' as dev;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/group.dart';
import '../models/split_entry.dart';
import '../core/seed_data.dart';
import '../services/storage_service.dart';
import '../services/graph_solver.dart';
import '../services/notification_service.dart';

final storageServiceProvider = Provider((_) => StorageService());

class GroupNotifier extends AsyncNotifier<Group> {
  @override
  Future<Group> build() async {
    final storage = ref.read(storageServiceProvider);
    return await storage.loadGroup() ?? SeedData.buildGroup();
  }

  Future<void> addMessage(ChatMessage message) async {
    final current = state.valueOrNull;
    if (current == null) return;
    final updated = current.copyWith(
      messages: [...current.messages, message],
    );
    state = AsyncData(updated);
    await ref.read(storageServiceProvider).saveGroup(updated);
  }

  // ---------------------------------------------------------------------------
  // Multi-bill support
  // ---------------------------------------------------------------------------

  Future<void> addBill(Bill bill) async {
    final current = state.valueOrNull;
    if (current == null) return;
    dev.log('[GroupProvider] addBill: ${bill.restaurantName} (${bill.id})',
        name: 'GroupProvider');
    final updated = current.copyWith(bills: [...current.bills, bill]);
    state = AsyncData(updated);
    await ref.read(storageServiceProvider).saveGroup(updated);
  }

  /// Propose a split for a bill. Creates a split announcement with per-member
  /// approval tracking and fires notifications.
  Future<void> proposeSplit(
    String billId,
    List<SplitEntry> splits,
    String explanation,
    String proposer,
  ) async {
    final current = state.valueOrNull;
    if (current == null) return;

    // Attach splits to the bill
    final updatedBills = current.bills.map((b) {
      if (b.id == billId) {
        b.splits = splits;
        return b;
      }
      return b;
    }).toList();

    // Build approvals map: all members start as pending (null)
    final approvals = <String, bool?>{
      for (final m in current.members) m: null,
    };
    // Proposer auto-approves their own split
    approvals[proposer] = true;

    final msg = ChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}s',
      sender: 'SplitSense',
      text: explanation,
      type: MessageType.splitAnnouncement,
      createdAt: DateTime.now(),
      splits: splits,
      approvals: approvals,
      linkedBillId: billId,
    );

    final updated = current.copyWith(
      bills: updatedBills,
      messages: [...current.messages, msg],
    );
    state = AsyncData(updated);
    await ref.read(storageServiceProvider).saveGroup(updated);

    // Notify every member except the proposer
    final bill = updatedBills.firstWhere((b) => b.id == billId);
    for (final member in current.members) {
      if (member == proposer) continue;
      final share = splits
          .where((s) => s.personName == member)
          .fold(0.0, (sum, s) => sum + s.amount);
      await NotificationService.sendSplitProposal(
        proposer: proposer,
        memberName: member,
        amount: share,
        tripName: current.name,
        restaurantName: bill.restaurantName,
      );
    }
  }

  /// Record one member's approval or objection for a split announcement.
  Future<void> recordApproval(
    String messageId,
    String memberName,
    bool approved,
  ) async {
    final current = state.valueOrNull;
    if (current == null) return;

    dev.log('[GroupProvider] recordApproval: $memberName → $approved for msg $messageId',
        name: 'GroupProvider');

    final updatedMessages = current.messages.map((m) {
      if (m.id != messageId || m.approvals == null) return m;
      final newApprovals = Map<String, bool?>.from(m.approvals!)
        ..[memberName] = approved;
      return m.copyWith(approvals: newApprovals);
    }).toList();

    final updated = current.copyWith(messages: updatedMessages);
    state = AsyncData(updated);
    await ref.read(storageServiceProvider).saveGroup(updated);

    // Check if all approved → finalize
    final msg = updatedMessages.firstWhere((m) => m.id == messageId);
    if (msg.isFinalized && msg.linkedBillId != null) {
      await _finalizeSplit(msg.linkedBillId!, msg.splits ?? []);
    }
  }

  Future<void> _finalizeSplit(String billId, List<SplitEntry> splits) async {
    final current = state.valueOrNull;
    if (current == null) return;

    dev.log('[GroupProvider] finalizing split for bill $billId', name: 'GroupProvider');

    final updatedBills = current.bills.map((b) {
      if (b.id == billId) {
        b.isFinalized = true;
        b.splits = splits;
        return b;
      }
      return b;
    }).toList();

    // Add finalization message
    final finalMsg = ChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}f',
      sender: 'SplitSense',
      text: 'Split approved by everyone. Head to Settle to pay up!',
      type: MessageType.resolution,
      createdAt: DateTime.now(),
    );

    final updated = current.copyWith(
      bills: updatedBills,
      messages: [...current.messages, finalMsg],
    );
    state = AsyncData(updated);
    await ref.read(storageServiceProvider).saveGroup(updated);
  }

  // ---------------------------------------------------------------------------
  // Legacy helpers (kept for seed data compat)
  // ---------------------------------------------------------------------------

  Future<void> applySplit(List<SplitEntry> splits, String explanation) async {
    final current = state.valueOrNull;
    if (current == null) return;
    final msg = ChatMessage(
      id: '${DateTime.now().millisecondsSinceEpoch}s',
      sender: 'SplitSense',
      text: explanation,
      type: MessageType.splitAnnouncement,
      createdAt: DateTime.now(),
      splits: splits,
    );
    await addMessage(msg);
  }

  Future<void> markSettled() async {
    final current = state.valueOrNull;
    if (current == null) return;
    final updated = current.copyWith(isSettled: true);
    state = AsyncData(updated);
    await ref.read(storageServiceProvider).saveGroup(updated);
  }

  Future<void> resetGroup() async {
    await ref.read(storageServiceProvider).clearGroup();
    state = AsyncData(SeedData.buildGroup());
  }

  /// Clears chat messages and unfinalized bills when a fresh bill is uploaded.
  /// Keeps the group name and members — only wipes the conversation slate.
  /// Called automatically when parseBillImage succeeds and there are no
  /// finalized bills in the group (i.e. no settled multi-bill session).
  Future<void> clearForNewBill() async {
    final current = state.valueOrNull;
    if (current == null) return;
    // Keep members, wipe messages + bills
    final fresh = current.copyWith(
      messages: [],
      bills: [],
      isSettled: false,
    );
    state = AsyncData(fresh);
    await ref.read(storageServiceProvider).saveGroup(fresh);
  }

  double balanceFor(String memberName) {
    final messages = state.valueOrNull?.messages ?? [];
    for (final msg in messages.reversed) {
      if (msg.type == MessageType.splitAnnouncement && msg.splits != null) {
        final entry = msg.splits!.where((s) => s.personName == memberName);
        if (entry.isNotEmpty) return entry.first.amount;
      }
    }
    return 0;
  }
}

final groupProvider = AsyncNotifierProvider<GroupNotifier, Group>(GroupNotifier.new);

// ---------------------------------------------------------------------------
// Derived provider: minimal transactions from all finalized bills
// ---------------------------------------------------------------------------

final transactionsProvider = Provider((ref) {
  final group = ref.watch(groupProvider).value;
  final finalized = group?.bills.where((b) => b.isFinalized).toList() ?? [];
  if (finalized.isEmpty) return SeedData.transactions; // demo fallback

  final paid = <String, double>{};
  final owes = <String, double>{};
  for (final bill in finalized) {
    paid[bill.paidBy] = (paid[bill.paidBy] ?? 0) + bill.total;
    for (final split in bill.splits) {
      owes[split.personName] = (owes[split.personName] ?? 0) + split.amount;
    }
  }

  final balances = GraphSolver.computeBalances(paid: paid, owes: owes);
  return GraphSolver().solve(balances, SeedData.memberVpas);
});
