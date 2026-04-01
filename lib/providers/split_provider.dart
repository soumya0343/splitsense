import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/bill_item.dart';
import '../models/split_entry.dart';
import '../services/claude_service.dart';
import '../core/seed_data.dart';

final claudeServiceProvider = Provider((_) => ClaudeService());

class SplitState {
  final List<BillItem> billItems;
  final String restaurantName;
  final double subtotal;
  final double gstPercent;
  final double serviceChargePercent;
  final double total;
  final List<SplitEntry> splits;
  final String? splitExplanation;
  final bool isLoading;
  final String? error;

  const SplitState({
    required this.billItems,
    required this.restaurantName,
    required this.subtotal,
    required this.gstPercent,
    required this.serviceChargePercent,
    required this.total,
    required this.splits,
    this.splitExplanation,
    this.isLoading = false,
    this.error,
  });

  SplitState copyWith({
    List<BillItem>? billItems,
    String? restaurantName,
    double? subtotal,
    double? gstPercent,
    double? serviceChargePercent,
    double? total,
    List<SplitEntry>? splits,
    String? splitExplanation,
    bool? isLoading,
    String? error,
  }) => SplitState(
    billItems: billItems ?? this.billItems,
    restaurantName: restaurantName ?? this.restaurantName,
    subtotal: subtotal ?? this.subtotal,
    gstPercent: gstPercent ?? this.gstPercent,
    serviceChargePercent: serviceChargePercent ?? this.serviceChargePercent,
    total: total ?? this.total,
    splits: splits ?? this.splits,
    splitExplanation: splitExplanation ?? this.splitExplanation,
    isLoading: isLoading ?? this.isLoading,
    error: error,
  );

  static SplitState get empty => const SplitState(
    billItems: [],
    restaurantName: '',
    subtotal: 0,
    gstPercent: 0,
    serviceChargePercent: 0,
    total: 0,
    splits: [],
  );

  static SplitState get seed => SplitState(
    billItems: SeedData.billItems,
    restaurantName: SeedData.restaurantName,
    subtotal: SeedData.subtotal,
    gstPercent: SeedData.gstPercent,
    serviceChargePercent: SeedData.serviceChargePercent,
    total: SeedData.totalAmount,
    splits: SeedData.splits,
  );
}

class SplitNotifier extends AsyncNotifier<SplitState> {
  @override
  Future<SplitState> build() async => SplitState.empty;

  Future<void> parseBillImage(String imageBase64) async {
    state = const AsyncLoading();
    try {
      final claude = ref.read(claudeServiceProvider);
      final result = await claude.parseBillImage(imageBase64);
      state = AsyncData(
        SplitState(
          billItems: result.items,
          restaurantName: result.restaurant,
          subtotal: result.subtotal,
          gstPercent: result.gstPercent,
          serviceChargePercent: result.serviceChargePercent,
          total: result.total,
          splits: [],
        ),
      );
    } catch (e) {
      state = AsyncError(e, StackTrace.current);
      rethrow;
    }
  }

  Future<void> applySplitInstruction({
    required String instruction,
    required List<String> members,
    required String currentUser,
  }) async {
    final current = state.valueOrNull;
    if (current == null) return;

    state = AsyncData(current.copyWith(isLoading: true, error: null));
    try {
      final claude = ref.read(claudeServiceProvider);
      final result = await claude.parseSplitInstruction(
        billItems: current.billItems,
        members: members,
        instruction: instruction,
        currentUser: currentUser,
        billTotal: current.total,
      );
      state = AsyncData(
        current.copyWith(
          splits: result.splits,
          splitExplanation: result.explanation,
          isLoading: false,
        ),
      );
    } catch (e) {
      state = AsyncData(
        current.copyWith(isLoading: false, error: e.toString()),
      );
    }
  }

  void loadSeedBill() {
    state = AsyncData(SplitState.seed);
  }

  void removeItem(String itemId) {
    final current = state.valueOrNull;
    if (current == null) return;
    final updated = current.billItems.where((i) => i.id != itemId).toList();
    final newSubtotal = updated.fold(0.0, (sum, i) => sum + i.total);
    final newTotal =
        newSubtotal *
        (1 + current.gstPercent / 100 + current.serviceChargePercent / 100);
    state = AsyncData(
      current.copyWith(
        billItems: updated,
        subtotal: newSubtotal,
        total: double.parse(newTotal.toStringAsFixed(2)),
      ),
    );
  }
}

final splitProvider = AsyncNotifierProvider<SplitNotifier, SplitState>(
  SplitNotifier.new,
);
