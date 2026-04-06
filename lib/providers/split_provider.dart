import 'dart:developer' as dev;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/bill_item.dart';
import '../models/split_entry.dart';
import '../services/claude_service.dart';
import '../core/seed_data.dart';
import 'group_provider.dart';
export '../services/claude_service.dart' show TaxLine;

final claudeServiceProvider = Provider((_) => ClaudeService());

class SplitState {
  final List<BillItem> billItems;
  final List<TaxLine> taxLines; // individual tax lines from OCR
  final String restaurantName;
  final double subtotal;
  final double gstPercent;
  final double serviceChargePercent;
  final double vatPercent;
  final double total;
  final List<SplitEntry> splits;
  final String? splitExplanation;
  final bool isLoading;
  final String? error;

  const SplitState({
    required this.billItems,
    this.taxLines = const [],
    required this.restaurantName,
    required this.subtotal,
    required this.gstPercent,
    required this.serviceChargePercent,
    this.vatPercent = 0,
    required this.total,
    required this.splits,
    this.splitExplanation,
    this.isLoading = false,
    this.error,
  });

  SplitState copyWith({
    List<BillItem>? billItems,
    List<TaxLine>? taxLines,
    String? restaurantName,
    double? subtotal,
    double? gstPercent,
    double? serviceChargePercent,
    double? vatPercent,
    double? total,
    List<SplitEntry>? splits,
    String? splitExplanation,
    bool? isLoading,
    String? error,
  }) => SplitState(
    billItems: billItems ?? this.billItems,
    taxLines: taxLines ?? this.taxLines,
    restaurantName: restaurantName ?? this.restaurantName,
    subtotal: subtotal ?? this.subtotal,
    gstPercent: gstPercent ?? this.gstPercent,
    serviceChargePercent: serviceChargePercent ?? this.serviceChargePercent,
    vatPercent: vatPercent ?? this.vatPercent,
    total: total ?? this.total,
    splits: splits ?? this.splits,
    splitExplanation: splitExplanation ?? this.splitExplanation,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );

  static SplitState get empty => const SplitState(
    billItems: [],
    taxLines: [],
    restaurantName: '',
    subtotal: 0,
    gstPercent: 0,
    serviceChargePercent: 0,
    vatPercent: 0,
    total: 0,
    splits: [],
  );

  static SplitState get seed => SplitState(
    billItems: SeedData.billItems,
    taxLines: const [],
    restaurantName: SeedData.restaurantName,
    subtotal: SeedData.subtotal,
    gstPercent: SeedData.gstPercent,
    serviceChargePercent: SeedData.serviceChargePercent,
    vatPercent: 0,
    total: SeedData.totalAmount,
    splits: SeedData.splits,
  );
}

class SplitNotifier extends AsyncNotifier<SplitState> {
  @override
  Future<SplitState> build() async {
    dev.log(
      '[SplitProvider] initialised with empty state',
      name: 'SplitProvider',
    );
    return SplitState.empty;
  }

