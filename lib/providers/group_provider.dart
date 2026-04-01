import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/group.dart';
import '../models/split_entry.dart';
import '../core/seed_data.dart';
import '../services/storage_service.dart';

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

  /// Net balance for a given member across the latest split announcement.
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
