import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/trust_score.dart';
import '../../providers/trust_provider.dart';

class TrustScreen extends ConsumerWidget {
  const TrustScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trustAsync = ref.watch(trustProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Trust Scores')),
      body: trustAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (scores) => _buildContent(context, scores),
      ),
    );
  }

  Widget _buildContent(BuildContext context, List<TrustScore> scores) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Leaderboard',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        ...scores.asMap().entries
            .map((e) => _leaderboardTile(e.value, e.key, context, cs)),
        const SizedBox(height: 24),
        Text('Badges',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        _badgeGrid(context, scores, cs),
        const SizedBox(height: 24),
        _cashbackCard(context, cs),
      ],
    );
  }

  Widget _leaderboardTile(
      TrustScore score, int index, BuildContext context, ColorScheme cs) {
    final isTop = index == 0;
    return Card(
      color: isTop ? cs.primaryContainer : null,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isTop ? cs.primary : cs.secondaryContainer,
          child: Text(
            '${score.rank}',
            style: TextStyle(
                color: isTop ? cs.onPrimary : cs.onSecondaryContainer,
                fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(score.memberName,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: score.badges.isNotEmpty
            ? Text(score.badges.first.type.label,
                style: TextStyle(color: cs.primary, fontSize: 12))
            : null,
        trailing: Text(
          '${score.points} pts',
          style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: isTop ? cs.primary : cs.onSurface),
        ),
      ),
    );
  }

  Widget _badgeGrid(
      BuildContext context, List<TrustScore> scores, ColorScheme cs) {
    final earnedTypes =
        scores.expand((s) => s.badges).map((b) => b.type).toSet();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: BadgeType.values.map((type) {
        final earned = earnedTypes.contains(type);
        return Chip(
          avatar: Icon(
            Icons.workspace_premium,
            color: earned ? cs.primary : cs.onSurfaceVariant.withAlpha(100),
            size: 18,
          ),
          label: Text(type.label),
          backgroundColor:
              earned ? cs.primaryContainer : cs.surfaceContainerHighest,
          labelStyle: TextStyle(
            color: earned
                ? cs.onPrimaryContainer
                : cs.onSurfaceVariant.withAlpha(150),
            fontSize: 12,
          ),
        );
      }).toList(),
    );
  }

  Widget _cashbackCard(BuildContext context, ColorScheme cs) {
    return Card(
      color: cs.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.local_offer, color: cs.tertiary, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Group cashback',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: cs.onTertiaryContainer)),
                  Text('₹50 off on your next Paytm order',
                      style: TextStyle(
                          color: cs.onTertiaryContainer, fontSize: 13)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
