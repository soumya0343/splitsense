import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/trust_score.dart';
import '../models/transaction.dart';
import '../core/constants.dart';
import '../core/seed_data.dart';
import 'group_provider.dart';

class TrustNotifier extends AsyncNotifier<List<TrustScore>> {
  @override
  Future<List<TrustScore>> build() async {
    final storage = ref.read(storageServiceProvider);
    final saved = await storage.loadTrustScores();
    if (saved.isNotEmpty) return _ranked(saved);
    return _ranked(SeedData.trustScores);
  }

  /// Call when a transaction is marked paid.
  Future<List<Badge>> recordSettlement({
    required Transaction transaction,
    required DateTime billCreatedAt,
  }) async {
    final scores = List<TrustScore>.from(state.valueOrNull ?? []);
    final idx = scores.indexWhere((s) => s.memberName == transaction.from);
    if (idx == -1) return [];

    final hoursElapsed = DateTime.now().difference(billCreatedAt).inHours;
    int points;
    if (hoursElapsed < 1) {
      points = AppConstants.pointsSettleWithin1Hour;
    } else if (hoursElapsed < 24) {
      points = AppConstants.pointsSettleWithin24Hours;
    } else if (hoursElapsed < 168) {
      points = AppConstants.pointsSettleWithin1Week;
    } else {
      points = 0;
    }

    final event = ScoreEvent(
      points: points,
      reason: 'Settled ₹${transaction.amount.toStringAsFixed(0)} to ${transaction.to}',
      at: DateTime.now(),
    );

    final updated = scores[idx].copyWith(
      points: scores[idx].points + points,
      history: [...scores[idx].history, event],
    );

    // Check badge unlocks
    final newBadges = _checkBadges(updated, scores[idx]);

    scores[idx] = updated.copyWith(
      badges: [...updated.badges, ...newBadges],
    );

    final ranked = _ranked(scores);
    state = AsyncData(ranked);
    await ref.read(storageServiceProvider).saveTrustScores(ranked);
    return newBadges;
  }

  List<Badge> _checkBadges(TrustScore updated, TrustScore previous) {
    final earned = <Badge>[];
    final earnedTypes = updated.badges.map((b) => b.type).toSet();

    // Instant Settler: paid within 5 minutes (approx: same hour, hoursElapsed == 0)
    final lastEvent = updated.history.isNotEmpty ? updated.history.last : null;
    if (lastEvent != null &&
        lastEvent.points == AppConstants.pointsSettleWithin1Hour &&
        !earnedTypes.contains(BadgeType.instantSettler)) {
      earned.add(Badge(type: BadgeType.instantSettler, earnedAt: DateTime.now()));
    }

    // Fast Payer: settled within 1 hour, 3 times
    final fastCount = updated.history
        .where((e) => e.points == AppConstants.pointsSettleWithin1Hour)
        .length;
    if (fastCount >= 3 && !earnedTypes.contains(BadgeType.fastPayer)) {
      earned.add(Badge(type: BadgeType.fastPayer, earnedAt: DateTime.now()));
    }

    return earned;
  }

  List<TrustScore> _ranked(List<TrustScore> scores) {
    final sorted = [...scores]..sort((a, b) => b.points.compareTo(a.points));
    for (var i = 0; i < sorted.length; i++) {
      sorted[i] = sorted[i].copyWith(rank: i + 1);
    }
    return sorted;
  }
}

final trustProvider =
    AsyncNotifierProvider<TrustNotifier, List<TrustScore>>(TrustNotifier.new);