  Future<void> parseBillImage(String imageBase64) async {
    dev.log('[SplitProvider] parseBillImage → loading', name: 'SplitProvider');
    state = const AsyncLoading();
    try {
      final gemini = ref.read(claudeServiceProvider);
      final result = await gemini.parseBillImage(imageBase64);
      dev.log(
        '[SplitProvider] OCR done: restaurant="${result.restaurant}" '
        'items=${result.items.length} taxLines=${result.taxLines.length} total=${result.total}',
        name: 'SplitProvider',
      );

      // Clear the group chat/bills when starting a fresh bill — unless there
      // are already finalized (settled) bills in the group (multi-bill session).
      final group = ref.read(groupProvider).valueOrNull;
      final hasFinalizedBills = group?.bills.any((b) => b.isFinalized) ?? false;
      if (!hasFinalizedBills) {
        dev.log(
          '[SplitProvider] no finalized bills — clearing group chat for new bill',
          name: 'SplitProvider',
        );
        await ref.read(groupProvider.notifier).clearForNewBill();
      }

      state = AsyncData(
        SplitState(
          billItems: result.items,
          taxLines: result.taxLines,
          restaurantName: result.restaurant,
          subtotal: result.subtotal,
          gstPercent: result.gstPercent,
          serviceChargePercent: result.serviceChargePercent,
          vatPercent: result.vatPercent,
          total: result.total,
          splits: [],
        ),
      );
    } catch (e, st) {
      dev.log(
        '[SplitProvider] parseBillImage ERROR: $e',
        name: 'SplitProvider',
        level: 1000,
        error: e,
        stackTrace: st,
      );
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> applySplitInstruction({
    required String instruction,
    required List<String> members,
    required String currentUser,
  }) async {
    final current = state.valueOrNull;
    if (current == null) {
      dev.log(
        '[SplitProvider] applySplitInstruction called with null state — skipping',
        name: 'SplitProvider',
        level: 900,
      );
      return;
    }

    dev.log(
      '[SplitProvider] applySplitInstruction: "$instruction"',
      name: 'SplitProvider',
    );
    state = AsyncData(current.copyWith(isLoading: true, error: null));

    try {
      final gemini = ref.read(claudeServiceProvider);
      final result = await gemini.parseSplitInstruction(
        billItems: current.billItems,
        members: members,
        instruction: instruction,
        currentUser: currentUser,
        subtotal: current.subtotal,
        gstPercent: current.gstPercent,
        serviceChargePercent: current.serviceChargePercent,
        vatPercent: current.vatPercent,
        billTotal: current.total,
      );
      dev.log(
        '[SplitProvider] split result: ${result.explanation}',
        name: 'SplitProvider',
      );
      state = AsyncData(
        current.copyWith(
          splits: result.splits,
          splitExplanation: result.explanation,
          isLoading: false,
        ),
      );
    } catch (e, st) {
      dev.log(
        '[SplitProvider] applySplitInstruction ERROR: $e',
        name: 'SplitProvider',
        level: 1000,
        error: e,
        stackTrace: st,
      );
      state = AsyncData(
        current.copyWith(isLoading: false, error: e.toString()),
      );
      rethrow;
    }
  }

  void loadSeedBill() {
    dev.log(
      '[SplitProvider] loading seed bill (Goa Trip)',
      name: 'SplitProvider',
    );
    state = AsyncData(SplitState.seed);
  }

  void resetForNewBill() {
    dev.log('[SplitProvider] reset for new bill', name: 'SplitProvider');
    state = AsyncData(SplitState.empty);
  }

  void removeItem(String itemId) {
    final current = state.valueOrNull;
    if (current == null) return;
    dev.log('[SplitProvider] removeItem: $itemId', name: 'SplitProvider');
    final updated = current.billItems.where((i) => i.id != itemId).toList();
    final newSubtotal = updated.fold(0.0, (sum, i) => sum + i.total);
    final newAlcoholSubtotal = updated.fold(
      0.0,
      (sum, i) => i.isAlcohol ? sum + i.total : sum,
    );
    final newTotal =
        newSubtotal *
            (1 +
                current.gstPercent / 100 +
                current.serviceChargePercent / 100) +
        newAlcoholSubtotal * current.vatPercent / 100;
    state = AsyncData(
      current.copyWith(
        billItems: updated,
        subtotal: newSubtotal,
        total: double.parse(newTotal.toStringAsFixed(2)),
      ),
    );
    dev.log(
      '[SplitProvider] removeItem newTotal=₹${newTotal.toStringAsFixed(2)} (VAT included)',
      name: 'SplitProvider',
    );
  }

  void updateTotal(double newTotal) {
    final current = state.valueOrNull;
    if (current == null) return;
    dev.log(
      '[SplitProvider] updateTotal: ₹${newTotal.toStringAsFixed(2)}',
      name: 'SplitProvider',
    );
    state = AsyncData(
      current.copyWith(total: double.parse(newTotal.toStringAsFixed(2))),
    );
  }
}

final splitProvider = AsyncNotifierProvider<SplitNotifier, SplitState>(
  SplitNotifier.new,
);
